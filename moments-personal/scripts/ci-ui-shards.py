#!/usr/bin/env python3
"""Fail-closed XCTest discovery, weighted UI partition, and exact execution proof."""
import json
import re
import sys
from pathlib import Path

SHARDS = 3
UI_TARGET = "MomentsPersonalUITests"
UNIT_TARGET = "MomentsPersonalTests"
# Measured serial run 47472595870; unknown/new tests use a conservative 30s weight.
WEIGHTS = {
    "testAddIndependentTextUndoRedoAndRestart": 35,
    "testBlankSecondaryTextDoesNotCreateAStoredObject": 28,
    "testCalendarBannerReturnRestoresBrowsePosition": 14,
    "testCalendarDateSwipeDoesNotOpenJournalAndTapStillWorks": 23,
    "testCalendarMonthAndTabContextSurvivesRepeatedPaperNavigation": 42,
    "testCollectionSearchRenameAndReuseToday": 38,
    "testCustomNotebookCreatePageBrowseAndReopen": 21,
    "testEditorCollectionTapPlacesAndSelectsWithoutDateSelection": 59,
    "testEmptyCollectionCanAddExistingStickerWithoutLeavingCategory": 13,
    "testExistingJournalOpensEditableAndKeepsZoomThroughOriginalPhoto": 24,
    "testIndependentTextEditsOnPaperAndUndoRestoresOriginal": 22,
    "testJournalSharePreviewCanSwitchFormatAndCancelWithoutEditing": 38,
    "testMixedJournalBrowseSurfacesOpenOneCompositionAndKeepStickerLibrarySeparate": 34,
    "testNewNotebookHasCleanNavigationAndNoBlankJournalAfterDone": 25,
    "testPaperChoiceCommitsUndoAndRestart": 19,
    "testPhotoReaderPreviewAndStyleCancelPreserveOriginal": 57,
    "testReuseStickerRotateAndRemoveCollectionWithoutDeletingPlacement": 51,
    "testSavedPhotoSourcesSwitchWithoutAddingAnotherPlacement": 15,
    "testSearchResultReturnsToSameSearch": 26,
    "testStartupWithPersistedLegacyPhotoJournalAndRepeatedColdLaunch": 53,
    "testStickerModalSwipeFormatsAndOutsideDismissKeepLibraryContext": 39,
    "testStickerOriginalPreviewReturnsToSameDrawerWithoutEditing": 20,
    "testStickerShareFormatsPreserveDefaultAndSourceAccess": 16,
    "testStickerSourceDragDoesNotSwitchFormatOrOpenOriginal": 20,
    "testSwipeAcrossJournalCoversDoesNotEnterEditor": 18,
    "testThemePersistsAndCancelPhotoSourceKeepsEditorOpen": 26,
    "testTrayUsesNamedCollectionWithoutInheritingLibraryRecentFilter": 23,
    "testTwentyCoverOpenReturnCyclesKeepSameEditableJournalAndAnchor": 79,
    "testUnfinishedWritingAppearsInJournalsAfterRestart": 29,
    "testV3PhotoShapeInspectorAndOnPaperCrop": 25,
    "testWriteTodayAndOpenSameEntryFromAllThreeRoutesAfterRestart": 51,
}

def discover(directory, target):
    tests = []
    for path in sorted(Path(directory).rglob("*.swift")):
        source = path.read_text(encoding="utf-8")
        if re.search(r"@\s*(?:Test|Suite)\b", source):
            raise SystemExit(f"Update XCTest discovery for Swift Testing: {path}")
        methods = re.findall(r"\bfunc\s+(test\w+)\s*\(\s*\)", source)
        if not methods:
            continue
        suites = re.findall(r"\bclass\s+(\w+)\s*:\s*XCTestCase\b", source)
        if len(suites) != 1:
            raise SystemExit(f"Cannot safely map UI tests to one XCTestCase: {path}")
        tests += [f"{target}/{suites[0]}/{method}" for method in methods]
    if not tests or len(set(tests)) != len(tests):
        raise SystemExit(f"{target} discovery empty or duplicate")
    return sorted(tests)

def partition(tests):
    if len(tests) < SHARDS:
        raise SystemExit("Fewer UI tests than shards")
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

def verify(expected, log, target):
    # Apple's XCTest log prints Objective-C-style test case identifiers.
    outcomes = re.findall(
        r"Test Case '-\[(" + re.escape(target) + r")\.(\w+)\s+(test\w+)\]' (passed|failed|skipped)",
        log,
    )
    actual = ["/".join(outcome[:3]) for outcome in outcomes]
    if sorted(actual) != sorted(expected) or any(x[3] != "passed" for x in outcomes):
        raise SystemExit(f"{target} coverage mismatch: expected {expected}, actual {outcomes}")
    print(f"Verified {len(expected)} assigned {target} tests, each passed exactly once.")

def main():
    command = sys.argv[1]
    if command == "plan":
        shards, loads = partition(discover(sys.argv[2], UI_TARGET))
        Path(sys.argv[3]).write_text(json.dumps(shards, indent=2) + "\n", encoding="utf-8")
        print(f"Complete UI plan: {sum(map(len, shards))} tests, shard sizes {list(map(len, shards))}, estimated seconds {loads}")
    elif command == "list":
        for test in read_plan(sys.argv[2])[int(sys.argv[3])]:
            print(test)
    elif command == "verify":
        verify(read_plan(sys.argv[2])[int(sys.argv[3])], Path(sys.argv[4]).read_text(encoding="utf-8", errors="replace"), UI_TARGET)
    elif command == "plan-focus":
        available = discover(sys.argv[2], UI_TARGET)
        selected = [line.strip() for line in Path(sys.argv[3]).read_text(encoding="utf-8").splitlines()
                    if line.strip() and not line.lstrip().startswith("#")]
        if not selected or len(set(selected)) != len(selected) or not set(selected).issubset(available):
            raise SystemExit("Invalid explicit focused test selection")
        Path(sys.argv[4]).write_text(json.dumps(selected, indent=2) + "\n", encoding="utf-8")
        print(f"Focused plan: {len(selected)} of {len(available)} UI tests; not full regression.")
    elif command == "verify-focus":
        selected = json.loads(Path(sys.argv[2]).read_text(encoding="utf-8"))
        if not selected or len(set(selected)) != len(selected) or any(not t.startswith(UI_TARGET + "/") for t in selected):
            raise SystemExit("Invalid focused test plan")
        verify(selected, Path(sys.argv[3]).read_text(encoding="utf-8", errors="replace"), UI_TARGET)
    elif command == "plan-unit":
        tests = discover(sys.argv[2], UNIT_TARGET)
        Path(sys.argv[3]).write_text(json.dumps(tests, indent=2) + "\n", encoding="utf-8")
        print(f"Complete unit plan: {len(tests)} tests")
    elif command == "verify-unit":
        expected = json.loads(Path(sys.argv[2]).read_text(encoding="utf-8"))
        if not expected or len(set(expected)) != len(expected) or any(not t.startswith(UNIT_TARGET + "/") for t in expected):
            raise SystemExit("Invalid unit test plan")
        verify(expected, Path(sys.argv[3]).read_text(encoding="utf-8", errors="replace"), UNIT_TARGET)
    else:
        raise SystemExit("Unknown command")

if __name__ == "__main__":
    main()
