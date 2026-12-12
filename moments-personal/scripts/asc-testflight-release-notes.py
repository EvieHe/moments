#!/usr/bin/env python3
"""Publish the frozen release manifest's public notes, never the feedback ledger."""
import argparse
import importlib.util
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

spec = importlib.util.spec_from_file_location(
    "moments_asc", Path(__file__).with_name("asc-app-preflight.py"))
asc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(asc)
PREFIX = "MOMENTS_RELEASE_V1 "
LOCALE = "zh-Hans"
VERSION = "1.0.0"
PRIVATE = re.compile(r'https?://|(?:[a-z0-9._%+-]+)@(?:[a-z0-9.-]+)\.[a-z]{2,}|[a-f0-9]{32,}|BEGIN [A-Z ]*PRIVATE KEY', re.I)
IDENTIFIER = re.compile(r"[A-Za-z0-9-]{1,100}")


def public_text(value, limit):
    if not isinstance(value, str) or PRIVATE.search(value):
        raise ValueError("Manifest note is not public release copy")
    text = " ".join(value.split())
    if not text or len(text) > limit or any(ord(ch) < 32 or ch in "\u202a\u202b\u202c\u202d\u202e\u2066\u2067\u2068\u2069" for ch in text):
        raise ValueError("Manifest note has invalid length or control characters")
    return text


def notes(manifest):
    modules = manifest.get("modules")
    if not isinstance(modules, list) or not 1 <= len(modules) <= 8:
        raise ValueError("Expected 1–8 frozen release modules")
    lines = [f"• {public_text(row['name'], 100)}：{public_text(row['change'], 420)}\n  验收：{public_text(row['check'], 420)}"
             for row in modules]
    result = "\n\n".join(lines)
    if len(result) > 3400:
        raise ValueError("Release copy exceeds the supported note length")
    return result


def read_manifest(path):
    entries = [line[len(PREFIX):] for line in path.read_text(encoding="utf-8").splitlines() if line.startswith(PREFIX)]
    if not entries:
        raise ValueError("Frozen release manifest not found")
    manifest = json.loads(entries[-1])
    if not re.fullmatch(r"[a-f0-9]{40}", manifest.get("source", "")):
        raise ValueError("Frozen release source is invalid")
    return manifest


def ident(value):
    if not isinstance(value, str) or not IDENTIFIER.fullmatch(value):
        raise ValueError("Unexpected Apple record identifier")
    return value


def api(jwt, method, path, params=None, body=None):
    url = "https://api.appstoreconnect.apple.com" + path
    if params:
        url += "?" + urllib.parse.urlencode(params)
    headers = {"Authorization": "Bearer " + jwt, "Accept": "application/json"}
    if body is not None:
        headers["Content-Type"] = "application/json"
    request = urllib.request.Request(
        url, data=json.dumps(body, ensure_ascii=False).encode() if body is not None else None,
        headers=headers, method=method)
    try:
        with urllib.request.urlopen(request, timeout=15) as resp:
            return resp.status, json.load(resp)
    except urllib.error.HTTPError as exc:
        return exc.code, None
    except (OSError, ValueError):
        return 503, None


def rows(payload):
    if not isinstance(payload, dict) or not isinstance(payload.get("data"), list):
        raise RuntimeError("Apple returned an unexpected collection shape")
    if payload.get("links", {}).get("next"):
        raise RuntimeError("Apple response requires pagination; no ambiguous record was updated")
    return payload["data"]


def read_exact_build(request, app_id, build_number):
    attempts = 21
    for attempt in range(attempts):
        status, data = request("GET", "/v1/builds", {
            "filter[app]": app_id, "filter[version]": build_number,
            "include": "preReleaseVersion", "limit": 20,
        })
        if status == 200:
            versions = {v.get("id"): v.get("attributes", {}) for v in data.get("included", [])
                        if v.get("type") == "preReleaseVersions"}
            candidates = []
            for row in rows(data):
                version_id = row.get("relationships", {}).get("preReleaseVersion", {}).get("data", {}).get("id")
                version = versions.get(version_id, {})
                info = row.get("attributes", {})
                if info.get("version") == build_number and version.get("version") == VERSION and version.get("platform") == "IOS":
                    candidates.append(row)
            if len(candidates) > 1:
                raise RuntimeError("More than one Apple build matched; do not write release notes")
            if candidates:
                info = candidates[0]["attributes"]
                if info.get("expired") is True or info.get("processingState") in {"FAILED", "INVALID"}:
                    raise RuntimeError("Apple build did not process successfully")
                if info.get("processingState") == "VALID":
                    return ident(candidates[0]["id"])
        elif status not in {429, 500, 502, 503, 504}:
            raise RuntimeError(f"Apple build lookup failed (HTTP {status})")
        if attempt + 1 < attempts:
            time.sleep(15)
    raise RuntimeError("Exact Apple iOS build is not visible and valid yet; retry metadata only")


