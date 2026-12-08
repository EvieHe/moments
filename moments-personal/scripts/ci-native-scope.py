#!/usr/bin/env python3
"""Conservative native scope based on a proven successful prior snapshot."""
import importlib.util
import json
import os
import re
import subprocess
import sys
import urllib.parse
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
P = "moments-personal/"
spec = importlib.util.spec_from_file_location("shards", HERE / "ci-ui-shards.py")
shards = importlib.util.module_from_spec(spec)
spec.loader.exec_module(shards)

# Explicit path ownership, not a claim of a complete Swift dependency graph.
# Shared, unknown, resource, project, test-helper and policy changes fail wide.
GROUPS = {
    "notebooks": (
        {"NotebookDensity.swift", "NotebookBrowserSupport.swift", "JournalBrowseContent.swift", "JournalPaperPreview.swift", "JournalMotion.swift"},
        {"testCustomNotebookCreatePageBrowseAndReopen", "testMixedJournalBrowseSurfacesOpenOneCompositionAndKeepStickerLibrarySeparate",
         "testCalendarBannerReturnRestoresBrowsePosition", "testSwipeAcrossJournalCoversDoesNotEnterEditor",
         "testCalendarDateSwipeDoesNotOpenJournalAndTapStillWorks", "testSearchResultReturnsToSameSearch",
         "testTwentyCoverOpenReturnCyclesKeepSameEditableJournalAndAnchor"}),
    "sticker-detail": (
        {"StickerSourceFraming.swift", "StickerPreviewDrawer.swift"},
        {"testStickerSourceDragDoesNotSwitchFormatOrOpenOriginal", "testStickerModalSwipeFormatsAndOutsideDismissKeepLibraryContext",
         "testStickerOriginalPreviewReturnsToSameDrawerWithoutEditing", "testStickerShareFormatsPreserveDefaultAndSourceAccess",
         "testCollectionSearchRenameAndReuseToday"}),
    "capture": (
        {"Capture/CaptureTouchHost.swift", "Capture/JournalPhotoBatchChooser.swift", "Capture/JournalSubjectLiftService.swift",
         "PersonalCapture.swift", "NotebookTargetGeometry.swift"},
        {"testSourcePreviewHasUnifiedDockAndReturnsToSameJournal", "testExistingJournalOpensEditableAndKeepsZoomThroughOriginalPhoto",
         "testSavedPhotoSourcesSwitchWithoutAddingAnotherPlacement", "testEditorCollectionTapPlacesAndSelectsWithoutDateSelection",
         "testCustomNotebookCreatePageBrowseAndReopen", "testThemePersistsAndCancelPhotoSourceKeepsEditorOpen",
         "testGlobalCaptureDirectPhotoPickerCancelDoesNotCreateJournal","testGlobalCapturePickerSelectionUsesExistingTodayJournal"}),
    "editor": (
        {"EditorV3CropArtwork.swift", "EditorV3Geometry.swift", "EditorV3Inspector.swift", "JournalPhotoMask.swift",
         "JournalTextMetrics.swift", "PaperAlignment.swift", "PaperBoardGeometry.swift", "PaperObjectEditor.swift", "StickerContourCache.swift"},
        {"testV3PhotoShapeInspectorAndOnPaperCrop", "testPhotoReaderPreviewAndStyleCancelPreserveOriginal",
         "testAddIndependentTextUndoRedoAndRestart", "testIndependentTextEditsOnPaperAndUndoRestoresOriginal",
         "testBlankSecondaryTextDoesNotCreateAStoredObject", "testReuseStickerRotateAndRemoveCollectionWithoutDeletingPlacement",
         "testPaperChoiceCommitsUndoAndRestart", "testUnfinishedWritingAppearsInJournalsAfterRestart"}),
    "collection": (
        {"CollectionAddSheet.swift", "StickerSweepSelection.swift"},
        {"testEmptyCollectionCanAddExistingStickerWithoutLeavingCategory", "testCollectionSearchRenameAndReuseToday",
         "testTrayUsesNamedCollectionWithoutInheritingLibraryRecentFilter", "testEditorCollectionTapPlacesAndSelectsWithoutDateSelection",
         "testStickerLibrarySweepAcrossRowAndColumnAndSelectAll", "testStickerSweepEdgeAutoScrollDoesNotOpenDetail",
         "testTrayAndCollectionManagementShareSelectAllWithoutJournalWritesUntilConfirmed",
         "testSelectedStickerPinchPreservesSelectionAndNextTapWorks", "testPhysicalStickerPinchDoesNotOpenOrSelectTile",
         "testStickerTabShowsDefaultAndEmptyCategoryImport", "testLibraryImportPhotoPickerCancelKeepsNamedCategory"}),
    "vector-kit": (
        {"VectorKitBundle.swift","VectorKitPlanner.swift","VectorKitComponentArt.swift","VectorKitLibrary.swift",
         "JournalTemplateComposition.swift","JournalStickerAlpha.swift","TemplateStickerTrim.swift","KitLabelTypography.swift","KitMultiFieldEditor.swift","KitPhotoLayoutReview.swift"},
        {"testVectorKitTemplateNormalTrayPreviewAndApply","testVectorKitNativeLabelEditingAndUndo",
         "testVectorKitTrackerNativeToggle","testVectorKitDecorFromExistingInspector","testKitPhotoLayoutSeparateFromStickerTemplates",
         "testObjectAtlasNormalTrayPreviewApplyUndo","testObjectAtlasAlternativePreviewThenApply",
         "testReuseStickerRotateAndRemoveCollectionWithoutDeletingPlacement","testAutoLayoutPreviewCancelApplyAndUndo"}),
    "export": (
        {"JournalExport.swift"},
        {"testJournalSharePreviewCanSwitchFormatAndCancelWithoutEditing", "testStickerShareFormatsPreserveDefaultAndSourceAccess",
         "testPhotoReaderPreviewAndStyleCancelPreserveOriginal"}),
}
SMOKE = {"testStartupWithPersistedLegacyPhotoJournalAndRepeatedColdLaunch"}
# Known historical unresolved path stays in every required affected run until
# a full successful baseline has been established; full mode already includes it.
OPEN = {"testCustomNotebookCreatePageBrowseAndReopen"}

