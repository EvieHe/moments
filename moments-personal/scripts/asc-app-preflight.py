#!/usr/bin/env python3
"""Read-only ASC app-record check; never print keys, tokens or response bodies."""
import base64
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

BUNDLE = "com.eviehe.moments.ios"

def b64(value):
    return base64.urlsafe_b64encode(value).rstrip(b"=")

def der_to_raw(signature):
    # P-256 ECDSA DER sequence: two short-form INTEGERs.
    if len(signature) < 8 or signature[0] != 48 or signature[1] != len(signature)-2:
        raise ValueError("Invalid ECDSA signature sequence")
    parts = []
    pos = 2
    for _ in range(2):
        if signature[pos] != 2:
            raise ValueError("Invalid ECDSA integer")
        size = signature[pos+1]
        raw = signature[pos+2:pos+2+size]
        if not raw or len(raw) != size or raw[0] & 128:
            raise ValueError("Invalid ECDSA integer encoding")
        parts.append(int.from_bytes(raw, "big").to_bytes(32, "big"))
        pos += 2+size
    if pos != len(signature):
        raise ValueError("Unexpected ECDSA signature suffix")
    return b"".join(parts)

def token(key, issuer, private_key):
    now = int(time.time())
    header = {"alg":"ES256","kid":key,"typ":"JWT"}
    claims = {"iss":issuer,"iat":now,"exp":now+300,"aud":"appstoreconnect-v1"}
    payload = b".".join(b64(json.dumps(x,separators=(",",":")).encode()) for x in (header,claims))
    with tempfile.TemporaryDirectory(prefix="moments-asc-") as directory:
        file = Path(directory) / "key.p8"
        file.write_text(private_key)
        file.chmod(0o600)
        signature = subprocess.check_output(["openssl","dgst","-sha256","-sign",str(file)],input=payload,stderr=subprocess.DEVNULL,timeout=10)
    return (payload+b"."+b64(der_to_raw(signature))).decode()

def fetch(jwt, label, path, params):
    query = urllib.parse.urlencode(params)
    request = urllib.request.Request("https://api.appstoreconnect.apple.com"+path+("?"+query if query else ""),headers={"Authorization":"Bearer "+jwt,"Accept":"application/json"})
    try:
        with urllib.request.urlopen(request,timeout=20) as response:
            return 200,json.load(response)
    except urllib.error.HTTPError as error:
        try:
            errors = json.load(error).get("errors",[])
            codes = [e.get("code","") for e in errors]
            codes = [c for c in codes if re.fullmatch(r"[A-Z0-9_.-]{1,100}",c)]
        except (ValueError, TypeError, AttributeError):
            codes = []
        print("ASC preflight "+label+": HTTP "+str(error.code)+"; codes="+",".join(codes),flush=True)
        return error.code,None
    except (OSError,ValueError):
        print("ASC preflight "+label+": network or response parsing failed.",flush=True)
        return 503,None

def check():
    values = [os.environ.get(x,"").strip() for x in ("ASC_KEY_ID","ASC_ISSUER_ID","ASC_PRIVATE_KEY")]
    if not all(values):
        sys.exit("ASC preflight: required secret missing.")
    jwt = token(*values)
    # Use Apple's documented minimal filter first; avoid optional sparse
    # field selection and small page size while diagnosing server errors.
    for attempt in range(3):
        status,data=fetch(jwt,"filtered apps attempt "+str(attempt+1),"/v1/apps",{"filter[bundleId]":BUNDLE})
        if status==200:
            matches=[a for a in data.get("data",[]) if a.get("attributes",{}).get("bundleId")==BUNDLE]
            if len(matches)!=1:
                sys.exit("ASC preflight: expected exactly one visible app record; found "+str(len(matches))+". Verify App Store Connect app, team and key access.")
            print("ASC preflight: authenticated app record lookup passed for "+BUNDLE)
            return
        if status in (401,403):
            sys.exit("ASC preflight: Apple denied the app lookup; verify key and team permissions.")
        if status not in (429,500,502,503,504):
            break
        if attempt<2:
            time.sleep(5*(attempt+1))
    # Independent documented API paths isolate a broken apps-list request
    # from certificate/identifier access and the linked App Store record.
    status,data=fetch(jwt,"bundle identifiers","/v1/bundleIds",{"filter[identifier]":BUNDLE})
    if status==200:
        matches=[b for b in data.get("data",[]) if b.get("attributes",{}).get("identifier")==BUNDLE]
        print("ASC preflight: matching developer identifiers="+str(len(matches)),flush=True)
        if len(matches)==1:
            identifier=matches[0].get("id","")
            if re.fullmatch(r"[A-Za-z0-9-]+",identifier):
                status,linked=fetch(jwt,"linked app","/v1/bundleIds/"+identifier+"/app",{})
                if status==200 and (linked.get("data") or {}).get("attributes",{}).get("bundleId")==BUNDLE:
                    print("ASC preflight: authenticated linked app lookup passed for "+BUNDLE)
                    return
    sys.exit("ASC preflight: app record not verified after bounded alternate checks. No Mac build or upload started.")

if __name__ == "__main__":
    if sys.argv[1:] == ["--self-check"]:
        assert der_to_raw(bytes.fromhex("3006020101020102")) == (1).to_bytes(32,"big")+(2).to_bytes(32,"big")
        for bad in (b"",bytes.fromhex("3006020180020102"),bytes.fromhex("300702010102010200")):
            try:
                der_to_raw(bad)
            except (ValueError,IndexError):
                pass
            else:
                raise AssertionError("invalid signature accepted")
        print("ASC ECDSA conversion self-check passed")
    else:
        check()
