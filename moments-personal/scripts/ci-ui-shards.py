#!/usr/bin/env python3
"""Fail-closed XCTest discovery, weighted UI partition, and exact execution proof."""
import json
import re
import sys
from pathlib import Path

SHARDS = 4
UI_TARGET = "MomentsPersonalUITests"
UNIT_TARGET = "MomentsPersonalTests"
# Measured 12 completed shards from 47755684640, 47803243913,
# 47804781669 and 47860189492. Rounded-up median of successful runs;
# if no success, use the larger of prior/default weight and failure median.
# Weights schedule tests only; never affect selection or acceptance.
UNIT_RESERVE = 120  # Integrated 160 native units took 98.9s (117.9s wall) in 47961528685.
WEIGHTS = {
    "testKitPhotoLayoutSeparateFromStickerTemplates": 60,
    "testVectorKitNativeLabelEditingAndUndo": 60,
    "testVectorKitDecorFromExistingInspector": 17,
    "testVectorKitTrackerNativeToggle": 40,
    "testVectorKitTemplateNormalTrayPreviewAndApply": 34,
    "testObjectAtlasAlternativePreviewThenApply": 30,
    "testObjectAtlasNormalTrayPreviewApplyUndo": 68,
    "testAddIndependentTextUndoRedoAndRestart": 94,
    "testAutoLayoutPreviewCancelApplyAndUndo": 23,
    "testBlankSecondaryTextDoesNotCreateAStoredObject": 64,
    "testCalendarBannerReturnRestoresBrowsePosition": 24,
    "testCalendarDateSwipeDoesNotOpenJournalAndTapStillWorks": 138,
    "testCalendarMonthAndTabContextSurvivesRepeatedPaperNavigation": 92,
    "testChinesePreviewUsesStableNavigationAndDirectSearch": 39,
    "testCollectionSearchRenameAndReuseToday": 112,
    "testCustomNotebookCreatePageBrowseAndReopen": 117,
    "testEditorCollectionTapPlacesAndSelectsWithoutDateSelection": 59,
    "testEmptyCollectionCanAddExistingStickerWithoutLeavingCategory": 84,
    "testExistingJournalOpensEditableAndKeepsZoomThroughOriginalPhoto": 35,
    "testGlobalCreateStickersShowsDefaultAndEmptyCategoryImport": 48,
    "testIndependentTextEditsOnPaperAndUndoRestoresOriginal": 68,
    "testIterationColdLaunchWithPersistedLegacyPhotoJournal": 52,
    "testJournalSharePreviewCanSwitchFormatAndCancelWithoutEditing": 19,
    "testJournalShareSocialCardTemplateAndBrandStayInPreview": 18,
    "testLibraryImportPhotoPickerCancelKeepsNamedCategory": 23,
    "testMixedJournalBrowseSurfacesOpenOneCompositionAndKeepStickerLibrarySeparate": 31,
    "testNewNotebookHasCleanNavigationAndNoBlankJournalAfterDone": 30,
    "testNotebookFirstCoverIsCentered": 24,
    "testPaperChoiceCommitsUndoAndRestart": 58,
    "testPhotoReaderPreviewAndStyleCancelPreserveOriginal": 72,
    "testPhysicalBookPinchReflowsWithoutOpeningEditor": 22,
    "testPhysicalPaperPinchOnPhotoChangesViewportNotObject": 28,
    "testPhysicalStickerPinchDoesNotOpenOrSelectTile": 21,
    "testReuseStickerRotateAndRemoveCollectionWithoutDeletingPlacement": 114,
    "testSavedPhotoSourcesSwitchWithoutAddingAnotherPlacement": 18,
    "testSearchResultReturnsToSameSearch": 35,
    "testSelectedStickerFlatShareIsSeparateFromEditableGift": 22,
    "testSelectedStickerPinchPreservesSelectionAndNextTapWorks": 23,
    "testSourcePreviewHasUnifiedDockAndReturnsToSameJournal": 13,
    "testStartupWithPersistedLegacyPhotoJournalAndRepeatedColdLaunch": 74,
    "testStickerGridCanResizeAndOpenSameSticker": 24,
    "testStickerLibrarySweepAcrossRowAndColumnAndSelectAll": 31,
    "testStickerModalSwipeFormatsAndOutsideDismissKeepLibraryContext": 27,
    "testStickerOriginalPreviewReturnsToSameDrawerWithoutEditing": 21,
    "testStickerShareFormatsPreserveDefaultAndSourceAccess": 18,
    "testStickerShareStudioChangesOutlineAndSizeWithoutSwitchingFormat": 32,
    "testStickerSourceDragDoesNotSwitchFormatOrOpenOriginal": 20,
    "testStickerSweepEdgeAutoScrollDoesNotOpenDetail": 44,
    "testSwipeAcrossJournalCoversDoesNotEnterEditor": 24,
    "testThemePersistsAndCancelPhotoSourceKeepsEditorOpen": 45,
    "testTrayAndCollectionManagementShareSelectAllWithoutJournalWritesUntilConfirmed": 60,
    "testTrayUsesNamedCollectionWithoutInheritingLibraryRecentFilter": 20,
    "testTwentyCoverOpenReturnCyclesKeepSameEditableJournalAndAnchor": 46,
    "testUnfinishedWritingAppearsInJournalsAfterRestart": 39,
    "testV3PhotoShapeInspectorAndOnPaperCrop": 31,
    "testWorkSendShowsSelectedStickerAndSourceOptInDefaultsOff": 17,
    "testWriteTodayAndOpenSameEntryFromAllThreeRoutesAfterRestart": 91,
}
# One real restart for iteration feedback; keep the original three-restart
# stress test in full inventory and strict affected analysis.
SMOKE = 'testIterationColdLaunchWithPersistedLegacyPhotoJournal'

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

