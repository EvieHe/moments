# Editor V3 — acceptance and migration gates
Status: planned. All checks open. See PRODUCT.md for IDs and UI-DETAIL.md for normative proposed design; approval before implementation.
| Gate | Scenario | Expected |
|---|---|---|
| A01 T01,T08 | New short, long, multiline, mixed CJK/emoji text | Auto width grows/shrinks to cap, wraps, height reflows; caret/anchor stable |
| A02 T03,T05,T08 | Font/size/bold/spacing/align; manual side resize; Fit text | Correct metrics and wrap, manual width remains, Fit restores auto, no lost characters |
| A03 T02–T07 | Font/ink/style/layout choices | Real font samples, contrast, legal fonts/fallback, actual paper updates, undo each command |
| A04 S01–S04 | Edge, color/width, shadow, opacity, backing, flip | Render matches selected instance, no media mutation or library-wide side effects |
| A05 P01–P04 | Original/square/circle/star/stamp, vary corners and frame | No holes; exact masks, clean perforation, corner range and compatible shape behavior; source unchanged |
| A06 P01,P07,P08 | Crop pan/pinch/resize then cancel/confirm; replace/open original | Correct mask, no normal transform while cropping, one undo, preserve old placement and source path |
| A07 P05,P06 | Photo adjustments/effect | Chosen appearance consistent in editor/read/export, original intact |
| A08 C01–C03 | Select tiny/overlapping/locked/rotated objects; drag/scale/rotate/width | Stable hit priority, direct gestures, no lost existing precision access, no controls in export |
| A09 C04 | Undo/redo, save failure, restart, backup/restore, older archives | Atomic persisted commands, retry retains proposal, backward decode retains authored geometry |
| A10 C05 | Global +, camera/import, continuous lift, source return, cross-date, tray drag | Existing end-to-end flow and animation preserved; no changed landing region or source identity |
| A11 UI | 320/375/390/430pt, themes/finishes, keyboard, Dynamic Type | No white rail, readable adaptive controls, >=44pt touch targets, no inaccessible main action, inspector not blocking selection |
| A12 Viewport | Select bottom/rotated/tall object, open/switch/close panel, type, pan | Minimal scroll reveal, no zoom reset or position mutation, no competing gestures |
| A13 Routes | Open same date from calendar/timeline/cover/search/+ | Same editor, original return behavior; read/export same composition no handles |
| A14 Rendering | Compare native screen/read/cover/export PNG/PDF and design demo | Mask/text/frame parity, visual proportions and color consistent; no fake production data |
| A15 Regressions | Sticker share modal swipe, original framing, browse calendar swipe, archive recovery | No collateral behavior changes; earlier tracker remains active |

## Implementation order (proposal)
1. Freeze fixtures/old layout, isolate editor appearance and tool state without behavior changes.
2. Shared layout metrics, legacy-width migration, selection chrome and viewport coordination.
3. Compact dock and basic text/sticker/photo inspector; preserve old precision/crop fallback until equivalent.
4. Photo masks/corners and remaining new style attributes, shared renderer for export/read/cover.
5. Expand curated fonts and effects after verification, not all candidates mandatory in first release.
6. Execute regression and native visual acceptance. No deleting old path before equivalent behavior is proven.


## Implementation checkpoint — 2026-12-05
Source slices c58d8b8, ac85d33, 8b8e000 and 6e4302e integrate compatible auto-width text, shared selection and input appearance, photo shape/corners, adaptive dock, compact inspectors, direct paper crop, presets, recent colors, quick filters and instance style copy. Existing advanced styles are retained as a fallback in More. No native visual PASS is asserted.

