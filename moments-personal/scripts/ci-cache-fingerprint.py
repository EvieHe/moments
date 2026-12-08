#!/usr/bin/env python3
"""Bound optional SDK module cache discovery; never cache app/test binaries."""
import hashlib
import os
import subprocess
import sys
import time
from pathlib import Path

def timed(command, budget=15):
    start=time.monotonic()
    try:
        value=subprocess.check_output(command,timeout=budget)
        if not value.strip():
            raise ValueError("empty SDK fingerprint component")
        return value
    finally:
        print(f"Cache probe {' '.join(command)}: {time.monotonic()-start:.2f}s",flush=True)

def fingerprint(sdk, version, arch, image, temp, query=timed):
    if not version.strip() or not arch.strip() or not image or not temp:
        raise ValueError("missing metadata")
    # Same input byte sequence as the previous v1 shell fingerprint.
    return hashlib.sha256(version + query(["xcrun","--sdk",sdk,"--show-sdk-path"])
                          + query(["xcrun","--sdk",sdk,"--show-sdk-version"])
                          + arch + image.encode()+b"\n"+temp.encode()+b"\n").hexdigest()

def self_check():
    def fixture(cmd):
        return { "--show-sdk-path":b"/Xcode/SDK\n", "--show-sdk-version":b"26.0\n"}[cmd[-1]]
    old=b"Xcode 26\nBuild version ABC\n/Xcode/SDK\n26.0\narm64\nimage\n/tmp/runner\n"
    key=fingerprint("iphonesimulator",b"Xcode 26\nBuild version ABC\n",b"arm64\n","image","/tmp/runner",fixture)
    assert key==hashlib.sha256(old).hexdigest()
    assert key!=fingerprint("iphonesimulator",b"Xcode 26\nBuild version ABC\n",b"x86_64\n","image","/tmp/runner",fixture)
    for v,a in ((b"",b"arm64\n"),(b"Xcode\n",b"")):
        try: fingerprint("iphonesimulator",v,a,"image","/tmp/runner",fixture)
        except ValueError: pass
        else: raise AssertionError("empty identity accepted")
    def unavailable(_):
        raise subprocess.TimeoutExpired("xcrun",15)
    try: fingerprint("iphonesimulator",b"Xcode\n",b"arm64\n","image","/tmp/runner",unavailable)
    except subprocess.TimeoutExpired: pass
    else: raise AssertionError("timeout accepted")
    print("Cache fingerprint: 5 contract checks passed.")

def main():
    if sys.argv[1:]==["--self-check"]:
        self_check();return
    sdk,version_file,arch_file=sys.argv[1:]
    try:
        version=Path(version_file).read_bytes() if version_file!="-" else timed(["xcodebuild","-version"])
        arch=Path(arch_file).read_bytes() if arch_file!="-" else timed(["uname","-m"])
        key=fingerprint(sdk,version,arch,os.environ.get("ImageVersion","unknown"),os.environ["RUNNER_TEMP"])
    except (OSError,ValueError,subprocess.SubprocessError) as error:
        print(f"::warning::Optional SDK cache disabled: {type(error).__name__}; exact native compilation still required")
        key=""
    with open(os.environ["GITHUB_OUTPUT"],"a",encoding="utf-8") as out:
        out.write("fingerprint="+key+"\n")
        out.write("usable="+("true" if key else "false")+"\n")
if __name__=="__main__":
    main()
