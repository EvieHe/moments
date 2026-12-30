# Performance S0/S1 — integrated source baseline (2026-12-16 Beijing time)

## Frozen source and integration

- Product source: integration/ios-v1 `9c79e8a0f1c8748b127c01be7c7ab7a85711c217`.
- Existing P1–P3 source: `802d219df82ffc78711c89b5d977b3418f1ea364`; common ancestor `97beb390cb4bf983cf3581e163afd67e0d4e59e1`.
- Integrated source baseline B0: `11712a98d60767dea24d8bc22860e690193a5c42` (two-parent merge; tree `bb6d9446ff9c3971d7072ccbc01d1bc844cb812a`). Keep B0 immutable for S2+ performance comparisons; this document is not part of the product baseline.
- GitHub compare against the product source: 28 files, ahead 20 / behind 0. Compare against the performance source: 55 files, ahead 7 / behind 0. Both original histories preserved. The 26 non-overlapping performance files were copied by original Git blob ID (including executable script modes). Both overlapping Swift files preserve the exact 3 main-branch hunks each on the P3 version: paired rain crop aspect/geometry/outline and route stacking. No unrelated assets rewritten.
- feat/unified-motion-experience, feat/home-materials-motion, feat/templates-cafe-color-walk, feat/template-calendar-unification, fix/feedback-independent-20261213 and integration/home-spatial-r3-merge are ancestors of the product source. feat/notebook-browse-r4 has only its isolated validation commit outside product source; do not merge validation-only workflow. Old Art Studio/template composition/color branches diverged on Dec 9; do not wholesale merge their stale product behavior.
- **Additional Dec 15 branch** fix/ios-creation-continuity `3cf21867c248d4fcca5d39bdc97d92dc404e65c5` is divergent (4 ahead / 62 behind product). Existing cover frame isolation overlaps P1; its import-to-editor thumbnail handoff/committed preview priming is NOT present as that implementation in B0. Review `840619c5` and `3cf21867` for S2 first-render work (same asset identity, no failed-decode masking, only prime after durable success). It also changes creation UX, cover geometry, dock hysteresis and CI workflow; no blanket merge or silent product behavior/workflow override in S1. First-fill transaction/retry and regression tests need review against current main before adopting. Preserve current approved product paths.
- Current delivery owner remains dot (main:docs/moments-loop-state.json). No changes to main, integration/ios-v1, workflow, release, or delivery ownership. Product integration remains gated by native verification due to P3 storage changes.

## Verification performed on B0

| Check | Result |
|---|---|
| Two-parent Git compare / both histories | PASS, above exact SHAs and file counts |
| Main overlap hunks | PASS, 6 unique old-context matches applied; review of paired geometry, route placement |
| Production journal portable regression | PASS, 6,009 assertions; 2,000 atomic file write/read/replay iterations; actual execution Linux Swift 6.2.1 x86_64 |
| Exact local test inputs | Git hash-object matched production JournalPageEditLog.swift 84885198e6524a421c5534a55223094c1101aa84, performance-page-journal-check.swift c74a880a61f18a4b8783cc0f3beab9caa64bde55 and verify-page-journal-portable.sh 511283c2c0688c98dadd7629c07f56fd33105748 before execution |
| Benchmark fixture, app launch, UI scenario, native runner | Exact blobs match P2 d4b5115f; project.yml automatically includes App/Tests/UITests; source-level review only |
| Native build, XCTest, actual physical device timing and visual parity | NOT RUN: Linux, no Xcode, no device; no new CI or TestFlight run, not passed |

Portable test uses minimal model stubs, not the full PersonalStore, and is not evidence of native correctness or real FPS. No new user path/step/control/copy/effect or intended quality change in the merge; actual native visual and gesture parity not verified. Retain all original gates; no downgrade/reinstall on personal data.

## Reproducible baseline

Run on a Mac with Xcode, xcodegen, signing for physical test device and python3; use an isolated test device or simulator, not a personal journal installation. Debug configuration uses the project's -O setting. Native workload seeds a UUID-scoped store (50 pages × 20 objects, 30 daily records), 16 rail swipes, 49 page turns, 20 reader cycles and five actual object drags. Fixture/test source blobs identical between historical P2 and B0. Do not confuse historical P2-to-B0 comparison with a clean performance-only delta (the Café product changes also differ).

From repository root:
```bash
git worktree add --detach /tmp/moments-perf-b0 11712a98d60767dea24d8bc22860e690193a5c42
bash /tmp/moments-perf-b0/moments-personal/scripts/verify-performance-native.sh \
  "platform=iOS,id=DEVICE_UDID" /absolute/report/b0
# After S2/S3, use same device, OS, refresh rate/power mode, thermal condition, build,
# fixture and action sequence; use a fresh report directory each run.
bash moments-personal/scripts/verify-performance-ab.sh \
  "platform=iOS,id=DEVICE_UDID" /absolute/report/s2-v-b0 HEAD 11712a98d60767dea24d8bc22860e690193a5c42
```

Existing A/B script defaults to historical P2 if base omitted; pass B0 explicitly for all S2+ comparisons. For total P1–P3 ROI a separately instrumented pre-P1 source with identical fixture and comparable product scope is required. Do not fabricate a historical result. XCTest wall-times and CADisplayLink callback statistics are not presented-frame timing; collect Instruments Animation Hitches/Time Profiler/SwiftUI/Core Animation/Allocations on physical device. Repeat runs and report median and p95 as appropriate, cold/warm separately; collect long-session memory/thermal and pixel/gesture correctness. Target P95 first response <=100 ms; hitch ratio <5 ms/s, and no intentional visual, feature, gesture or quality regression. No measured value yet.

S1 source integration and portable check are complete. Native baseline capture and native safety/visual verification are open. Continue S2 independent source work without waiting for CI, but do not promote B0 to the product branch or issue a release until exact native gate and storage/visual evidence are obtained.
