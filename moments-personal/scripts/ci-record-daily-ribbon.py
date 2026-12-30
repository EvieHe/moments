#!/usr/bin/env python3
"""Record only the already-assigned native Daily Ribbon XCTest.
Evidence failure is logged, never substituted for the XCTest result."""
import signal
import subprocess
import sys
import time
from pathlib import Path

log, udid, output = sys.argv[1:]
target = "testSelectedCalendarDayShowsFivePhotosBelowCalendar"
active = True
recording = None

def stop(*_):
    global active
    active = False

signal.signal(signal.SIGTERM, stop)
signal.signal(signal.SIGINT, stop)

def close_recording():
    global recording
    if recording is not None:
        if recording.poll() is None:
            recording.send_signal(signal.SIGINT)
            try:
                recording.wait(timeout=12)
            except subprocess.TimeoutExpired:
                recording.terminate()
                try:
                    recording.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    recording.kill()
                    recording.wait()
        recording = None
    if Path(output).exists() and Path(output).stat().st_size > 0:
        print("Daily ribbon native recording:", output, flush=True)
    else:
        print("::warning::Daily ribbon video evidence unavailable", flush=True)

try:
    with open(log, encoding="utf-8", errors="replace") as stream:
        while active:
            line = stream.readline()
            if not line:
                time.sleep(0.08)
                continue
            if "Test Case" not in line or target not in line:
                continue
            if "started." in line and recording is None:
                recording = subprocess.Popen(["xcrun", "simctl", "io", udid,
                    "recordVideo", "--codec=h264", "--force", output],
                    stdout=subprocess.DEVNULL)
            elif ("passed (" in line or "failed (" in line) and recording is not None:
                break
finally:
    close_recording()
