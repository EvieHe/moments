# Composition V3 — approved demo contract (2026-12-09)

Base ecae63ce8677b419c7fb68e7ef9c7fc3145d8df9. Isolated branch feat/template-composition-v3. User accepted the V3 program-rendered review. Related F02/F04/F05/F09/F10/F13/F18/C13/Q06/V31-04/06/07/08, VK04–08. No change to capture, gestures, notebook, collection or release workflows.

## Frozen visual specification
| preset | capacity | appearance and editable decorations |
|---|---:|---|
| Little Things | 12 | Ivory #F7F3E8 fine grain, irregular dashed border, asymmetric bow and hearts, lively hand-lettered title; no invented labels |
| Food Diary | 6 | Cream #F1E8D8, asymmetrical food, light handwritten title, white/gold/dashed silhouette outlines; original art by default |
| Slow Days | 3 | #FDFCF9, sparse, two upper curved text lines, one lower line, no heavy decoration |
| Object Story | 14 | White, my daily life., tight silhouette-aware flow; at most 12% cumulative obscured alpha |
| Moodboard | 6 | #49372F, tightly grouped photos, central photo enlarged, serif italic subtitle; at most 14% cumulative obscured alpha |
| Day by Day | 5 | #FCFAF3, broad smooth serpentine, time + dot above, real location/note below, pastel nodes |
| Paper Journey | 5 | Ocean and Forest fixed photo-style paper backgrounds, real timestamps, central path reserved |

Standard-count anchor geometry from reviewed V3 presets.json; 3:4 at 340pt basis. Balanced sections, no hard selection limit except storage and geometry limits, no missing or duplicated content. Reference-cropped demo sticker images must not ship. Generated backgrounds are separate assets, not flattened journal pages. No unlicensed font files. Purisa was preview-only; native font candidate must be visually reviewed.

Six undecorated layouts: Collection, Editorial, Scatter, Collage, Flow, Focus. Preserve existing legacy layout options and import placement behavior. Layout changes only position/scale, never alter original media, art recipe, locked objects, identifiers, order or manually created decorations. Template adds page appearance and editable generated elements; background and frame remain page properties. Existing source snapshot is immutable until Apply; stale state fails, Cancel zero write, Undo atomic. A provenance marker must distinguish generated versus manual layers including edited generated elements. Timestamp adapter consumes experience-refactor object properties, no inferred or fabricated data. Both editor and read/export/cover must share the renderer. Old archive/nearby exchange must reject unsupported new schemas instead of silently losing fields.

## Implementation/acceptance ledger
| ID | Requirement | State |
|---|---|---|
| TV301 | Portable geometry, balanced sections, valid input, deterministic, fixed-object avoidance | I — new sampled-alpha packing, approved-count anchors, balanced sections and avoidance; 91/91 portable cases pass |
| TV302 | Six pure layouts, actual source thumbnails in existing review, current media IDs, strict legacy transaction | I — six pure layouts, live source previews, transaction; native/visual pending |
| TV303 | Seven decorated presets and eight variants, full V3 visual fidelity, dynamic real alpha strokes, original assets, curved editable text | P — seven presets and eight variants implemented; native rendering and comparison pending |
| TV304 | Page background/frame/ratio persistence, both fixed Paper Journey images, consistent read/edit/export | I — paper persistence, ocean/forest assets, shared surface; native round-trip pending |
| TV305 | Generated decoration provenance, atomic whole-page replace, cancel/stale/undo/restart/archive/exchange | I — provenance, atomic apply, versioned archive/exchange; native regression pending |
| TV306 | Time metadata adapter and rounded curve, real location/no fabricated values | P — EXIF/collection timestamps and explicit instance-event adapter; integration with experience-refactor location/time fields pending |
| TV307 | native simulator+device compile, all units, relevant UI, full CI, true visual comparison and real device | N |

The initial planner deliberately uses conservative rectangular bounds, preserves existing angles and skips obstacles rather than implementing approved partial alpha overlap prematurely. It is not the approved decorated-template renderer. UI pure layout thumbnail changes are isolated in JournalAutoLayout; no new storage schema or new decorated templates are exposed. The old collection template insertion path is unchanged until its replacement transaction is validated. Native checks and integrated behavior are not verified by portable geometry. No release or merge from this checkpoint.

## Combined implementation checkpoint
New source: CompositionV3Packing, JournalCompositionAppearance, JournalCompositionV3, JournalCompositionReview. The sampled alpha budget checks cumulative covered cells, not full-resolution pixel overlap. Two background images are original approved demo assets (JPEG conversion); no reference-cutout images or font files are bundled. Native font substitutions must be compared with V3. Existing collection insertion remains available separately. Geometry harness: 91/91 (49 preset, 42 pure layout); 96 overlapping bounding-box pairs. Native SDK build, visual comparison, UI and persistence regression, exact multi-section export and experience-refactor metadata integration remain unverified. No release/merge before acceptance.

