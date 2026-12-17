#!/usr/bin/env python3
"""Fast incremental feedback, deliberately not native iOS certification."""
import os
import re
import subprocess
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
P = "moments-personal/"
WORKFLOW = ".github/workflows/moments-personal.yml"
SUITES = {
    "art-stroke-bounds": ("verify-art-stroke-bounds.sh", {
        "App/StickerArtStrokeBounds.swift", "App/StickerArtRenderer.swift", "App/StickerArtKernel.swift",
        "App/ArtStudioNative.swift",
        "scripts/art-stroke-bounds-check.swift", "scripts/art-kernel-check.swift", "scripts/verify-art-stroke-bounds.sh",
    }),
    "art-studio-native": ("verify-art-studio-native.sh", {
        "App/ArtStudioNative.swift", "App/StickerArtKernel.swift", "App/StickerArtRenderer.swift",
        "scripts/art-studio-native-check.swift", "scripts/verify-art-studio-native.sh",
    }),
    "vector-kit": ("verify-vector-kit-contract.sh", {
        "App/EditorV3Geometry.swift", "App/VectorKitPlanner.swift", "App/VectorKitBundle.swift",
        "App/TemplateStickerTrim.swift", "App/JournalStickerAlpha.swift",
        "App/VectorKitComponentArt.swift", "App/KitMultiFieldEditor.swift", "App/VectorKitLibrary.swift",
        "App/JournalTemplateComposition.swift", "App/KitPhotoLayoutReview.swift", "App/VectorKitResources/asset-manifest.json",
        "App/VectorKitResources/compression.json", "App/VectorKitResources/objects.json", "App/VectorKitResources/food-notes.json",
        "scripts/vector-kit-contract-check.swift", "scripts/verify-vector-kit-contract.sh",
        "App/SupplementalDecorSearch.swift", "App/VectorKitResources/decoration-supplement.json",
        "scripts/verify-decoration-supplement.py",
    }),
    "editor-geometry": ("verify-editor-v3-geometry.sh", {
        "App/EditorV3Geometry.swift", "App/EditorV3CropArtwork.swift",
        "App/EditorV3Inspector.swift", "App/JournalPhotoMask.swift",
        "App/PaperObjectEditor.swift", "App/PaperBoardGeometry.swift",
        "scripts/editor-v3-geometry-check.swift", "scripts/verify-editor-v3-geometry.sh",
    }),
    "notebook-density": ("verify-notebook-density.sh", {
        "App/NotebookDensity.swift", "App/NotebookBrowserSupport.swift",
        "App/JournalBrowseContent.swift", "App/JournalPaperPreview.swift",
        "scripts/notebook-density-check.swift", "scripts/verify-notebook-density.sh",
    }),
    "capture-geometry": ("verify-fast-gestures.sh", {
        "App/NotebookTargetGeometry.swift", "App/StickerSourceFraming.swift", "App/JournalBatchLayout.swift",
        "App/StickerPreviewDrawer.swift", "App/JournalExport.swift",
        "App/PersonalCapture.swift", "App/Capture/CaptureTouchHost.swift",
        "App/Capture/JournalSubjectLiftService.swift", "App/Capture/JournalPhotoBatchChooser.swift",
        "Tests/StickerSourceFramingTests.swift", "Tests/PersonalCaptureTests.swift",
        "scripts/fast-gesture-check.swift", "scripts/verify-fast-gestures.sh",
    }),
}
SHARED = {"App/PersonalRoot.swift", "App/PersonalStore.swift",
          "App/PersonalArchive.swift", "App/MomentsPersonalApp.swift",
          "App/NotebookIdentity.swift", "project.yml"}

def run(args, timeout=75, **kwargs):
    return subprocess.run(args, cwd=ROOT, check=True, timeout=timeout, **kwargs)

def selection(paths, full=False):
    relative = {x[len(P):] for x in paths if x.startswith(P)}
    control = WORKFLOW in paths or any(x.startswith("scripts/ci-") for x in relative)
    # Common state/routing changes conservatively invalidate all portable contracts.
    if full or control or relative & SHARED:
        return sorted(SUITES)
    selected = {key for key, (_, deps) in SUITES.items() if relative & deps}
    if any(x.startswith("App/MomentsVectorKit.xcassets/moments-decoration-ds2-") for x in relative):
        selected.add("vector-kit")
    # New/unknown app code has no known dependency edges. Exercise all portable
    # contracts, and explicitly report the unclassified native behavior.
    mapped = set().union(*(deps for _, deps in SUITES.values()))
    if any(x.startswith("App/") and x.endswith(".swift") and x not in mapped for x in relative):
        return sorted(SUITES)
    return sorted(selected)

