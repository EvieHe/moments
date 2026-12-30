#!/usr/bin/env python3
"""Fail-closed XCTest discovery, weighted UI partition, and exact execution proof."""
import json
import re
import sys
from pathlib import Path

SHARDS = 6
UI_TARGET = "MomentsPersonalUITests"
UNIT_TARGET = "MomentsPersonalTests"
# Refreshed from 49155561939 and 49174717543: all 97 UI methods had
# raw XCTest durations in both runs. Use the slower observation rounded
# up to 5 seconds, and preserve prior values for methods not in these runs.
# Weights schedule tests only; never affect selection or acceptance.
# 49936644434 ran 655 units on ui-0. Keep the 35 minute limit
# and the existing Mac concurrency cap, leaving room for simulator setup.
UNIT_RESERVE = 240
WEIGHTS = {
    "testNotebookDenseReaderSurvivesOpenPauseAndReverseTurns": 120,
    "testTideBrowseModeSwitchKeepsPageAndReaderPath": 95,
    # 49896273182, ui-2: a previously unweighted 335s case cost over
    # five default slots. Rebalance by observed duration, keeping all tests.
    "testDailyRibbonThirtyRecordsPinchAndSettings": 350,
    "testAddIndependentTextUndoRedoAndRestart": 190,
    "testAppliedMultiLayoutRestoresIndividualPhotoAndStickerEditing": 185,
    "testAppliedStudioTemplateFirstTapRestoresIndependentEditing": 155,
    "testAutoLayoutArtRecipeSurvivesTemplateSwitchAndAppliesOnce": 80,
    "testAutoLayoutPreviewCancelApplyAndUndo": 140,
    "testBlankSecondaryTextDoesNotCreateAStoredObject": 180,
    "testCalendarBannerReturnRestoresBrowsePosition": 50,
    "testCalendarDateSwipeDoesNotOpenJournalAndTapStillWorks": 95,
    "testCalendarMonthAndTabContextSurvivesRepeatedPaperNavigation": 115,
    "testCanvasArtNormalEditorPreviewApplyUndoAndOriginal": 205,
    "testChinesePreviewUsesStableNavigationAndDirectSearch": 15,
    "testCollectionSearchRenameAndReuseToday": 105,
    "testCompositionCurrentPagePreviewCancelApplyUndo": 55,
    "testContentDrawerShowsImportSourcesBeforeStickerCollection": 85,
    "testContinuousDecorationInsertionKeepsLibraryAndUndo": 45,
    "testCustomNotebookCreatePageBrowseAndReopen": 140,
    "testDailyEmptyCollectionPagingAndEdgeBackDoNotCreateJournal": 55,
    "testDailyGenerateInNotebookPreservesDiaryAndCancelDoesNotCreatePage": 55,
    "testDailyOnlyStickerDetailStyleAndExplicitRestore": 75,
    "testDensePhotoJournalOpensEditorWithBoundedPreviewResolution": 30,
    "testDirectLayoutStationaryHoldSwapsOnlyTwoSlots": 50,
    "testEditorCollectionTapPlacesAndSelectsWithoutDateSelection": 65,
    "testEditorDoneButtonRemainsHorizontalWithPopulatedToolbar": 65,
    "testEmptyCollectionCanAddExistingStickerWithoutLeavingCategory": 40,
    "testExistingJournalOpensEditableAndKeepsZoomThroughOriginalPhoto": 30,
    "testGlobalCaptureDirectPhotoPickerCancelDoesNotCreateJournal": 85,
    "testGlobalCapturePickerSelectionUsesExistingTodayJournal": 100,
    "testGridLayoutShowsIndependentSpacingControls": 60,
    "testIndependentTextEditsOnPaperAndUndoRestoresOriginal": 80,
    "testIterationColdLaunchWithPersistedLegacyPhotoJournal": 40,
    "testJournalSharePreviewCanSwitchFormatAndCancelWithoutEditing": 40,
    "testJournalShareSocialCardTemplateAndBrandStayInPreview": 40,
    "testKitPhotoLayoutSeparateFromStickerTemplates": 120,
    "testLibraryImportPhotoPickerCancelKeepsNamedCategory": 30,
    "testMediaCornerActionsOpenForPhotoAndSticker": 85,
    "testMixedJournalBrowseSurfacesOpenOneCompositionAndKeepStickerLibrarySeparate": 50,
    "testNewFixedPaperCanvasShowsPortraitBounds": 30,
    "testNewNotebookHasCleanNavigationAndNoBlankJournalAfterDone": 105,
    "testNotebookFirstCoverIsCentered": 25,
    "testObjectAtlasAlternativePreviewThenApply": 45,
    "testObjectAtlasNormalTrayPreviewApplyUndo": 55,
    "testPaperChoiceCommitsUndoAndRestart": 95,
    "testPaperImportShowsBothModesWithoutSecondPickerAndCancelIsZeroWrite": 55,
    "testPaperMultiSelectUsesCurrentCanvasAndArtScope": 50,
    "testPaperPickerPhotoModeCommitsOnceAndRestoresIndependentEditing": 120,
    "testPaperTapSwitchesThreeGroupsWithoutChangingToolOrHistory": 80,
    "testPhotoReaderPreviewAndStyleCancelPreserveOriginal": 75,
    "testPhysicalBlankPaperPairChangesViewportWithoutHistory": 35,
    "testPhysicalBookPinchReflowsWithoutOpeningEditor": 20,
    "testPhysicalPaperPinchOnPhotoChangesViewportNotObject": 35,
    "testPhysicalStickerPinchDoesNotOpenOrSelectTile": 20,
    "testPrimaryTextSpecialistUsesSameCancelableInput": 45,
    "testR6FixedWorkspaceAcrossEmptyFrameAndShapePanel": 85,
    "testR6GlobalGradePersistsAndUndoDoesNotResizePaper": 90,
    "testReaderEditorWorkspaceKeepsSamePaperAndNoChromeSeam": 55,
    "testReaderPageTurnsReturnToExactPageAndCancelShortDrag": 35,
    "testReuseStickerRotateAndRemoveCollectionWithoutDeletingPlacement": 80,
    "testSavedPhotoSourcesSwitchWithoutAddingAnotherPlacement": 40,
    "testSearchResultReturnsToSameSearch": 30,
    "testSelectedCalendarDayShowsFivePhotosBelowCalendar": 40,
    "testSelectedPaperStickerDragUndoRedoAndColdRestart": 65,
    "testSelectedStickerFlatShareIsSeparateFromEditableGift": 40,
    "testSelectedStickerPinchPreservesSelectionAndNextTapWorks": 30,
    "testSettingsShowsInstalledAndVerifiedHistoricalBuildNotes": 20,
    "testSourcePreviewHasUnifiedDockAndReturnsToSameJournal": 25,
    "testStartupWithPersistedLegacyPhotoJournalAndRepeatedColdLaunch": 70,
    "testStickerArtV6ColorOnlyAdjustmentAndReset": 30,
    "testStickerDetailArtPreviewCancelAndSave": 45,
    "testStickerGridCanResizeAndOpenSameSticker": 30,
    "testStickerLibrarySweepAcrossRowAndColumnAndSelectAll": 35,
    "testStickerModalSwipeFormatsAndOutsideDismissKeepLibraryContext": 30,
    "testStickerOriginalPreviewReturnsToSameDrawerWithoutEditing": 20,
    "testStickerShareFormatsPreserveDefaultAndSourceAccess": 35,
    "testStickerShareStudioChangesOutlineAndSizeWithoutSwitchingFormat": 45,
    "testStickerSourceDragDoesNotSwitchFormatOrOpenOriginal": 25,
    "testStickerSweepEdgeAutoScrollDoesNotOpenDetail": 60,
    "testStickerTabShowsDefaultAndEmptyCategoryImport": 20,
    "testSupplementalDecorationSearchInsertAndUndo": 40,
    "testSwipeAcrossJournalCoversDoesNotEnterEditor": 30,
    "testTextMenusRememberSelectionAndKeyboardDoesNotResizePaper": 75,
    "testTextPaperColorSamplingDoesNotShiftCanvas": 80,
    "testTextSpecialistControlsAndEraserEntry": 65,
    "testTextStyleHistoryAndSpecialistCopyDeleteKeepNormalSelection": 55,
    "testThemePersistsAndCancelPhotoSourceKeepsEditorOpen": 60,
    "testTrayAndCollectionManagementShareSelectAllWithoutJournalWritesUntilConfirmed": 90,
    "testTrayUsesNamedCollectionWithoutInheritingLibraryRecentFilter": 50,
    "testTwentyCoverOpenReturnCyclesKeepSameEditableJournalAndAnchor": 100,
    "testUnfinishedWritingAppearsInJournalsAfterRestart": 55,
    "testV3PhotoShapeInspectorAndOnPaperCrop": 45,
    "testVectorAtlasArtRecipeSurvivesSwitchAndUndo": 65,
    "testVectorKitDecorFromExistingInspector": 40,
    "testVectorKitNativeLabelEditingAndUndo": 60,
    "testVectorKitTemplateNormalTrayPreviewAndApply": 75,
    "testVectorKitTrackerNativeToggle": 55,
    "testWorkReceiveFilePreviewDestinationAndDuplicateReceipt": 45,
    "testWorkSendShowsSelectedStickerAndSourceOptInDefaultsOff": 25,
    "testWriteTodayAndOpenSameEntryFromAllThreeRoutesAfterRestart": 85,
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
