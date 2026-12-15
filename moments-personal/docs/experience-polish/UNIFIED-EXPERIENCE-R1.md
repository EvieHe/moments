# Unified experience r1 — approved 2026-12-15
Base 3faf6746c9612d0a4f857c91fab14c815b8489a9; independent user-requested development branch; no publish/merge until native acceptance. Extends M01–M15, NB01–NB12 and R7; latest user-approved reader semantics supersede historical tap-to-edit on card.
## Goal
A quiet living collection: home → shelf → tactile paper carousel → immersive reader → editor, one coherent space. Real content only; no new controls, instructional copy or confirmation. No schema migration or editor rewrite.
## Requirements and observable acceptance
| ID | Feature and path | Acceptance |
|---|---|---|
| UX01 | Home calendar / daily assets / shelf | Adaptive spacing for 4–6 weeks and 320–430pt; larger central asset, natural shelf glimpse, scroll-linked arrival; preserve date, drop and dock. |
| UX02 | Cover and paper browser | Center legible, shallow 12–22° side perspective, subtle paper edges; preserve full bleed, custom aspect, density, side tap centers. |
| UX03 | Blank creation | Warm fine paper on fresh install; explicit user choice, templates, existing pages and R7 space theme remain independent. No additional step. |
| UX04 | Motion roles | Shared scroll-velocity spring for loose photo, sticker, dynamic media, decoration and text; fixed template structures/background stable. Settle without perpetual bounce; reduce motion respects settings. No data mutation. |
| UX05 | Arrival / playback | Background before assets, default restrained arrival; authored recipe overrides default; shared page epoch across browser/flight/reader; pause/resume without restart or wrong frame. |
| UX06 | Browser hot path | Native scroll; separate frame-only transforms from document preparation; bounded neighboring pages; no per-frame storage/decode; preserve real hit targets. |
| UX07 | Reader | Native/lightweight read-only pagination; adjacent page warm; current and adjacent same geometry/motion; up/blank returns; pinch and original-photo context retained; second tap edit and Done returns reader. |
| UX08 | Route continuity | Immediate cover/reader feedback, source identity and reversible geometry, rapid reversal/cancel, no unnecessary live duplicate rendering. |
| UX09 | Isolation | Stable page/layer/revision identity, clip each page, async result validates request; no cross-page pixels or stale media; preserve shared asset cache. |
| UX10 | Gate | 50 mixed pages, 20 open/close reversals, 20+ layers and mixed dynamics, dense template, 4–6-row month, all themes, zoom/drag/density/accessibility, Reduce Motion. Named device/simulator, p95 response <=100ms, 60Hz/120Hz 16.67/8.33ms budget, hitch ratio target <5ms/s, memory plateau; actual measurements mandatory. |
## Architecture
Reuse PersonalStore, JournalStaticCanvas, paper geometry, thumbnail/ImageIO pipeline, playback epoch. Separate read-only render plan from editor transaction; move high-frequency projection to native scroll and CALayer transforms where verified. Static segments preserve exact interleaved z-order; independent dynamic layers honor masks, filters and opacity. Do not flatten dynamic pages indiscriminately. Cache by asset/revision/resolution and page-specific playback identity. No forced Metal or blanket drawingGroup. First implement bounded, measurable changes; full renderer conversion only with exact visual/gesture parity. HTML demo is not native implementation.
## Three-dimensional review
Function: preserve creation, templates, page ordering, original photo, dynamic media, gestures, export, undo, backup. Path: side tap centers → center tap reads → tap edits → Done reads → up/blank returns to same page; capture flow untouched. Complexity: zero additional clicks/choices; no added copy. Product unity: continuous scenery, shallow perspective, material-specific motion, authored artwork intact. 
## Evidence
Code, executable tests and true native/device visual acceptance are separate. No test deletion, CI bypass, or distribution on isolated branch. Report each requirement independently; do not equate source changes with completed performance.
