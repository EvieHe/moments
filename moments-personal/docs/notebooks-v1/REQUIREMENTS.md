# Notebooks V1 — approved product structure
Baseline: 29bfb62604765be16ef0843f61b77e16b1deb1fd. Independent branch; Editor V3 remains shared. 
## R1 Home
Journal is one scrollable calendar followed by Notebooks banners, not Calendar/Timeline tabs. Calendar remains daily-only, same date opens same Diary page, existing month gesture intact. Diary is always first; only default book at first launch. Custom books sorted recently edited, each banner left title and page count, right 3–5 distinct real sticker instances (fallback actual photo/text or quiet blank). New notebook + at end. No fake content.
## R2 Books
Diary is protected, one page per date, no persisted empty untouched days. Custom books stable UUID, ordered UUID pages; explicit empty page valid; multiple pages same day. Name optional per page, fallback Page N; Diary fallback date, preserve custom titles when reordered. Name and optional paper finish at creation; create first page and enter editor. Rename, delete with recoverable trash, page copy/move/reorder, duplicate. Never delete shared media from other pages or library.
## R3 Browser
Reuse former Journals page previews and horizontal pager; tap page opens shared editor; return to same page. New page appended; Diary + opens today. Page number opens name/number search/jump. Pinch between 1/2/3/4-column modes (not editor zoom), anchor focused page. Grid tap opens same page in single mode; long press manages pages. Explicit density control accessibility fallback. Restore last page, optionally density. No complex book animation.
## R4 Stickers
Right tab exclusively existing sticker library/collections/search/detail/share; remove Journals/Timeline redundant routes from normal navigation. Retain existing global + capture, defaults today; capture from book page returns there. Preserve continuous lift/drop, source thumbnail, existing date targeting and cross-page copy/move. Add custom target access without forced selection on routine creation. 
## R5 Integrity
Daily and custom share PersonalPage, Editor V3, media hashes, render/export and undo. Old archive/drafts/trash untouched; no fabricated date IDs. Backups include all live/deleted pages and media, validation rejects malformed refs. No destructive migration. No account/cloud/community.
