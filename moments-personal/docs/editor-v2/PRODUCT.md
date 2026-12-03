# Product and information architecture

## Primary journeys
| ID | Intent | Entry and outcome |
|---|---|---|
| J01 | Quick note | + → today's paper → tap text hint → type → Done; autosave and resume |
| J02 | Capture life | + → Camera → capture/confirm → preview → Keep photo OR lift subject |
| J03 | Import | + → Photos → system single/multi-select; single preview, multiple auto-layout; cancel preserves editor |
| J04 | New sticker | photo preview → hold subject → drag over edge → source retreats to paper corner → drop on paper → save/collect/select |
| J05 | Cross-date lift | while holding, drag to top → hover date ~1s or second finger selects date/month → target paper → drop; invalid release returns to source |
| J06 | Repeated lift | tap original thumbnail → hold next subject → drop; retain previous objects |
| J07 | Reuse | editor Stickers → four-column collection tray → tap auto-place/select or drag to exact position; no mandatory detail/date screen |
| J08 | Edit | select/drag object, pinch/rotate or handles; context-specific style and arrange tools; undo/redo |
| J09 | Revisit | Calendar/Timeline/Cover → read same record → Edit; back restores browsing state |
| J10 | Manage | Stickers → detail/name/source/usage/reuse/remove; long press multi-select; remove collection preserves placements |
| J11 | Protect | Settings → privacy, storage, backup/restore, recently deleted; no account requirement |

## Page inventory
| Page | Visible controls and states |
|---|---|
| Time | Calendar/Timeline selector; search; month arrows, swipe, month/year picker, Today; one sticker/day, text/photo marker, draft marker; past empty editable, future disabled; date preview representative selection |
| Timeline | reverse date order, content preview, search/date filter, empty and recovery states; retain scroll position |
| Journals | cover carousel with snap and date locator/search; empty +; open read; retain cover index |
| Reading | same paper renderer as editing, full screen; Back/Edit/More (export image/PDF, delete with confirmation); adjacent record swipe; no edit controls |
| Editing idle | top Back, Undo, Redo, Done; bottom Text, Camera, Photos, Stickers, Paper; tap initial text hint; no forced keyboard |
| Editing selected | bounds/handles; bottom Style, Arrange, Duplicate, Delete, More; blank tap deselects; text double tap editing, photo double tap preview |
| Photo preview | Back, Keep photo, hold subject, Choose subject alternative; loading/error/no subject; source thumbnail after lift |
| Target calendar | held sticker follows finger; month controls, valid dates, hover progress; cancel returns to source; tap alternative |
| Sticker tray | medium/large bottom tray, paper remains visible, Recent/All/search, 4 columns/date, + opens existing capture flow, empty state, tap or hold-drag, multi-add |
| Sticker detail | material preview, date/time, optional name, source photo/page, usage dates, place today/choose date, remove confirmation |
| Paper chooser | visual previews Fine/Rough/Frosted, immediate reversible change, theme global |
| Settings | Coffee/Moss/Rose, default finish, local privacy lock, storage, backup/export/import/restore, recently deleted |

## Object feature matrix
All three: add multiple, select, drag, scale, rotate, duplicate, arrange front/back and one step, lock/unlock, delete, undo/redo, cross-date copy/move, restore. Text: edit, width, size, font, color, alignment, wrapping. Photo: original preview, non-destructive crop, frames original/white/Polaroid/rounded, replace preserving transform, lift. Sticker: contour style original/white/cream/dark/paper-card, width, shadow, reset; source preview, save to library. Instance style never mutates shared media. User-selected source and placement dates remain distinct.

## Scope boundaries
No social, AI-written journal, store, complex template marketplace, painting suite or infinite canvas. No fake user collection in production. Default actions should require no style configuration. Search by text/date and optional sticker names; no automatic semantic search required.