def partition(tests, count=SHARDS, unit_reserve=0):
    if len(tests) < count or count < 1 or unit_reserve < 0:
        raise SystemExit("Invalid UI shard count or unit reserve")
    shards = [[] for _ in range(count)]
    loads = [unit_reserve] + [0] * (count - 1)
    ordered = sorted(tests, key=lambda t: (-WEIGHTS.get(t.rsplit("/", 1)[-1], 60), t))
    for position, test in enumerate(ordered):
        # Reserve room for native units on ui-0. Even a tiny checkpoint
        # must assign at least one UI test to every declared shard.
        empty = [i for i in range(count) if not shards[i]]
        eligible = empty if len(ordered) - position == len(empty) else range(count)
        index = min(eligible, key=lambda i: (loads[i], i))
        shards[index].append(test)
        loads[index] += WEIGHTS.get(test.rsplit("/", 1)[-1], 60)
    assert sorted(test for shard in shards for test in shard) == sorted(tests)
    assert all(shards)
    return [sorted(shard) for shard in shards], loads

def read_plan(path):
    shards = json.loads(Path(path).read_text(encoding="utf-8"))
    if not isinstance(shards, list) or not 1 <= len(shards) <= SHARDS or not all(isinstance(s, list) and s for s in shards):
        raise SystemExit("Invalid shard plan")
    all_tests = [test for shard in shards for test in shard]
    if len(set(all_tests)) != len(all_tests):
        raise SystemExit("Duplicate tests in shard plan")
    return shards

def normalize_interleaved_xctest(log):
    # 47961528685: app stderr interrupted the XCTest outcome token:
    # "... ]' p2026-12-08 ... MomentsPersonal[3626:19080] [Client] XPC connection interrupted\nassed (0.003 seconds)."
    # Recover only a complete, exact outcome with the observed diagnostic
    # format. Unknown truncation/missing results still fail closed.
    return re.sub(
        r"(Test Case '-\[MomentsPersonal(?:UI)?Tests\.\w+\s+test\w+\]' )p"
        r"\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d+\+\d{4} "
        r"MomentsPersonal\[\d+:\d+\] \[Client\] XPC connection interrupted\r?\n"
        r"assed(?= \([\d.]+ seconds\)\.)",
        r"\g<1>passed", log,
    )

