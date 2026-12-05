# Tasks — implementation checkpoint
- [x] Separate branch and five design documents.
- [x] Shared page identity and storage source changes; daily date index retained, new pages persist under typed UUID keys.
- [x] Shared editor, capture target and object transfer source integration; export title routing.
- [x] Journal home banners and stickers-only navigation.
- [x] Book browser source (horizontal pager, 1–4 density, page jump, create, rename, duplicate, reorder, copy/move, recoverable delete).
- [x] Backup reference coverage via shared page dictionaries, custom ownership validation and source regression cases.
- [x] Visible thumbnail focal-point selection for pinch density; device scroll restoration still needs validation.
- [x] Adapted known obsolete Timeline / Library-Journals UI routes and added custom book UI regression.
- [x] Executed exact Git blobs for NotebookIdentity.swift (025eea234cbf683976342c581ba1f6d9cb2b0b1b) and NotebookDensity.swift (f0d7891038e79ebf24f36c936d421a41161e00fb) in isolated Swift harness: 3,839 assertions passed for ID parsing/roundtrip, encoding, density bounds and focus selection. Uses lightweight PersonalDay/PaperFinish dependencies; not a full app test.
- [ ] Full iOS build, native XCTest, runtime visual/gesture and performance acceptance; no claims of native acceptance.
- [ ] Review merge with upstream Editor V3; preserve newer fixes.
- [ ] Long-press and two-finger target interactions, scroll position, copy/move and restore UX need device validation.

## Integration checkpoint
Merged upstream `8389966` via `bcf51fe` (two parents). Preserved all 8 changed upstream files; 79 non-overlapping change runs across shared root/store/tests, reconstructed upstream patches exactly before applying. Follow-up: custom book Done returns to selected cover, search returns to its original root, library-origin custom pages keep collection return context, page removal/move selects nearest surviving page, banner prioritizes later custom pages, bulk page jump labels computed once, and empty diary visits do not write a last-page anchor. New regression cases committed; native acceptance remains open.

