#!/usr/bin/env python3
"""Read App Store Connect processing and internal TestFlight group status."""
import base64, json, os, re, subprocess, sys, tempfile, time
import urllib.error, urllib.parse, urllib.request
from pathlib import Path

BUNDLE_ID = "com.eviehe.moments.ios"
API = "https://api.appstoreconnect.apple.com"

def b64(value):
    return base64.urlsafe_b64encode(value).rstrip(b"=")

def der_to_raw(sig):
    if len(sig) < 8 or sig[0] != 48 or sig[1] != len(sig) - 2:
        raise ValueError("Invalid ECDSA signature sequence")
    parts, pos = [], 2
    for _ in range(2):
        if sig[pos] != 2:
            raise ValueError("Invalid ECDSA integer")
        size = sig[pos + 1]
        raw = sig[pos + 2:pos + 2 + size]
        if not raw or len(raw) != size or raw[0] & 128:
            raise ValueError("Invalid ECDSA integer encoding")
        parts.append(int.from_bytes(raw, "big").to_bytes(32, "big"))
        pos += 2 + size
    if pos != len(sig):
        raise ValueError("Unexpected ECDSA signature suffix")
    return b"".join(parts)

def token():
    key_id = os.environ.get("ASC_KEY_ID", "").strip()
    issuer = os.environ.get("ASC_ISSUER_ID", "").strip()
    private = os.environ.get("ASC_PRIVATE_KEY", "").strip()
    if not all((key_id, issuer, private)):
        raise RuntimeError("Missing App Store Connect API secret")
    now = int(time.time())
    payload = b".".join(b64(json.dumps(x, separators=(",", ":")).encode()) for x in (
        {"alg": "ES256", "kid": key_id, "typ": "JWT"},
        {"iss": issuer, "iat": now, "exp": now + 300, "aud": "appstoreconnect-v1"}))
    with tempfile.TemporaryDirectory(prefix="moments-asc-") as d:
        key = Path(d) / "AuthKey.p8"
        key.write_text(private)
        key.chmod(0o600)
        signature = subprocess.check_output(
            ["openssl", "dgst", "-sha256", "-sign", str(key)],
            input=payload, stderr=subprocess.DEVNULL, timeout=10)
    return (payload + b"." + b64(der_to_raw(signature))).decode()

def api(jwt, method, path, params=None, body=None):
    url = API + path + (("?" + urllib.parse.urlencode(params)) if params else "")
    data = json.dumps(body).encode() if body is not None else None
    headers = {"Authorization": "Bearer " + jwt, "Accept": "application/json"}
    if data is not None:
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    for attempt in range(3):
        try:
            with urllib.request.urlopen(req, timeout=20) as response:
                return response.status, json.load(response)
        except urllib.error.HTTPError as error:
            try:
                payload = json.load(error)
                codes = [x.get("code", "") for x in payload.get("errors", [])
                         if re.fullmatch(r"[A-Z0-9_.-]{1,100}", x.get("code", ""))]
            except (ValueError, TypeError, AttributeError):
                codes = []
            print("ASC " + method + " " + path + ": HTTP " + str(error.code) +
                  "; codes=" + ",".join(codes), flush=True)
            if error.code not in (429, 500, 502, 503, 504) or attempt == 2:
                return error.code, None
        except (OSError, ValueError) as error:
            print("ASC " + method + " " + path + ": network/JSON error (" +
                  type(error).__name__ + ")", flush=True)
            if attempt == 2:
                return 503, None
        time.sleep(3 * (attempt + 1))
    return 503, None

def write_summary(lines):
    content = "\n".join(lines) + "\n"
    print(content, flush=True)
    path = os.environ.get("GITHUB_STEP_SUMMARY")
    if path:
        with open(path, "a", encoding="utf-8") as stream:
            stream.write(content)

