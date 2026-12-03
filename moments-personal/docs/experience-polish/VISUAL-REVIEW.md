# Visual review — cover and reader design comparison (V01/V06/M05)

2026-12-03. This is a **design-only comparison**, not a screenshot or proof of native implementation. The [interactive HTML](visual-review/cover-comparison.html) models the existing source-code layout A and candidate B using identical fictional sample contents. Open locally in a browser, select Coffee/Moss/Rose, tap each cover, back, and drag the candidate left edge to cancel/complete. No new app route or data writes. No actual simulator images were inspected in this turn; the A mock is based on the current source (267×358 card, date, pageTitle, representative art, chevron), not a pixel-identical reproduction.

## Design rationale and scope
A preserves current one-glance date/title/representative content. B makes the cover a real preview of the user's journal rather than a separate decorative card; quiet paper edge, consistent text/photos/stickers, no chevron required. Stronger continuity and actual personal content; tradeoff: tiny text and expensive long-page previews. Crop to the first visible portion, retain native accessibility date/content label, avoid shrinking an entire long journal into unreadability. Keep horizontal cover sizing and scroll snap. No new tabs or content. B is a candidate; do not replace the accepted baseline until native comparison and visual review.

Visual tokens for comparison: 4/8/12/16/24 spacing; near-white #FCFAF6 paper, #282522 primary, #6D6862 secondary, low-saturation Coffee/Moss/Rose accent (#856B57/#78866D/#B58389); subtle paper edge and shadow; no themed recoloring of real photos. Existing theme remains baseline. Typography: current serif/InkTitle for large date title, system sans Chinese content; do not introduce font dependency. Test contrast for functional controls separately from decorative tint. 44pt minimum ordinary targets, no button scale reducing hit areas. Preserve natural spacing of user content.

## Page-by-page review checklist (source-level, visual evidence pending)
| ID | State | Current source-level observation | Candidate / acceptance evidence |
|---|---|---|---|
| V02 | Empty/editor/reader | InkTitle/primary field and existing layered canvas | user content dominant, same header geometry, compare blank/typed/selected/keyboard/long page, no mandatory template |
| V03 | Idle/selected toolbar | context-dependent tools, extra source thumbnail | keep tool footprint; verify narrow width horizontal overflow and stable source position; every F action accessible |
| V04 | Photo / held / date / paper / pending | shared held overlay and dwell feedback, corner source | actual source pixels/contour/transition; inspect same anchor, single held representation and reversible target; no extra instruction overlays |
| V04 | Tray / style / paper | native sheet + custom tray, live proposals | inspect medium/large and cancellation; real preview visible above panel; material drag independent of grabber |
| V05 | Calendar / timeline / search | 6 rows, one representative, current filters | same date rhythm; thin/quiet cell background, strong today, selected/hover only meaningful highlight; test draft/no content |
| V06 | Covers / reading / export | representative card and separate actual paper renderer | A/B native comparison; use shared static paper art, preserve logical coordinates and original text; verify long page crop and pagination |
| V07 | Collection / detail / batch | 4 columns with theme tinted tiles, English dates | reduce tile chroma, keep actual media colors and whitespace; density compare; no additional card descriptions |
| V08 | Settings / search / month / alerts / lock / backup | predominantly native controls | same functional labels and hierarchy; no ornamental transitions; inspect error/empty/recovery/privacy states |

## Native implementation strategy (not yet implemented)
1. Extract common static read/export paper header and object placement, use same logical width 340, padded total 390; do not bake editor controls into thumbnails. Render only visible first portion for cover, use bounded cached preview keyed by day, page revision, finish/theme and resolution, off the interaction critical path where possible. Keep existing art as fallback until preview ready.
2. Stable transition source identity includes route origin (calendar date, cover, timeline) + day; persist scroll anchors and month. If source has disappeared, ordinary local/native push/pop fallback. Do not animate to recycled cell.
3. Compare native iOS18+ zoom and iOS17 fallback in isolated spike, not an unconditional replacement of CaptureTouchHost window gesture. Apple reference: https://developer.apple.com/videos/play/wwdc2024/10145/ . For current custom route system consider persistent browse view plus matched geometry only for normal open/back; prevent hidden view touches/accessibility and stale region preference. Capture path remains independent.
4. Back cancellation must retain exact content and read state. Interactive edge drag and adjacent date gestures remain disjoint. Cover→paper and back should preserve position, shape and content; no blank flash, no redundant animation. Reduced Motion removes expansive travel.
5. Native compare screenshots at 320/375/390/430 pt, three themes, blank/draft/long text and images; actual simulator and device evidence distinguished. Record 20 normal open/back and cancellation cycles, scroll-anchor restoration, no accidental writes or misplaced capture. Measure cold/warm preview/open times and hitch count.

## Current evidence
Browser artifact authored, not executed/visually inspected on a native simulator in this turn. No final aesthetic decision, no production changes to cover design. V01/V06/M05 remain partially open. A later native comparison must use real application data fixtures and include screenshot/recording evidence, not replace this requirement with a browser demo.