def say(message):
    print(message, file=sys.stderr, flush=True)
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a", encoding="utf-8") as out:
            out.write(message + "\n")

def classify(paths):
    selected = set(SMOKE) | set(OPEN)
    for path in paths:
        if path.startswith(P+"docs/") or path in (P+"ACCEPTANCE.md", "AGENTS.md"):
            continue
        if path.startswith(P+"Tests/") and path.endswith(".swift"):
            # All native unit tests execute on every affected gate.
            continue
        if path.startswith(P+"App/") and path.endswith(".swift"):
            app = path[len(P+"App/"):]
            matches = [names for files, names in GROUPS.values() if app in files]
            if matches:
                for names in matches:
                    selected |= names
                continue
        if path in {P+"scripts/ci-fast.py", P+"scripts/verify-fast-gestures.sh",
                    P+"scripts/fast-gesture-check.swift", P+"scripts/verify-editor-v3-geometry.sh",
                    P+"scripts/editor-v3-geometry-check.swift", P+"scripts/verify-notebook-density.sh",
                    P+"scripts/notebook-density-check.swift"}:
            continue
        return "full", set()
    return "affected", selected

def self_check():
    assert classify({P+"App/StickerSourceFraming.swift"})[0] == "affected"
    assert "testStickerSourceDragDoesNotSwitchFormatOrOpenOriginal" in classify({P+"App/StickerSourceFraming.swift"})[1]
    assert "testV3PhotoShapeInspectorAndOnPaperCrop" in classify({P+"App/EditorV3Geometry.swift"})[1]
    assert classify({P+"App/PersonalRoot.swift"})[0] == "full"
    assert classify({P+"App/PersonalStore.swift"})[0] == "full"
    assert classify({P+"App/Future.swift"})[0] == "full"
    assert classify({P+"UITests/PersonalNavigationTests.swift"})[0] == "full"
    assert classify({P+"Tests/PersonalStoreTests.swift"})[0] == "affected"
    assert classify({".github/workflows/moments-personal.yml"})[0] == "full"
    assert classify({P+"project.yml"})[0] == "full"
    assert classify({P+"docs/foo.md"}) == classify(set())
    assert "testStickerSweepEdgeAutoScrollDoesNotOpenDetail" in classify({P+"App/StickerSweepSelection.swift"})[1]
    assert "testKitPhotoLayoutSeparateFromStickerTemplates" in classify({P+"App/KitPhotoLayoutReview.swift"})[1]
    inventory = set(shards.discover(ROOT/P/"UITests",shards.UI_TARGET))
    for _, names in GROUPS.values():
        assert len(resolve_extra(",".join(sorted(names)),inventory)) == len(names)
    say("Native scope policy: base + collection/vector mapping and actual inventory checks passed.")

def api(path):
    token = os.environ["GH_TOKEN"]
    host = os.environ.get("GITHUB_API_URL", "https://api.github.com")
    request = urllib.request.Request(host + path, headers={
        "Authorization": "Bearer " + token,
        "Accept": "application/vnd.github+json",
        "X-GitHub-Api-Version": "2022-11-28",
    })
    with urllib.request.urlopen(request, timeout=8) as response:
        return json.load(response)

