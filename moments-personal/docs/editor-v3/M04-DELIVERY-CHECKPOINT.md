# M04 r3 / MF-20261212 cumulative delivery checkpoint

Scope: integration/ios-v1, PR #9; no merge, no external distribution. This is an implementation checkpoint, not acceptance or an installable release. Product authority remains M04.md and r3 supplement 3a4c407; original feedback IDs remain in main:docs/MF-20261212-REPAIR-HANDOFF.md.

## Implementation evidence

- M04-01 / I03–I05: distinct regular import, preset fill and replacement; explicit preset fill uses real vacant slots, ordered selection and an atomic staged write (5af5b9b). Calendar target fill uses actual vacant slots (10eadcb). Ordinary import has no preset capacity constraint.
- M04-02: lamplight grid implementation and concurrent 9ac729d; verify deletion, resize, month changes, reapply, export and legacy single render.
- M04-03: existing shared decoration entry; Decoration Studio new scope is separate.
- M04-04: explicit draft apply/discard, guarded selection/history, camera/gesture isolation; concurrent 7bc8367 / 153ebcb preserve user zoom and decouple inspector height. Need original gesture/undo UI regressions.
- M04-05 / L01–L06 / K01–K03: staged imports from static/Live/library, append in selection order (a709bcb / 0079cf6); calendar plus/long press slot exchange (1b59b2a / c5fce99 / 10eadcb); Cluster explicit draft reorder (22179d4), no automatic slot swap after application. Calendar appearance metadata retained (86b63b5). Actual paper interaction and cancel/apply/undo/redo remain to validate.
- M04-06: small/large template overflow retains private media; imported package preview is zero-write; durable writes roll back and retry with original IDs (c646fc5/e962834). Four-media Cluster/calendar/4→1→4 cold-start and backup regression expanded (86b63b5 / 22179d4). Media fixture is structural, not actual Live decoder performance.
- M04-07: existing property scope and inheritance changes plus calendar appearance preservation; verify old manifests, explicit none/zero, scope, mixed selection and restore defaults.
- I02: partial retry only missing items, frozen target, cancellation, bounds (17fed84); MainActor correction 1d86ee2. Actual iCloud and cancellation behavior pending.
- C01/C02: camera already implements zoom, exposure, proportions, Live and front mirroring; stale capture completion fenced (8f67023). Device-specific orientation, front camera, permissions, audio and zoom/exposure acceptance remains open.
- I06/B03/H01–H06/A03/A04/O06: earlier implementations and parallel commits are not a current verification result. 3f89cb9 improves Live background playback. Read original feedback rows and exact failing test logs. Dynamic performance, physical camera, startup, reader playback and original coordinate undo require actual results.

## CI / delivery

49000243254 (17fed84): Linux passed; native job 150715112321 failed because local Live retry function lacked MainActor; fix 1d86ee2. Later focus runs 49000528528 / 49000752053 were earlier sources; most recent checked 49000752053 Linux success, native running, device queued. This checkpoint's parent 10eadcba4a71d7504a4d36bc6622d48a133ea0bf includes additional camera and capacity fixes not present in that run. Trigger cumulative CI on this checkpoint; do not use earlier fast checks as iOS acceptance.

M04 verified end-to-end on this exact source: 0/7. MF rows closed on this exact source: 0/36. Installable personal TestFlight: 0/1. No reliable total implementation percentage until individual original acceptance contracts are audited; all seven modules have implementation code. No publication until compile, launch and data-safety gates are verified. Record exact source, CI result, build, ASC processing/group/installable evidence, and distinguish device acceptance from simulator.

## Subsequent implementation and validation checkpoint

- 153ebcb: native build 49000752053/job 150716773098 and Linux fast check passed; UI and cold-start work were still running at last check. This is an earlier source, not proof for subsequent changes.
- b5e2bee: atomic paper background / Live import and replacement with corruption rollback; 3f104af: resolution-aware dynamic sticker playback and cancellation. Actual performance, camera and iCloud scenarios remain device checks.
- c5d795c: stale draft re-preview; d9e3532: shorter calendar overflow retained off paper; later parallel implementation includes explicit text Fit.
- 2ce5755: retained media can be dragged from the current page's shelf onto the visible canvas, keeping identity and rejecting stale source. Added undo/stale regression.
- 2af6926: temporary selected-media group transforms after application, without re-packing or changing template, plus staged-only cancellation and single-undo regression.
- d0ed611: both layout panels now use the same group scale as paper handles.
- These are implementation commits, not a claim that all 36 original defects are closed. In particular original UI coordinate undo, re-selection, cancellation, camera and live rendering must still be checked. Latest cumulative source before this checkpoint: d0ed6114c6ffe8f8c8ac0704d5cbcc939d2692d7. Trigger full verification and use raw logs to fix exact source. No release until compile, launch and data-safety gates are verified; personal internal TestFlight only, no merge.

## Cumulative candidate: code consolidation

- f39b36c / acb8a37: independent anchored text Fit, single-media layout entry, explicit multi-selection draft exit and shelf count.
- fe50464: calendar visual slot remapping and explicit overflow IDs retained throughout draft/apply; this candidate restricts automatic assignment to visible paper media. Shelf media remains available by explicit selection. Earlier shorter-month regression was aligned with the r3 requirement to preserve excess media off paper rather than delete or place it implicitly.
- 46eaaa9: legacy no-outline preference is treated as explicit local style, effective mixed comparison is corrected, and group rotation/scale use their actual center and bounded ratio.
- Concurrent review changes through 6d905f47d6f76dccc033d7e651c77e33517b86f0: retained without rewriting their history. Full CI is requested on this cumulative candidate; prior simulator/native results apply only to their own SHA. Arm64 and cold-start/data-safety checks must pass before internal publication. Device camera, iCloud, and multi-Live performance remain physical-device acceptance checks.
