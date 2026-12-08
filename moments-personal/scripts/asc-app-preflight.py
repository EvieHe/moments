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

def check():
    values = [os.environ.get(x,"").strip() for x in ("ASC_KEY_ID","ASC_ISSUER_ID","ASC_PRIVATE_KEY")]
    if not all(values):
        sys.exit("ASC preflight: required secret missing.")
    jwt = token(*values)
    query = urllib.parse.urlencode({"filter[bundleId]":BUNDLE,"fields[apps]":"bundleId","limit":"2"})
    request = urllib.request.Request("https://api.appstoreconnect.apple.com/v1/apps?"+query,headers={"Authorization":"Bearer "+jwt})
    try:
        with urllib.request.urlopen(request,timeout=20) as response:
            data = json.load(response)
    except urllib.error.HTTPError as error:
        # Only allow simple API error codes, never log the raw body or URL headers.
        try:
            errors = json.load(error).get("errors",[])
            codes = [e.get("code","") for e in errors]
            codes = [c for c in codes if re.fullmatch(r"[A-Z0-9_.-]{1,100}",c)]
        except (ValueError, TypeError, AttributeError):
            codes = []
        sys.exit("ASC preflight: HTTP "+str(error.code)+"; codes="+",".join(codes))
    except (OSError,ValueError):
        sys.exit("ASC preflight: network or response parsing failed.")
    matches = [a for a in data.get("data",[]) if a.get("attributes",{}).get("bundleId")==BUNDLE]
    if len(matches)!=1:
        sys.exit("ASC preflight: expected exactly one visible App Store Connect app record for "+BUNDLE+"; found "+str(len(matches))+". Verify app record, team and key access.")
    print("ASC preflight: authenticated app record lookup passed for "+BUNDLE)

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