First combined CI run 48226388233: native build and Linux diff check failed (complex anchor expression, invalid frame overload, private media URL accessor, blank EOF). Repair all four together; added native store transaction and current-page UI cancel/apply/undo regression. Await new run; not yet accepted.

## Product-quality checkpoint — 2026-12-09 (TV301–07 / F07/F13/F15/F18 / M01/M05/M06)

Previous combined run [48226902677](https://github.com/EvieHe/moments/actions/runs/48226902677), exact SHA e6fe87b47a527293d153eb1bf5709edbc02e9004: Linux and both iOS SDK builds passed; 180/180 native units; 65/66 UI. Composition preview/cancel/apply/undo and atomic store/stale/undo/redo/restart/manual-edit preservation passed. The only failed UI was `testGlobalCapturePickerSelectionUsesExistingTodayJournal`: system picker Add was tapped but source preview did not appear. AX remote-window error was also observed; cause not conclusively established. Keep failure open. The new branch-side fix serializes selection consumption after picker dismissal, handles both binding callback orders, preserves replacement and original multi-photo flows, adds failure diagnostics, and retains the exact existing route/content/restart assertions. Must verify on same-SHA native CI. Capture-first integration branch independently reworks the global route; do not overwrite it during merge.

| Product check | Implemented behavior / acceptance evidence |
|---|---|
| TV301 | New generation is cancellable between packing attempts/sections; actual updated Linux Swift packing 91/91 passed (96 overlapping bounding boxes). |
| TV302/M01 | Old Everyday/Photo story/Free collage and legacy collection template entry retained. Full-size preview keeps last successful artwork while new generation computes; only newest revision may enable Apply; background packing, coalesced 75ms updates, local motion token with Reduce Motion, retry; rapid template switch assertions added. Native motion timing and visual comparison pending. |
| TV303 | Seven presets/eight variants remain editable; real asset identity, manual and locked layers protected. UI preview renders real source; font substitutions/required heading placement under extreme crowding require visual evidence. |
| TV304 | Paper surface only, neutral editor chrome for dark themes; art preview uses full composition extent. Section-aware Image/PDF export uses same frozen preview pixels, no arbitrary template cropping: if any protected content extends outside sections, retain full-page legacy export rather than omit it. Max 100 exact image sections, larger/free-form pages retain existing long-image route. 11/11 portable boundary/containment/fallback cases passed. Native export visual and PDF evidence pending. |
| TV305/F18 | Reserve composition backup JSON v5 / MOMENTS6 (capture-first integration uses v4 / MOMENTS5); isolated draft reader rejects v4 and does not decode/discard unknown daily records; old v1–v3 unchanged. Unreleased composition draft v4 is intentionally not supported because it collides with capture-first. Work v2 for composition pages; existing v1 unchanged. Added async-vs-sync equality, round-trip, version rejection and exchange tests. |
| TV306 | Adapter already reads EXIF/actual collection time; `withEvents` consumes explicit per-instance event map. Integration/ios-v1 now has DailyStickerRecord metadata.place and capturedAt plus collectionStickerID; it is not present on this isolated branch. Final integration must match each new journal instance to its originating daily record when created, prefer explicit metadata over EXIF, respect removed place and avoid matching by asset alone where multiple day/source records exist. Capture and composition schema versions must be merged explicitly, not by picking one side. No invented location and no duplicate property editor. This item remains open. |
| TV307 | Exact source self-check: packing blob 6aae90606bf9e214d8e47a2876be564ec293ff9a; planner cdea936db4d98ba09313c4fcc019ce7cf476065b; section export 5bde621d0de84b64030fca362401685c3c251cb8. 102/102 portable cases. Previous native results do not certify changed code. New unit/UI plus full complement required. Real-device visual smoothness, actual V3 screenshot parity and final merge remain open. |

Product ergonomics: Templates > Compose current page > select a preset; Auto layout opens the same review directly. Art and Paper remain accessible before committing. Preview never mutates source, latest revision only, cancellation leaves the existing page untouched. Existing collection-import template workflow intentionally remains separate for a blank page or selecting new material. New Chinese UI copy is candidate localization, not a change to persisted template IDs or English paper headings. No marketing claim of full acceptance until native and visual gates are complete.

## Integration preflight repair
Run 48232097984 on c7a7ed1 failed both SDK builds at JournalCompositionReview background ShapeStyle overload and Linux copy validation at a comment. Use the ViewBuilder background overload; add all 30 V3 candidate keys to the canonical Chinese catalog and English table, preserving the exact template texts. Connector-side parser verified 566 unique synchronized keys and placeholders for additions; native compiler and repository verify-copy still need CI. This isolated branch is not merged and does not independently resolve MOMENTS5 or Capture First semantics. No formal release.
