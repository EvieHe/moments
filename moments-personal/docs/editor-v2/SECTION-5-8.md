# Approved scope closure: sections 5.1–8.4
This is a native-app delivery checklist, not a browser demo checklist. The user explicitly requires every item to be implemented and self-tested; physical iPhone testing is reserved for the user. Earlier e6a692a 21-test result is a baseline, not proof of these additions. Use STATUS.md and this matrix together. A row cannot be closed if any required behavior is missing.

| ID | Scope and required behavior | Self-test / device separation |
|---|---|---|
| 5.1a | Editor tray shows actual personal collection, four columns, short dates, Recent/All, search name/date, medium/large detents | UI seeded library plus empty state, filters and sizing |
| 5.1b | Tap auto-places and selects, no extra date choice; multi-select adds all with deterministic spacing; cancel no write | UI flow, store atomic batch, cold restart |
| 5.1c | Long-hold drag out of tray, continuous finger tracking, exact drop; + opens existing capture source; empty has camera/library | controller + UI, actual continuous touch device |
| 5.2a | Direct move, pinch scale, rotate, corner/rotation handles; locked object cannot transform | geometry/command tests, UI alternatives, physical gestures device |
| 5.2b | Five edge styles, width, shadow, real alpha contour, live preview and cancel; per-instance persistence | legacy/roundtrip, UI and rendered samples |
| 5.2c | Arrange 4 directions, duplicate, delete/undo, source via more/double tap, lock/unlock | store + UI |
| 5.3a | Camera/direct gallery, single preview keep/lift, multi-import automatic layout; loading, cancel, errors | store/UI with fixtures, actual camera/library device |
| 5.3b | Photos share object move/scale/rotation and selection; frame Original/White/Polaroid/Rounded, nondestructive crop, replace preserving transform, open source, delete no damage to dependent stickers | geometry, roundtrip, UI, device photos |
| 5.4a | Tap initial note, add independent text, double-tap edit, width/size/font/color/weight/alignment, wrap, empty cleanup | long text/Chinese fixture, UI, layout |
| 5.5 | Visual paper picker, immediate reversible change, global theme independent, default finish | store/UI and screenshot |
| 6a | True native Vision on photo, 450ms hold, drag over edge, source retreat, uninterrupted drop, select and save/collect | controller and store tests; real Vision/physical touch device |
| 6b | Cross-date hover and second finger/month, target preview, release validation, exact placement; repeat via source thumbnail; separate entry/source/current dates | controller and physical touch device |
| 6c | No subject/cancel/interruption/invalid target no writes; stable pending id, retry/discard and process death recovery | store fault injection, UI and device |
| 7a | Tap/double tap/drag/pinch/rotate/handles/context menu; blank scroll, view zoom, no conflicting edge swipe; fixed gesture target | UI/geometry/controller, device |
| 7b | Read adjacent swipe, capture second finger date not transform; keyboard and accessible alternatives | controller/UI, device |
| 8.1 | Calendar/timeline last choice, swipe/arrows, month/year jump/Today, search text/date, representative sticker selection, draft marker, past empty entry, preserved month/scroll | navigation UI, store |
| 8.2 | Covers/snap/date locate/search, full read/edit and adjacent swipe; page image/PDF export; whole-page delete confirmation/recently deleted restore | store/UI, exported file content |
| 8.3 | Four columns, recent/all/search, detail/name/source/time/usage dates, quick place today, choose date, batch select/remove; existing placements safe | store/UI, cold restart |
| 8.4 | Theme/default paper, device-auth privacy lock, storage usage/cleanup with reference safety, scalable backup/restore and recent delete | store/backup tests; system auth/files device |

Cross-cutting: one date one record, non-destructive originals, shared read/edit/export renderer, versioned migration, stable logical geometry as height grows, atomic mutations, editor command undo/redo, no fake collection in production. No destructive pruning of media while undo/pending/recently deleted can reference it. Verify 320/375/390/430 widths, keyboard, long text, 6-row calendar, all themes and accessibility; run scale tests and measure performance separately. Do not make the user verify software features that can be checked with simulator/unit tests. No new product decisions or navigation changes without a documented deviation.

## Work order
1. Collection, sticker actions, calendar search/representative and recoverable management are independent native increments.
2. Shared paper renderer and all object kinds, migration, edit history and photo import, preserving capture.
3. Remaining capture recovery, reader export/navigation and settings, large backup and performance.
4. Full matrix regression; publish exact commit, CI, test counts and explicit device-only steps. A pending CI is not a pass.
