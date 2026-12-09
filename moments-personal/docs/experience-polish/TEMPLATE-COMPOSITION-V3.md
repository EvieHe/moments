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