## Native CI checkpoint
Workflow now includes feat/notebooks-architecture (source/CI head 42c0dabc23cdbadb08b95b7a0da02d8c78bcccd8). First run [47464541382](https://github.com/EvieHe/moments/actions/runs/47464541382) reported failure, no steps, log retrieval returned BlobNotFound, no artifacts; precise root cause unavailable. Retry was accepted; observed status completed, conclusion failure. No native build or test pass claimed. Local environment is Linux, not Xcode. Do not mark N01–N10 accepted before native evidence.

## Continuous cross-book placement
Source now supports one-finger dwell on a collapsed notebook to expand it, then dwell on a page; same held overlay, no reset. Target list auto-scrolls vertically at its edges, clips hit testing to viewport, suppresses dwell while scrolling and checks live page ownership before opening. Added controller regression tests (not executed natively). Native CI retry still failed without retrievable logs or artifacts.

Edge-limit follow-up: first/last target rows remain selectable when scrolling cannot continue; target hit testing and scroll motion share the same boundary-aware velocity. Global search retains ISO date lookup, calculates page names once per book, and preserves independent numbering for all notebooks. Added regression cases. Run 47466844080 also failed without steps/logs; native validation still unavailable.

Executed Linux Swift 6.2.1 harness against exact NotebookTargetGeometry.swift blob aac0ac4b29cfdf91a363bd2ee6c0a7ca923f4366: 15,032 assertions passed across 30 viewport dimensions, 101 relative positions, directional limits, invalid coordinates and edge/center conditions. This verifies the isolated velocity calculation only. Run 47466972795 reports failure; no full iOS acceptance claimed.

Browser polish source: bounded live pinch preview around gesture anchor, single committed density at release, explicit stable-ID scroll restoration, stale ScrollView writes ignored, focal hit prefers actual visible page bounds, grid full-page fit and pixel-based thumbnail tier using existing cache, page names computed once. Existing single-cover renderer and editor remain unchanged. Native validation pending.

Executed exact NotebookDensity.swift blob a1d54c463ddf59db1db5a85129d56958dd80501d with Swift 6.2.1 on Linux: 20,683 assertions passed (bounded pinch feedback, density transitions, focal hit tests on four screen widths, preview pixel tiers). Reproducible harness and isolated macOS native validation script committed. Native CI run 47467384493 failed; no native pass claimed. See DEVICE-CHECK.md for focused device checks and log collection.

## Local Xcode compilation checkpoint
User ran focused native validation at b5e64a3 with Xcode 26.3 and iOS Simulator 26.2 SDK. Project generation and simulator startup succeeded. App compilation failed at JournalPaperPreview.swift:146, `.opacity(min(1, max(0, (1-progress)*4)))`: ambiguous Double/CGFloat multiplication. No XCTest execution. Same log warns that JournalCoverFlight's Animatable conformance crosses actor isolation. Explicit CGFloat radius and Double opacity remove numeric ambiguity; nonisolated value-semantic animation scalar/accessor avoid crossing into main-actor view state. Isolated equivalent scalar code and protocol mock compiled with Swift 6.2.1 in Swift 5 and 6 language modes, warnings as errors, 4,203 assertions passed in each. This is not a SwiftUI or native build pass. Re-run focused macOS script before accepting any native gate.

## CI recovery checkpoint
GitHub-hosted macOS execution restored. Run 47469467803 attempt 2 at 4859df7 completed runner setup, checkout, project generation and entered native compilation. Logs and result artifacts uploaded successfully. Compilation blocked by MomentsPersonalApp.swift:121, unresolved contextual type for `.white` in PersonalCutout.tint. Applied the exact upstream 6bf1ffa explicit-return fix; no style or data change. Prior cover-flight diagnostic was not reported in this run. Full native build/test remains open. No unrelated Editor V3.1 merge in this repair.

## Native CI performance and regression repair
Serial run 47472621247 at 398c327 compiled successfully, passed 96/96 unit tests, executed 31 UI cases (8 failed, 12 assertion failures), UI runtime 800.896s, total 22m34s. Imported upstream CI-only build-once, unit + three weighted UI shards, exact test coverage proof, verified artifact gate, latest-commit cancellation; original branch untouched. Ported targeted upstream regressions for empty overlay hit testing, dedicated notebook creation presentation, visible target row, calendar drag threshold, noninteractive toast, secondary text input ownership, sticker pager viewport-fixed gesture, rename header and collection menu ID. Retain existing assertions; update selectors to actual controls and scroll into view. Pending full native validation on this branch.

## Parallel CI follow-up
Run 47481082737 at 57f468b: build-for-testing succeeded, 96 exact unit tests passed, UI-0 and UI-1 passed 19/21 cases. UI-0 exact field value was initially partial (A quiet afte), while Done and all three reopened routes had the complete text; wait for exact input delivery before saving without removing any persistence assertions. UI-1 notebook-create footer never fully visible in six scroll attempts. Preserve the specified footer action, add a compact header shortcut, anchor the sheet to a real mounted button in an eager section, and add bottom spacing. Port upstream inspector identifier scoping and sticker dismissal hit-testing fixes as preventive hardening. UI-2 still running at time of this edit; no full pass claimed.

## Fast iteration gate
Full run 47482813611 still compiles and passes all 96 units, but multiple UI cases fail after the changed notebook section layout; logs show taps on Diary followed by absent covers, plus the jump test matched the underlying grid instead of the sheet row. Restore lazy list layout, ensure test scrolls the actual Diary row above navigation, give jump rows exact identifiers. This is a hypothesis, not a verified fix. Add explicit `[ci-focus]` opt-in on notebooks branch for selected regression cases only, same-runner compile+test (no artifact fan-out), exact coverage verification of selected tests, no release artifact. Normal push and manual dispatch still run full parallel suite; must pass at final HEAD. Focus selection tracked in scripts/ci-focus-tests.txt. Current selection targets custom book creation/jump, diary navigation, paper choice and text persistence. No tests removed; other branch unchanged.