| Evidence | Actual status |
|---|---|
| Portable Swift geometry | PASS: 3,289 assertions, exact source blob 5596d071d9c1f58df5f190d2b22ac2ee6d881359; crop containment and ratio, pan/zoom bounds, rotated text anchor, radius, color validity and enum round trip. Reproduce using `bash scripts/verify-editor-v3-geometry.sh`. |
| XCTest additions | Added native text measurement, old fixed width/new auto width, saved first-note style, sticker appearance identity, shape/adjustment persistence/undo/backup, and UI shape/crop navigation cases. Not executed here. |
| iOS workflow | Run 47458586555 and prior V3 runs failed before runner assignment (empty job steps); no simulator compile/test evidence. |
| Native UI and visual regression | OPEN: A01–A15 not signed off; compare actual screenshots to accepted prototype, check keyboard and touch geometry on small screens, capture path, export mask parity and share modal. |

Known follow-ups: dedicated editor session extraction is incremental; primary and independent note storage paths remain separate by design. Underline is rendered in committed text, native input underline/caret parity still requires verification. The crop surface shows mask and handles, not a complete dimmed outside-mask preview. Fine-grained photo border width/color, explicit visual layer-list variant, full custom-color gesture coalescing and extreme-aspect preset availability remain open. Existing advanced editor remains accessible until replacement proves equivalent. Do not label this checkpoint fully accepted or ready for distribution until native gates pass.


### Follow-up implementation — border, crop context and compact layout
Photo border width/color optional attributes, shared shape-clipped stroke and existing shape persistence regression extended. Crop displays a bounded dimmed extension of the actual original pixels outside the mask, excludes decorative frame padding from pan/handle calculations. Custom color selection stages locally and applies once (Cancel produces no style write); system custom picker is deliberately a separate compact explicit panel, not ordinary style navigation. Narrow dock capacity groups low-frequency operations into More while retaining the source-thumbnail target. Native input underline/caret parity and device visual/gesture acceptance remain open.


### Follow-up implementation — layer strip and edit continuity
Compact Layers panel shows actual text/sticker/photo objects in front-to-back order; choose another layer without leaving panel, move front/forward/backward/back through existing atomic history. Provisional first-note identity is stable, typing commits a pending style before modifying text, source reopening respects proposal/crop state. Photo adjustment applies to pixels instead of border; advanced ink selection clears custom ink; advanced frame picker excludes incompatible Polaroid. Slider accessibility changes commit even without a touch-tracking event. Added dock capacity regression. Visual layer drag ordering remains a candidate, not implemented. Native text underline/caret and full device regression remain open.


### Verification checkpoint — 3824fee / badee580 / final refinement
Executed 3,313 portable Swift assertions using the exact repository geometry blob `3b5824861e0fbc4adb04692cc1ac658476083089`; the original 3,289 geometry cases plus 24 dock-slot assertions for 320/375/390/430pt, with and without source thumbnail, all passed. Reproducible script updated. Source changes are not native UI evidence. Remaining: native text underline/caret parity (kept the existing SwiftUI focused input to avoid unverified keyboard regression), source/panel/small-screen real-device validation, extreme-aspect crop presets below current minimum crop size, full editor session extraction and native save/undo/export/regression gates. Layers panel supports actual thumbnail selection and explicit reorder buttons; drag reordering is not claimed. No unrelated changes to capture or storage schema beyond optional photo border fields.


### Editor V3 follow-up — current source checkpoint
Commits 918e852, 875afa3 and 1408e0d resolve the narrow aspect crop storage floor, crop pan/zoom, replacement focal point and shape preservation, stable inline note baseline and isolated transient editor session. The shared text field modifier now uses the public SwiftUI underline View modifier, retaining the existing native focus and direct tap path; inactive primary text uses the same artwork as export without hiding the accessible field. Selection and accessibility actions commit pending style or retain the proposal on failure. No replacement of the capture/gesture state machine.

**Actual executable verification:** PASS 8,205 assertions, using the exact repository blobs for geometry `d2e6aebca5821c12aea9bab35761e76810d12dc4` and test `e9cb3175dc1f0a0cbc57a7db2011666adb1e9797`, compiled and run via Swift CLI. Includes 100:1/1:100 ratio crops, serialization, pan/pinch, old corner minimum, preset fallback and replacement aspect. XCTest cases for photo replacement/undo and narrow crop persistence are added but not executed here. The geometry checks are not native UI verification. Native keyboard underline behavior, small-screen layout, visual parity, capture/undo/export path remain acceptance gates; no all-pass assertion. Editor session extraction intentionally keeps primary/secondary focus and existing capture ownership separate.