def verify(expected, log, target):
    # Apple's XCTest log prints Objective-C-style test case identifiers.
    log = normalize_interleaved_xctest(log)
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
        shards, loads = partition(discover(sys.argv[2], UI_TARGET), unit_reserve=UNIT_RESERVE)
        Path(sys.argv[3]).write_text(json.dumps(shards, indent=2) + "\n", encoding="utf-8")
        print(f"Complete UI plan: {sum(map(len, shards))} tests, shard sizes {list(map(len, shards))}, estimated seconds {loads}")
    elif command == "plan-checkpoint":
        inventory = discover(sys.argv[2], UI_TARGET)
        mode, extra = sys.argv[4:6]
        names = [n.strip() for n in extra.split(",") if n.strip()]
        if mode not in {"iteration", "checkpoint"} or (mode == "checkpoint" and not names) or len(names) != len(set(names)):
            raise SystemExit("Invalid iteration/checkpoint request")
        selected = set()
        for name in names + [SMOKE]:
            match = [t for t in inventory if t == name or t.rsplit("/", 1)[-1] == name]
            if len(match) != 1:
                raise SystemExit("Unknown or ambiguous checkpoint test: " + name)
            selected.add(match[0])
        # One to three selected UI tests stay on the build runner. Larger
        # checkpoints use bounded parallelism; no extra simulators for smoke.
        count = 1 if len(selected) <= 3 else min(SHARDS, (len(selected) + 3) // 4)
        plan, loads = partition(sorted(selected), count, unit_reserve=UNIT_RESERVE)
        Path(sys.argv[3]).write_text(json.dumps(plan, indent=2) + "\n", encoding="utf-8")
        print(f"{mode}: {len(selected)}/{len(inventory)} UI methods; estimated seconds {loads}")
    elif command == "plan-repair":
        inventory = discover(sys.argv[2], UI_TARGET)
        names = [n.strip() for n in sys.argv[5].split(",") if n.strip()]
        if not 1 <= len(names) <= 8 or len(names) != len(set(names)):
            raise SystemExit("Repair requires 1–8 distinct UI methods")
        selected = set()
        for name in names + [SMOKE]:
            match = [t for t in inventory if t == name or t.rsplit("/",1)[-1] == name]
            if len(match) != 1:
                raise SystemExit("Unknown or ambiguous repair method: " + name)
            selected.add(match[0])
        remaining = sorted(set(inventory)-selected)
        if not remaining:
            raise SystemExit("Empty remainder: use full")
        first, first_load = partition(sorted(selected),1)
        rest, rest_load = partition(remaining,min(SHARDS,len(remaining)))
        assert not selected.intersection(remaining)
        assert sorted(selected|set(remaining)) == inventory
        Path(sys.argv[3]).write_text(json.dumps(first,indent=2)+"\n",encoding="utf-8")
        Path(sys.argv[4]).write_text(json.dumps(rest,indent=2)+"\n",encoding="utf-8")
        print(f"Repair-first: {len(selected)} priority UI + all units; {len(remaining)} remaining UI; estimates {first_load}/{rest_load}")
    elif command == "plan-focus":
        all_tests = discover(sys.argv[2], UI_TARGET)
        requested = [name.strip() for name in sys.argv[4].split(",") if name.strip()]
        if not requested or len(set(requested)) != len(requested):
            raise SystemExit("Focus requires explicit, unique UI method names")
        selected = []
        for name in requested:
            matches = [test for test in all_tests if test.rsplit("/", 1)[-1] == name or test == name]
            if len(matches) != 1:
                raise SystemExit(f"Unknown or ambiguous focus test: {name}")
            selected.extend(matches)
        if len(set(selected)) != len(selected):
            raise SystemExit("Duplicate resolved focus methods")
        shards, loads = partition(selected, min(SHARDS, len(selected)))
        Path(sys.argv[3]).write_text(json.dumps(shards, indent=2) + "\n", encoding="utf-8")
        print(f"FOCUSED ONLY: {len(selected)}/{len(all_tests)} UI methods, sizes {list(map(len, shards))}, estimated seconds {loads}")
    elif command == "list-focus":
        for shard in read_plan(sys.argv[2]):
            for test in shard:
                print(test)
    elif command == "verify-focus":
        verify([test for shard in read_plan(sys.argv[2]) for test in shard], Path(sys.argv[3]).read_text(encoding="utf-8", errors="replace"), UI_TARGET)
    elif command == "list":
        for test in read_plan(sys.argv[2])[int(sys.argv[3])]:
            print(test)
    elif command == "verify":
        verify(read_plan(sys.argv[2])[int(sys.argv[3])], Path(sys.argv[4]).read_text(encoding="utf-8", errors="replace"), UI_TARGET)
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