def self_check():
    assert selection({P+"App/NotebookDensity.swift"}) == ["notebook-density"]
    assert selection({P+"App/EditorV3Geometry.swift"}) == ["editor-geometry","vector-kit"]
    assert selection({P+"App/VectorKitPlanner.swift"}) == ["vector-kit"]
    assert selection({P+"App/VectorKitResources/compression.json"}) == ["vector-kit"]
    assert selection({P+"App/StickerSourceFraming.swift"}) == ["capture-geometry"]
    assert selection({P+"App/PersonalRoot.swift"}) == sorted(SUITES)
    assert selection({P+"App/FutureFeature.swift"}) == sorted(SUITES)
    assert selection({P+"docs/example.md"}) == []
    assert selection({P+"UITests/PersonalNavigationTests.swift"}) == []
    assert selection({WORKFLOW}) == sorted(SUITES)
    assert selection(set(), full=True) == sorted(SUITES)
    assert selection({P+"App/StickerArtRenderer.swift"}) == ["art-stroke-bounds","art-studio-native"]
    assert selection({P+"App/ArtStudioNative.swift"}) == ["art-stroke-bounds","art-studio-native"]
    assert selection({P+"scripts/art-studio-native-check.swift"}) == ["art-studio-native"]
    print("Selection policy: 14 contract checks passed.", flush=True)

def all_paths():
    return set(run(["git","ls-files","-z","--",P,WORKFLOW],
                   stdout=subprocess.PIPE).stdout.decode().rstrip("\0").split("\0")) - {""}