def write_notes(request, build_id, note):
    endpoint = "/v1/betaBuildLocalizations"
    def current():
        status, data = request("GET", "/v1/builds/" + build_id + "/betaBuildLocalizations", {"limit": 100})
        if status != 200:
            raise RuntimeError(f"Apple localization lookup failed (HTTP {status})")
        match = [row for row in rows(data) if row.get("attributes", {}).get("locale") == LOCALE]
        if len(match) > 1:
            raise RuntimeError("Ambiguous existing localization")
        return match[0] if match else None

    existing = current()
    if existing is None:
        status, _ = request("POST", endpoint, body={"data": {
            "type": "betaBuildLocalizations", "attributes": {"locale": LOCALE, "whatsNew": note},
            "relationships": {"build": {"data": {"type": "builds", "id": build_id}}},
        }})
        if status not in {201, 409}:
            raise RuntimeError(f"Apple rejected release note creation (HTTP {status})")
        existing = current()
    if existing is None:
        raise RuntimeError("Apple localization not readable after create")
    if existing.get("attributes", {}).get("whatsNew", "") != note:
        localization_id = ident(existing["id"])
        status, _ = request("PATCH", endpoint + "/" + localization_id, body={"data": {
            "type": "betaBuildLocalizations", "id": localization_id, "attributes": {"whatsNew": note},
        }})
        if status != 200:
            raise RuntimeError(f"Apple rejected release note update (HTTP {status})")

    verified = current()
    if verified is None or verified.get("attributes", {}).get("whatsNew", "") != note:
        raise RuntimeError("Apple note did not match frozen copy on readback")


def self_check():
    sample = notes({"modules": [{"name":"纸张", "change":"照片可以先裁切", "check":"选一张确认"}]})
    assert "纸张" in sample and "选一张确认" in sample
    for bad in ("x@example.com", "https://example.com", "a"*40, ""):
        try:
            public_text(bad, 100)
        except ValueError:
            pass
        else:
            raise AssertionError("Unsafe text accepted")
    data, verbs = [], []
    def mock(method, path, params=None, body=None):
        verbs.append(method)
        if method == "GET":
            return 200, {"data": data.copy(), "links": {}}
        row = body["data"]
        if method == "POST":
            assert row["relationships"]["build"]["data"]["id"] == "build-1"
            data.append({"id":"notes-1", "attributes":row["attributes"].copy()})
            return 201, {"data":data[0]}
        assert method == "PATCH" and row["id"] == "notes-1"
        data[0]["attributes"].update(row["attributes"])
        return 200, {"data":data[0]}
    write_notes(mock, "build-1", sample)
    write_notes(mock, "build-1", sample)
    write_notes(mock, "build-1", sample + "！")
    assert verbs.count("POST") == verbs.count("PATCH") == 1
    print("Release note validation and create/update/readback self-check passed")


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--self-check", action="store_true")
    p.add_argument("--build", default=os.environ.get("BUILD_NUMBER", ""))
    p.add_argument("--manifest", default="TestFlightRequest.txt", type=Path)
    options = p.parse_args()
    if options.self_check:
        return self_check()
    if not re.fullmatch(r"[1-9][0-9]{0,4}\.[1-9][0-9]{0,2}", options.build):
        raise ValueError("Explicit TestFlight build number required")
    note = notes(read_manifest(options.manifest))
    credentials = [os.environ.get(k, "").strip() for k in ("ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_PRIVATE_KEY")]
    if not all(credentials):
        raise RuntimeError("App Store Connect credentials are not configured")
    jwt = asc.token(*credentials)
    def request(method, path, params=None, body=None):
        return api(jwt, method, path, params, body)
    status, payload = request("GET", "/v1/apps", {"filter[bundleId]":asc.BUNDLE})
    if status != 200:
        raise RuntimeError(f"Apple app lookup failed (HTTP {status})")
    matched = [r for r in rows(payload) if r.get("attributes", {}).get("bundleId") == asc.BUNDLE]
    if len(matched) != 1:
        raise RuntimeError("Apple app lookup did not resolve exactly one bundle")
    build_id = read_exact_build(request, ident(matched[0]["id"]), options.build)
    write_notes(request, build_id, note)
    print(f"Verified TestFlight What's New for {VERSION} ({options.build}) [{LOCALE}] by Apple readback.")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, TypeError, RuntimeError) as exc:
        if isinstance(exc, (KeyError, TypeError)):
            sys.exit("Release manifest or Apple resource is malformed")
        sys.exit(str(exc))
