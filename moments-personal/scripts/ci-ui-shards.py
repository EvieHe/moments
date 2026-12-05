#!/usr/bin/env python3
"""Fail-closed partition of XCTest UI methods, plus per-shard execution proof."""
import json
import re
import sys
from pathlib import Path

SHARDS = 3
TARGET = "MomentsPersonalUITests"
# Prior serial log timings; unknown/new tests use a conservative 30s weight.
WEIGHTS = {
    "testTwentyCoverOpenReturnCyclesKeepSameEditableJournalAndAnchor": 78,
    "testEditorCollectionTapPlacesAndSelectsWithoutDateSelection": 59,
    "testPhotoReaderPreviewAndStyleCancelPreserveOriginal": 56,
    "testStartupWithPersistedLegacyPhotoJournalAndRepeatedColdLaunch": 53,
    "testWriteTodayAndOpenSameEntryFromAllThreeRoutesAfterRestart": 51,
    "testReuseStickerRotateAndRemoveCollectionWithoutDeletingPlacement": 51,
    "testCalendarMonthAndTabContextSurvivesRepeatedPaperNavigation": 41,
    "testStickerModalSwipeFormatsAndOutsideDismissKeepLibraryContext": 38,
    "testJournalSharePreviewCanSwitchFormatAndCancelWithoutEditing": 38,
    "testCollectionSearchRenameAndReuseToday": 38,
}

def discover(directory):
    tests = []
    for path in sorted(Path(directory).rglob("*.swift")):
        source = path.read_text(encoding="utf-8")
        if re.search(r"@\s*(?:Test|Suite)\b", source):
            raise SystemExit(f"Update UI discovery for Swift Testing: {path}")
        methods = re.findall(r"\bfunc\s+(test\w+)\s*\(\s*\)", source)
        if not methods:
            continue
        suites = re.findall(r"\bclass\s+(\w+)\s*:\s*XCTestCase\b", source)
        if len(suites) != 1:
            raise SystemExit(f"Cannot safely map UI tests to one XCTestCase: {path}")
        tests += [f"{TARGET}/{suites[0]}/{method}" for method in methods]
    if len(tests) < SHARDS or len(set(tests)) != len(tests):
        raise SystemExit("UI discovery empty or duplicate")
    return sorted(tests)

def partition(tests):
    shards = [[] for _ in range(SHARDS)]
    loads = [0] * SHARDS
    for test in sorted(tests, key=lambda t: (-WEIGHTS.get(t.rsplit("/", 1)[-1], 30), t)):
        index = min(range(SHARDS), key=lambda i: (loads[i], i))
        shards[index].append(test)
        loads[index] += WEIGHTS.get(test.rsplit("/", 1)[-1], 30)
    assert sorted(test for shard in shards for test in shard) == sorted(tests)
    assert all(shards)
    return [sorted(shard) for shard in shards], loads

def read_plan(path):
    shards = json.loads(Path(path).read_text(encoding="utf-8"))
    if len(shards) != SHARDS or not all(shards):
        raise SystemExit("Invalid shard plan")
    all_tests = [test for shard in shards for test in shard]
    if len(set(all_tests)) != len(all_tests):
        raise SystemExit("Duplicate tests in shard plan")
    return shards

def verify(expected, log):
    # Apple's XCTest log prints Objective-C-style test case identifiers.
    outcomes = re.findall(
        r"Test Case '-\[(MomentsPersonalUITests)\.(\w+)\s+(test\w+)\]' (passed|failed)",
        log,
    )
    actual = ["/".join(outcome[:3]) for outcome in outcomes]
    if sorted(actual) != sorted(expected) or any(x[3] != "passed" for x in outcomes):
        raise SystemExit(f"UI coverage mismatch: expected {expected}, actual {outcomes}")
    print(f"Verified {len(expected)} assigned UI tests, each passed exactly once.")

def main():
    command = sys.argv[1]
    if command == "plan":
        shards, loads = partition(discover(sys.argv[2]))
        Path(sys.argv[3]).write_text(json.dumps(shards, indent=2) + "\n", encoding="utf-8")
        print(f"Complete UI plan: {sum(map(len, shards))} tests, shard sizes {list(map(len, shards))}, estimated seconds {loads}")
    elif command == "list":
        for test in read_plan(sys.argv[2])[int(sys.argv[3])]:
            print(test)
    elif command == "verify":
        verify(read_plan(sys.argv[2])[int(sys.argv[3])], Path(sys.argv[4]).read_text(encoding="utf-8", errors="replace"))
    else:
        raise SystemExit("Unknown command")

if __name__ == "__main__":
    main()