def changes():
    base = os.environ.get("MOMENTS_BASE", "")
    if re.fullmatch(r"[0-9a-f]{40}", base) and base != "0"*40:
        exists = subprocess.run(["git","cat-file","-e",base+"^{commit}"], cwd=ROOT,
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if exists.returncode:
            # Multi-commit pushes may exceed the shallow checkout; never silently
            # treat a missing base as an empty delta.
            try:
                run(["git","fetch","--no-tags","--depth=1","origin",base], timeout=15)
            except (subprocess.CalledProcessError, subprocess.TimeoutExpired):
                print("Missing comparison base; checking entire source.", flush=True)
                return all_paths(), True
        run(["git","diff","--check",base,"HEAD","--",P+"App",P+"Tests",P+"UITests",P+"scripts",WORKFLOW])
        names = run(["git","diff","--no-renames","--name-only","-z",base,"HEAD","--",P,WORKFLOW],
                    stdout=subprocess.PIPE).stdout.decode().rstrip("\0").split("\0")
        return set(names)-{""}, False
    return all_paths(), True

def check_file(path):
    file = ROOT / path
    if not file.is_file():
        return
    if file.suffix == ".swift":
        run(["swiftc","-frontend","-parse","-swift-version","5",str(file)], timeout=30)
    elif file.suffix == ".sh" and path.startswith(P+"scripts/"):
        run(["bash","-n",str(file)], timeout=10)
    elif file.suffix == ".py" and path.startswith(P+"scripts/"):
        compile(file.read_text(encoding="utf-8"),str(file),"exec")

def main():
    started = time.monotonic()
    self_check()
    run(["python3", P+"scripts/ci-native-scope.py", "--self-check"])
    run(["python3", P+"scripts/verify-copy.py"])
    run(["python3", P+"scripts/ci-result-report.py", "--self-check"])
    run(["python3", P+"scripts/ci-cache-fingerprint.py", "--self-check"])
    run(["python3", P+"scripts/ci-compile-profile.py", "--self-check"])
    run(["python3", P+"scripts/ci-phase-budget.py", "--self-check"])
    run(["python3", P+"scripts/asc-reuse-upload.py", "--self-check"])
    paths, full = changes()
    selected = selection(paths,full)
    # Checking all sources on control changes catches accidental syntax damage
    # in existing integration paths; normal feature pushes parse the delta only.
    inspect = all_paths() if full or WORKFLOW in paths or P+"scripts/ci-fast.py" in paths else paths
    files = sorted(x for x in inspect if (ROOT/x).is_file() and Path(x).suffix in {".swift",".sh",".py"})
    print("Comparison:", "all tracked files (safe fallback)" if full else "push before..HEAD", flush=True)
    print("Files to check:",len(files), "Portable suites:",selected, flush=True)
    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(check_file,files))
    def suite(name):
        print("Running "+name,flush=True)
        run(["bash",P+"scripts/"+SUITES[name][0]], timeout=90 if name == "art-studio-native" else 55)
    with ThreadPoolExecutor(max_workers=3) as pool:
        list(pool.map(suite,selected))
    # Native discovery is not native execution; verify inventory shape on test or CI edits.
    if full or WORKFLOW in paths or any(x.startswith((P+"Tests/",P+"UITests/",P+"scripts/ci-")) for x in paths):
        import tempfile
        with tempfile.TemporaryDirectory() as tmp:
            run(["python3",P+"scripts/ci-ui-shards.py","plan",P+"UITests",tmp+"/ui.json"])
            run(["python3",P+"scripts/ci-ui-shards.py","plan-unit",P+"Tests",tmp+"/unit.json"])
            planner = P+"scripts/ci-ui-shards.py"
            ui = P+"UITests"
            run(["python3",planner,"plan-checkpoint",ui,tmp+"/iteration.json","iteration",""])
            run(["python3",planner,"plan-checkpoint",ui,tmp+"/checkpoint.json","checkpoint","testCustomNotebookCreatePageBrowseAndReopen"])
            import json
            def ids(name):
                return [t for group in json.loads(Path(tmp+"/"+name+".json").read_text()) for t in group]
            full_ids, iteration_ids, checkpoint_ids = ids("ui"), ids("iteration"), ids("checkpoint")
            # Repair-only must select exactly the failed UI methods, no smoke or unit plan.
            repair_only_names = ["testDailyEmptyCollectionPagingAndEdgeBackDoNotCreateJournal", "testGlobalCapturePickerSelectionUsesExistingTodayJournal"]
            run(["python3",planner,"plan-focus",ui,tmp+"/repair-only.json",",".join(repair_only_names)])
            assert set(ids("repair-only")) == {t for t in full_ids if t.rsplit("/",1)[-1] in repair_only_names}
            assert len(ids("repair-only")) == len(repair_only_names)
            for bad in ("", "not-a-test", repair_only_names[0]+","+repair_only_names[0]):
                rejected = subprocess.run(["python3",planner,"plan-focus",ui,tmp+"/bad-focus.json",bad],cwd=ROOT)
                assert rejected.returncode != 0
            assert len(full_ids) == len(set(full_ids))
            assert len(iteration_ids) == 1 and len(checkpoint_ids) == 2
            assert set(iteration_ids) < set(checkpoint_ids) < set(full_ids)
            for bad in ("", "not-a-test"):
                rejected = subprocess.run(["python3",planner,"plan-checkpoint",ui,tmp+"/bad.json","checkpoint",bad],cwd=ROOT)
                assert rejected.returncode != 0
            names = ["testCalendarMonthAndTabContextSurvivesRepeatedPaperNavigation",
                     "testCollectionSearchRenameAndReuseToday", "testCalendarBannerReturnRestoresBrowsePosition",
                     "testCalendarDateSwipeDoesNotOpenJournalAndTapStillWorks",
                     "testStickerGridCanResizeAndOpenSameSticker", "testStickerModalSwipeFormatsAndOutsideDismissKeepLibraryContext"]
            run(["python3",planner,"plan-checkpoint",ui,tmp+"/parallel.json","checkpoint",",".join(names)])
            groups = json.loads(Path(tmp+"/parallel.json").read_text())
            assert len(groups) == 2 and len(ids("parallel")) == 7
            assert len(set(ids("parallel"))) == 7
            assert set(ids("parallel")) == set(iteration_ids) | {t for t in full_ids if t.rsplit("/",1)[-1] in names}
            assert len(json.loads(Path(tmp+"/iteration.json").read_text())) == 1
            import importlib.util
            spec = importlib.util.spec_from_file_location("ci_shards", ROOT/planner)
            module = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(module)
            # Exercise the same per-index lookup used on the Mac runners,
            # including the last shard. A valid plan must be consumable in full.
            def verify_assignments(name, expected):
                plan = tmp+"/"+name+".json"
                groups = module.read_plan(plan)
                assert len(groups) == module.SHARDS
                assigned = []
                for index, group in enumerate(groups):
                    output = run(["python3",planner,"list",plan,str(index)],stdout=subprocess.PIPE)
                    actual = output.stdout.decode().splitlines()
                    assert actual == group and actual
                    assigned.extend(actual)
                assert sorted(assigned) == sorted(expected)
                assert len(assigned) == len(set(assigned))
            verify_assignments("ui",module.discover(ROOT/ui,module.UI_TARGET))
            tiny = [f"MomentsPersonalUITests/Fake/testTiny{i}" for i in range(module.SHARDS)]
            for i in range(len(tiny)):
                module.WEIGHTS[f"testTiny{i}"] = 1
            for count in range(1,len(tiny)+1):
                for reserve in (0,120,10000):
                    plan, loads = module.partition(tiny,count,unit_reserve=reserve)
                    assert len(plan)==count and all(plan)
                    assert sorted(t for shard in plan for t in shard)==sorted(tiny)
                    assert sum(loads)==len(tiny)+reserve
            unit = "MomentsPersonalTests/Fake/testUnit"
            ui_case = tiny[0]
            log = ("Test Case '-[MomentsPersonalTests.Fake testUnit]' passed (0.1 seconds).\n"
                   "Test Case '-[MomentsPersonalUITests.Fake testTiny0]' passed (0.1 seconds).\n")
            module.verify([unit],log,module.UNIT_TARGET)
            module.verify([ui_case],log,module.UI_TARGET)
            split = log.replace("passed", "p2026-12-08 01:45:08.625007+0000 MomentsPersonal[3626:19080] [Client] XPC connection interrupted\nassed", 1)
            assert module.normalize_interleaved_xctest(split)==log
            module.verify([unit],split,module.UNIT_TARGET)
            for invalid in (log.replace("passed", "failed",1), log+log, log.splitlines()[1],
                            split.replace("assed (0.1 seconds).","",1), split.replace("XPC connection interrupted","other diagnostic",1),
                            log+split, log.replace("passed", "skipped",1)):
                try:
                    module.verify([unit],invalid,module.UNIT_TARGET)
                except SystemExit:
                    pass
                else:
                    raise AssertionError("Missing, failed, skipped, truncated or duplicate unit outcome accepted")
            run(["python3",planner,"plan-repair",ui,tmp+"/repair.json",tmp+"/remaining.json",",".join(names)])
            priority, remaining = ids("repair"), ids("remaining")
            assert set(priority) == set(iteration_ids) | {t for t in full_ids if t.rsplit("/",1)[-1] in names}
            assert not set(priority) & set(remaining)
            assert sorted(priority+remaining) == sorted(full_ids)
            verify_assignments("remaining",set(full_ids)-set(priority))
            for bad in ("","not-a-test",names[0]+","+names[0]):
                rejected = subprocess.run(["python3",planner,"plan-repair",ui,tmp+"/bad1.json",tmp+"/bad2.json",bad],cwd=ROOT)
                assert rejected.returncode != 0
            print("CI iteration/checkpoint/repair exact complement, unit co-location and split-log checks passed.")
    elapsed = time.monotonic()-started
    lines = [
        "### Fast feedback — partial validation only",
        f"- Changed paths: {len(paths)}; files syntax-checked: {len(files)}",
        "- Portable contracts executed: "+(", ".join(selected) if selected else "none affected"),
        f"- Validation elapsed: {elapsed:.1f}s (120s target; excludes runner queue)",
        "- Native SwiftUI/UIKit type checking, app build, XCTest and real-device acceptance NOT covered.",
        "- Native UI/storage failures from prior commits remain open until rerun successfully.",
        "- Ordinary integration pushes are local acceptance only. For native iteration use [ci:build], for targeted checks [ci:focus] with CI-Tests, for full regression [ci:full].",
    ]
    print("\n".join(lines),flush=True)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"],"a",encoding="utf-8") as f:
            f.write("\n".join(lines)+"\n")
    if elapsed > 120:
        print("::warning::Fast validation exceeded 120s; inspect measured stages, do not weaken checks.")

if __name__ == "__main__":
    main()
