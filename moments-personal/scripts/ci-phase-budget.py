#!/usr/bin/env python3
"""Bound a CI phase without shortening the next phase or abandoning children."""
import os
import signal
import subprocess
import sys
import time

def run(seconds, args):
    child = subprocess.Popen(args, start_new_session=True)
    def terminate(sig):
        try:
            os.killpg(child.pid, sig)
        except ProcessLookupError:
            pass
    def stop():
        terminate(signal.SIGTERM)
        try:
            child.wait(timeout=5)
        except subprocess.TimeoutExpired:
            terminate(signal.SIGKILL)
            child.wait()
        # The process leader may exit before its subprocesses do.
        terminate(signal.SIGKILL)
    def interrupted(sig, _frame):
        stop()
        raise SystemExit(128 + sig)
    old = {sig: signal.signal(sig, interrupted) for sig in (signal.SIGTERM, signal.SIGINT)}
    start = time.monotonic()
    try:
        try:
            code = child.wait(timeout=seconds)
            return code if code >= 0 else 128 - code
        except subprocess.TimeoutExpired:
            print(f"::error::Phase exceeded {seconds:g}s: {os.path.basename(args[0])}", file=sys.stderr, flush=True)
            stop()
            return 124
    finally:
        print(f"CI phase {os.path.basename(args[0])}: {time.monotonic()-start:.1f}s (budget {seconds:g}s)", file=sys.stderr, flush=True)
        for sig, handler in old.items():
            signal.signal(sig, handler)

if __name__ == "__main__":
    if sys.argv[1:] == ["--self-check"]:
        assert run(2, [sys.executable, "-c", "pass"]) == 0
        assert run(2, [sys.executable, "-c", "raise SystemExit(7)"]) == 7
        assert run(0.1, [sys.executable, "-c", "import time;time.sleep(10)"]) == 124
        print("Phase budget: 3 contract checks passed")
    else:
        seconds = float(sys.argv[1])
        if not (0 < seconds <= 3600) or len(sys.argv) < 3:
            raise SystemExit("Usage: ci-phase-budget.py seconds command [args...]")
        sys.exit(run(seconds, sys.argv[2:]))
