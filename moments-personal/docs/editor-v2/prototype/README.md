# Editor V2 browser prototype
Open index.html in a desktop or mobile browser. This is a separate interactive design validation artifact, not the native app. The initial collection is explicitly seeded with three illustrative SVG materials and a sample record; the production app still starts empty.

Normal entry: Time / Journals / Stickers / +. Edit a date, add text/photos/stickers, select and style, move/scale/rotate with touch/handles or desktop wheel, arrange, lock, duplicate, delete and undo/redo. Import actual image files; multiple files auto-place. The sample café photo in the sticker tray provides a known-subject simulation: hold a subject, drag past the photo edge, then drop or hover another date. Actual native Vision, physical multi-touch, and camera permissions are not proven by this simulation. Browser storage uses localStorage; large images are resized for this prototype, not suitable as an original-photo archive.

## Validation record
2026-12-03, Chromium headless, 19 scenario groups passed. The restricted browser prevented navigation to file/localhost, so tests used page.set_content with a localStorage test double; serialized-state rehydration used a fresh page seeded with the persisted JSON. This verifies serialization/UI, not actual Safari/file storage. The layout check was a no-horizontal-overflow check at 320/375/390/430 px; screenshots of calendar, editor, tray and style panel were manually inspected at 390 px. No claim of comprehensive visual or accessibility acceptance.
- A/J: note, collection tap/select, actual single photo file preview/keep/frame, multiple photo import, same record through cover/timeline.
- B: style and size apply/cancel, duplicate/arrange/delete/undo/redo, paper and read mode, direct object drag, corner resize, lock/unlock, cross-date copy/move.
- C: known-subject long hold → photo edge → paper drop; hover target date → drop; invalid release returns original with no write.
- D: serialized-state rehydration, remove collection retains placement, document-width checks.
Known gaps: inline text editor uses a sheet in this prototype, not the intended final in-place UI; no real segmentation, physical pinch/two-finger tests, multi-select sticker tray, full date navigation/search/scroll and large backup performance. Contour demonstration is approximate. Do not mark M1 fully closed. Native changes and evidence are separate in STATUS.md.

## Reproduce the browser checks
From this directory on a machine with Python 3:

```sh
python -m pip install playwright pillow
python -m playwright install chromium
python moments-v2-browser-checks.py
python moments-v2-gesture-checks.py
```
Optional MOMENTS_CHROMIUM points at a locally installed Chromium executable. MOMENTS_PROTOTYPE overrides index.html. The tests use an explicit storage double, not actual persisted Safari data. Both scripts match the locally executed source byte-for-byte.
