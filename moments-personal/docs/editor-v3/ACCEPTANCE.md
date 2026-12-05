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