def qualifies(jobs):
    if not any(j.get('name') == 'Device SDK build (unsigned arm64)' and j.get('conclusion') == 'success' for j in jobs):
        return False
    # A compile-only or manual focused diagnostic can never become a baseline.
    for job in jobs:
        if job.get("conclusion") != "success":
            continue
        if job.get("name") == "Full regression gate and verified simulator app":
            return True
        if job.get("name") == "Native build (once)" and any(
            step.get("name") == "Run required affected native regression" and step.get("conclusion") == "success"
            for step in job.get("steps", [])
        ):
            return True
    return False

def baseline():
    repo = os.environ["GITHUB_REPOSITORY"]
    branch = os.environ["GITHUB_REF_NAME"]
    current = int(os.environ["GITHUB_RUN_ID"])
    query = urllib.parse.urlencode({"branch":branch,"status":"success","per_page":15})
    runs = api("/repos/"+repo+"/actions/workflows/moments-personal.yml/runs?"+query)["workflow_runs"]
    for run in runs:
        if int(run["id"]) >= current:
            continue
        jobs = api("/repos/"+repo+"/actions/runs/"+str(run["id"])+"/jobs?per_page=100")["jobs"]
        if qualifies(jobs):
            sha = run["head_sha"]
            if not re.fullmatch(r"[0-9a-f]{40}", sha):
                raise ValueError("Invalid baseline SHA")
            say("Proven native baseline: run "+str(run["id"])+" / "+sha)
            return sha
    return None

def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, timeout=20)

def resolve_extra(requested, inventory):
    names = [n.strip() for n in requested.split(",") if n.strip()]
    if len(set(names)) != len(names):
        raise SystemExit("Duplicate explicit UI targets")
    result = set()
    for name in names:
        match = [x for x in inventory if x == name or x.rsplit("/",1)[-1] == name]
        if len(match) != 1:
            raise SystemExit("Unknown or ambiguous UI target: "+name)
        result.add(match[0])
    if len(result) != len(names):
        raise SystemExit("Duplicate resolved UI target")
    return result

def main():
    self_check()
    if len(sys.argv) == 2 and sys.argv[1] == "--self-check":
        assert not qualifies([{"name":"Native build (once)","conclusion":"success","steps":[{"name":"Run diagnostic selected UI regression","conclusion":"success"}]}])
        affected = {"name":"Native build (once)","conclusion":"success","steps":[{"name":"Run required affected native regression","conclusion":"success"}]}
        assert not qualifies([affected])
        assert qualifies([affected, {"name":"Device SDK build (unsigned arm64)","conclusion":"success"}])
        assert not qualifies([{"name":"Native build (once)","conclusion":"failure","steps":[{"name":"Run required affected native regression","conclusion":"success"}]}])
        say("Baseline evidence: 4 additional checks passed.")
        return
    output = Path(sys.argv[1])
    inventory = shards.discover(ROOT/P/"UITests",shards.UI_TARGET)
    extra = resolve_extra(sys.argv[2], inventory)
    try:
        base = baseline()
        if not base:
            say("No proven native baseline: complete regression required.")
            print("full")
            return
        try:
            git("cat-file","-e",base+"^{commit}")
        except subprocess.CalledProcessError:
            git("fetch","--no-tags","--depth=1","origin",base)
        changed = set(git("diff","--no-renames","--name-only","-z",base,"HEAD","--",P,".github/workflows/moments-personal.yml","AGENTS.md").decode().split("\0"))-{""}
    except Exception as error:
        say("Baseline/diff unavailable ("+type(error).__name__+"); complete regression required.")
        print("full")
        return
    mode, names = classify(changed)
    say("Native changed paths from proven baseline: "+str(len(changed)))
    if mode == "full":
        say("Shared/unknown source or CI/test contract changed; complete regression required.")
        print("full")
        return
    selected = resolve_extra(",".join(sorted(names)), inventory) | extra
    unit = shards.discover(ROOT/P/"Tests",shards.UNIT_TARGET)
    plan, _ = shards.partition(sorted(selected), min(shards.SHARDS,len(selected)))
    (output/"ui-shards.json").write_text(json.dumps(plan,indent=2)+"\n")
    (output/"unit-tests.json").write_text(json.dumps(unit,indent=2)+"\n")
    say("Required native scope: "+str(len(unit))+" unit / "+str(len(selected))+" affected UI tests.")
    for test in sorted(selected):
        say("- "+test)
    print("affected")

if __name__ == "__main__":
    main()
