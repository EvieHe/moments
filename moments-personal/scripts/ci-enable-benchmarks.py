#!/usr/bin/env python3
"""Enable the opt-in benchmark only for XCTest plans that actually select it."""
import plistlib
import sys
from pathlib import Path


def configure(path, assigned):
    if not any(line.rsplit("/", 1)[-1].startswith("testPerformance")
               for line in assigned.read_text().splitlines()
               if line.startswith("MomentsPersonalUITests/")):
        return
    plan = plistlib.loads(path.read_bytes())
    def enable(node):
        if isinstance(node, list):
            return sum(enable(child) for child in node)
        if not isinstance(node, dict):
            return 0
        if "TestBundlePath" in node or "TestHostPath" in node:
            node.setdefault("EnvironmentVariables", {})["MOMENTS_RUN_PERF_BENCHMARK"] = "1"
            return 1
        return sum(enable(child) for child in node.values())
    if not enable(plan):
        raise ValueError("Missing XCTest targets in benchmark plan")
    path.write_bytes(plistlib.dumps(plan))
    print("Enabled assigned native performance benchmarks")


if __name__ == "__main__":
    configure(Path(sys.argv[1]), Path(sys.argv[2]))