def run():
    jwt = token()
    target = os.environ.get("ASC_TARGET_BUILD", "").strip()
    status, apps = api(jwt, "GET", "/v1/apps", {"filter[bundleId]": BUNDLE_ID})
    if status != 200:
        raise RuntimeError("App Store Connect app lookup failed (HTTP " + str(status) + ")")
    matches = [x for x in apps.get("data", [])
               if x.get("attributes", {}).get("bundleId") == BUNDLE_ID]
    if len(matches) != 1:
        raise RuntimeError("Expected exactly one app record; found " + str(len(matches)))
    app_id = matches[0]["id"]

    params = {"filter[app]": app_id, "sort": "-uploadedDate", "limit": "10"}
    if target:
        params["filter[version]"] = target
    status, data = api(jwt, "GET", "/v1/builds", params)
    if status != 200:
        raise RuntimeError("App Store Connect build lookup failed (HTTP " + str(status) + ")")
    builds = data.get("data", [])
    if target:
        builds = [x for x in builds if x.get("attributes", {}).get("version") == target]
    if not builds:
        write_summary(["# Moments TestFlight status", "App: " + BUNDLE_ID,
                        "Requested build: " + (target or "latest"),
                        "State: NOT_FOUND_YET — Apple has not exposed the build yet.",
                        "Installability is not confirmed; the next scheduled check will retry."])
        return 0

    build = builds[0]
    build_id = build.get("id", "")
    attrs = build.get("attributes", {})
    version = attrs.get("version", "unknown")
    processing = attrs.get("processingState", "UNKNOWN")
    expired = bool(attrs.get("expired", False))
    lines = ["# Moments TestFlight status", "App: " + BUNDLE_ID,
             "Build: 1.0.0 (" + str(version) + ")",
             "Apple processing: " + str(processing),
             "Uploaded: " + str(attrs.get("uploadedDate", "unknown")),
             "Expired: " + str(expired)]

    group_status, group_data = api(
        jwt, "GET", "/v1/builds/" + build_id + "/betaGroups", {"limit": "200"})
    groups = ([g for g in group_data.get("data", [])
               if g.get("attributes", {}).get("isInternalGroup") is True]
              if group_status == 200 else [])

    if processing == "VALID" and not expired and not groups and group_status == 200:
        status, available = api(
            jwt, "GET", "/v1/apps/" + app_id + "/betaGroups", {"limit": "200"})
        if status == 200:
            internal = [g for g in available.get("data", [])
                        if g.get("attributes", {}).get("isInternalGroup") is True]
            preferred = [g for g in internal
                         if g.get("attributes", {}).get("name", "").strip().casefold()
                         in ("moments internal", "internal testers", "internal testing")]
            candidate = preferred[0] if len(preferred) == 1 else (
                internal[0] if len(internal) == 1 else None)
            if candidate:
                gid = candidate.get("id", "")
                name = candidate.get("attributes", {}).get("name", "Internal group")
                assigned, _ = api(
                    jwt, "POST", "/v1/builds/" + build_id + "/relationships/betaGroups",
                    body={"data": [{"type": "betaGroups", "id": gid}]})
                if assigned in (200, 204):
                    groups = [candidate]
                    lines.append("Internal group: " + name + " (automatically assigned).")
                else:
                    lines.append("Internal group assignment failed (HTTP " + str(assigned) + ").")
            elif len(internal) > 1:
                lines.append("Multiple internal groups exist; no group was guessed: " +
                             ", ".join(g.get("attributes", {}).get("name", "Unnamed") for g in internal))
            else:
                lines.append("No internal beta group is configured.")
        else:
            lines.append("Internal group lookup failed (HTTP " + str(status) + ").")

    if groups:
        lines.append("Assigned internal group(s): " + ", ".join(
            g.get("attributes", {}).get("name", "Internal group") for g in groups))
    elif group_status != 200:
        lines.append("Could not verify assigned groups (HTTP " + str(group_status) + ").")

    if processing == "VALID" and not expired and groups:
        lines.append("Installability: Apple processing is complete and an internal group is assigned. The Apple ID must be an active tester in that group.")
    elif processing == "VALID" and not expired:
        lines.append("Installability: build is valid, but internal group assignment is not confirmed.")
    elif processing in ("PROCESSING", "UNKNOWN"):
        lines.append("Installability: Apple processing is pending or unknown.")
    else:
        lines.append("Installability: not available; inspect App Store Connect processing details.")
    lines.append("This check does not submit for Beta App Review or distribute externally.")
    write_summary(lines)
    return 1 if processing in ("FAILED", "INVALID") or expired else 0

def self_check():
    assert der_to_raw(bytes.fromhex("3006020101020102")) == (1).to_bytes(32, "big") + (2).to_bytes(32, "big")
    for bad in (b"", bytes.fromhex("3006020180020102"), bytes.fromhex("300702010102010200")):
        try:
            der_to_raw(bad)
        except (ValueError, IndexError):
            continue
        raise AssertionError("Invalid ECDSA signature accepted")
    assert BUNDLE_ID == "com.eviehe.moments.ios"
    print("ASC status client self-check passed")

if __name__ == "__main__":
    if sys.argv[1:] == ["--self-check"]:
        self_check()
    else:
        try:
            sys.exit(run())
        except Exception as error:
            write_summary(["# Moments TestFlight status",
                            "Status query failed: " + type(error).__name__ + ": " + str(error)])
            sys.exit(1)
