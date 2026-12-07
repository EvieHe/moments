#!/usr/bin/env python3
"""Fail-closed XCTest discovery, weighted UI partition, and exact execution proof."""
import json
import re
import sys
from pathlib import Path

SHARDS = 4
UI_TARGET = "MomentsPersonalUITests"
UNIT_TARGET = "MomentsPersonalTests"
# Conservative recent passing durations from 47751418620 / 47755684640.
# Unit lane reserves 110s. Unresolved cases retain conservative estimates.
UNIT_LANE_WEIGHT = 110
WEIGHTS = {
    "testAddIndependentTextUndoRedoAndRestart": 92,
    "testAutoLayoutPreviewCancelApplyAndUndo": 54,
    "testBlankSecondaryTextDoesNotCreateAStoredObject": 104,
    "testCalendarBannerReturnRestoresBrowsePosition": 32,
    "testCalendarDateSwipeDoesNotOpenJournalAndTapStillWorks": 35,
    "testCalendarMonthAndTabContextSurvivesRepeatedPaperNavigation": 185,
    "testChinesePreviewUsesStableNavigationAndDirectSearch": 21,
    "testCollectionSearchRenameAndReuseToday": 81,
    "testCustomNotebookCreatePageBrowseAndReopen": 127,
    "testEditorCollectionTapPlacesAndSelectsWithoutDateSelection": 102,
    "testEmptyCollectionCanAddExistingStickerWithoutLeavingCategory": 37,
    "testExistingJournalOpensEditableAndKeepsZoomThroughOriginalPhoto": 32,
    "testIndependentTextEditsOnPaperAndUndoRestoresOriginal": 219,
    "testIterationColdLaunchWithPersistedLegacyPhotoJournal": 83,
    "testJournalSharePreviewCanSwitchFormatAndCancelWithoutEditing": 30,
    "testJournalShareSocialCardTemplateAndBrandStayInPreview": 64,
    "testMixedJournalBrowseSurfacesOpenOneCompositionAndKeepStickerLibrarySeparate": 43,
    "testNewNotebookHasCleanNavigationAndNoBlankJournalAfterDone": 35,
    "testNotebookFirstCoverIsCentered": 30,
    "testPaperChoiceCommitsUndoAndRestart": 57,
    "testPhotoReaderPreviewAndStyleCancelPreserveOriginal": 73,
    "testPhysicalBookPinchReflowsWithoutOpeningEditor": 25,
    "testPhysicalPaperPinchOnPhotoChangesViewportNotObject": 28,
    "testPhysicalStickerPinchDoesNotOpenOrSelectTile": 21,
    "testReuseStickerRotateAndRemoveCollectionWithoutDeletingPlacement": 92,
    "testSavedPhotoSourcesSwitchWithoutAddingAnotherPlacement": 18,
    "testSearchResultReturnsToSameSearch": 28,
    "testSelectedStickerFlatShareIsSeparateFromEditableGift": 27,
    "testSourcePreviewHasUnifiedDockAndReturnsToSameJournal": 16,
    "testStartupWithPersistedLegacyPhotoJournalAndRepeatedColdLaunch": 83,
    "testStickerGridCanResizeAndOpenSameSticker": 27,
    "testStickerModalSwipeFormatsAndOutsideDismissKeepLibraryContext": 28,
    "testStickerOriginalPreviewReturnsToSameDrawerWithoutEditing": 24,
    "testStickerShareFormatsPreserveDefaultAndSourceAccess": 18,
    "testStickerShareStudioChangesOutlineAndSizeWithoutSwitchingFormat": 31,
    "testStickerSourceDragDoesNotSwitchFormatOrOpenOriginal": 25,
    "testSwipeAcrossJournalCoversDoesNotEnterEditor": 28,
    "testThemePersistsAndCancelPhotoSourceKeepsEditorOpen": 48,
    "testTrayUsesNamedCollectionWithoutInheritingLibraryRecentFilter": 22,
    "testTwentyCoverOpenReturnCyclesKeepSameEditableJournalAndAnchor": 46,
    "testUnfinishedWritingAppearsInJournalsAfterRestart": 39,
    "testV3PhotoShapeInspectorAndOnPaperCrop": 33,
    "testWorkSendShowsSelectedStickerAndSourceOptInDefaultsOff": 17,
    "testWriteTodayAndOpenSameEntryFromAllThreeRoutesAfterRestart": 54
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

def partition(tests, count=SHARDS, unit_lane=False):
    if len(tests) < count:
        raise SystemExit("Fewer UI tests than shards")
    shards = [[] for _ in range(count)]
    loads = [0] * count
    if unit_lane:
        loads[0] = UNIT_LANE_WEIGHT
    for test in sorted(tests, key=lambda t: (-WEIGHTS.get(t.rsplit("/", 1)[-1], 60), t)):
        index = min(range(count), key=lambda i: (loads[i], i))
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
        shards, loads = partition(discover(sys.argv[2], UI_TARGET), unit_lane=True)
        Path(sys.argv[3]).write_text(json.dumps(shards, indent=2) + "\n", encoding="utf-8")
        print(f"Complete UI plan: {sum(map(len, shards))} tests, shard sizes {list(map(len, shards))}, estimated seconds including unit lane 0 {loads}")
    elif command == "full-suites":
        shards = read_plan(sys.argv[2])
        if len(shards) != SHARDS:
            raise SystemExit("Full gate requires complete four-lane plan")
        print("suites=" + json.dumps(["ui-0-unit"] + [f"ui-{i}" for i in range(1, SHARDS)], separators=(",", ":")))
    elif command == "plan-repair":
        inventory = discover(sys.argv[2], UI_TARGET)
        requested = [name.strip() for name in sys.argv[5].split(",") if name.strip()]
        if not requested or len(requested)>8 or len(set(requested))!=len(requested):
            raise SystemExit("Repair requires 1–8 distinct explicit UI method names")
        selected = set()
        for name in requested + [SMOKE]:
            match = [t for t in inventory if t == name or t.rsplit("/", 1)[-1] == name]
            if len(match)!=1:
                raise SystemExit("Unknown or ambiguous repair method: " + name)
            selected.add(match[0])
        remaining = sorted(set(inventory)-selected)
        if not remaining:
            raise SystemExit("No remaining UI: run full instead")
        assert selected.isdisjoint(remaining)
        assert sorted(selected|set(remaining)) == inventory
        first, first_load = partition(sorted(selected),1)
        rest, rest_load = partition(remaining,min(SHARDS,len(remaining)))
        Path(sys.argv[3]).write_text(json.dumps(first,indent=2)+"\n")
        Path(sys.argv[4]).write_text(json.dumps(rest,indent=2)+"\n")
        print(f"Repair-first: {len(selected)} priority UI + all units; remaining {len(remaining)} UI after success; estimated first UI {first_load}, remaining lanes {rest_load}")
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
        plan, loads = partition(sorted(selected), count)
        Path(sys.argv[3]).write_text(json.dumps(plan, indent=2) + "\n", encoding="utf-8")
        print(f"{mode}: {len(selected)}/{len(inventory)} UI methods; estimated seconds {loads}")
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