## V3.1 用户真机反馈（2026-12-05）
新增 [V31-01–08 设计和验收门槛](EXPERIENCE-V31.md)，全部 N；原 A01–A15 继续开放，不因旧几何测试通过而关闭。新版横滑工具栏和文字虚线框取代冲突的旧设计约定。尚未修改业务代码。

### V3.1 设计确认
2026-12-05 用户确认 V31-01–08 作为正式开发基线。需逐项验证，不删减现有 A01–A15；尚无新增软件通过证据。CI 环境阻塞见 [CI-RECOVERY.md](CI-RECOVERY.md)。


### Implementation slice 1 — V31-03/04/06/08
F04/F09/C09/C12/V03: persisted primary text uses shared paper-object interaction when not typing; dashed text selection and input border; stable tap selection. Horizontal dock uses fixed-width tools, fixed Done/source, direct low-frequency actions replacing More in V3 dock; existing precision path preserved; UI test routes adapted. Optional device PostScript font field, common resolver and metrics, searchable device list with Chinese glyph check/recent; old fonts and archives preserved. Color picker still existing, decoration not yet added. Native tests and visual checks NOT executed; first-note typing/gesture, accessibility/keyboard, old UI tests, font fallback, scrolling behavior remain open. V31-01/02/05/07 not implemented in this slice. V31-08 partial selection change only.


### Implementation slice 2 — V31-01/02 (F08/A05/A06/A14)
Separate transient screen crop window and normalized source crop; eight handles (side handles suppressed when too small), fixed source surface, pan/pinch changes source not frame, grid during active crop, source-safe clamping; cancel/apply retain existing transaction. Added Vintage/Film/Tape styles with shared renderer and legacy frame values. Film/Polaroid rectangular compatibility, six main choices. Actual native visuals, small/extreme crop handle hit targets, pinch centroid, original source digest, export, old archive regression remain open. No native test execution in this slice.


### Implementation slice 3 — V31-05/07/08 (F04/F05/F18/A04/A09/A14)
Instance outline pattern/gap/color/width fields, Vision contour extraction from padded alpha dilation (no rectangle fallback), shared renderer and cache. Vector decoration type with five presets, independent width/height/stroke/pattern/color, corner/bend/stamp/fill/opacity controls, direct corner resizing, shared render/read/cover/export and no media references; calendar/timeline excludes decoration. Backups v3 accepted by new reader, old v1/v2 still read; old clients cannot read new object/frame enums and must not overwrite their unreadable manifest. Text transform preserves explicit moved coordinates. Added native storage/roundtrip and portable geometry assertions; not executed in this slice. Remaining: native compile, full UI/gesture/visual regression, actual contour quality/performance/hole tests, curve endpoint manipulation and small-handle ergonomics, true device color live preview, full viewport and existing-path parity. All rows P, not PASS.


### Implementation refinement and measured geometry evidence — V31-01–08
Text input draws dashed boundary at final shared logical frame and includes edge-only drag that commits current text before moving. Corner/width/crop gestures own scroll and have interruption cleanup. Custom color stages one proposal, native picker and exact HEX, Apply once/Cancel discards, shared recent palette. Curated device-confirmed Chinese font tiles plus complete searchable list. Old-style backups keep v2/MOMENTS3 if no V31-specific fields; new data uses v3/MOMENTS4 to reject unsupported import in older clients. Contour cache bounded. **Actual executed geometry test:** 9,117 assertions PASS, exact geometry blob 38bc23424ca4c02b4b35b538a24517611eabff50 and check script d18d9bc954fd9adf75dcb410557969c76dcb6c12 copied and Git hash verified, compiled via Swift CLI Linux. Source CI run 47468795171 failed before steps (job 145512055715 steps null); no native compilation or UI visual acceptance. All rows remain P. Remaining: native run and visual/device gates, crop tiny/extreme ergonomics, contour gap/hole/performance, full viewport and curve endpoint handling.
