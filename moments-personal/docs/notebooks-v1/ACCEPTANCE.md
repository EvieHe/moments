# Acceptance ledger — all open initially
N01 old diary survives upgrade and default Diary appears only once; date calendar unchanged.
N02 one banner per book, actual stickers/fallback, Diary first, add at end; no Timeline or Journals switcher.
N03 create named book with first page, cancel/blank name behavior, edit and reopen; explicit blank page durable.
N04 page navigation horizontal/2/3/4 columns, pinch focus and accessibility fallback, name/number jump, stable anchor.
N05 rename/reorder/duplicate/delete/restore; Diary date uniqueness/protection.
N06 daily and custom use same editor; text/photo/sticker/shape/undo/save/export parity.
N07 capture from custom page returns there; continuous lift, source return, cross-day/cross-page transfer preserved.
N08 all media referenced, backup restore legacy/new including trash, invalid references rejected; pending placement recovery.
N09 sticker-only collection retains search, detail modal and share; deleting library item does not corrupt pages.
N10 stress 100+ pages, 320–430pt, all themes, scrolling and animation device check.
Do not label source review as native acceptance.

## Evidence checkpoint
The source implementation and four added store/density test methods plus custom book UI test are committed; native acceptance remains open for N01–N10. Isolated Swift identity/density modules passed 3,839 assertions; this proves those pure algorithms, not native persistence or SwiftUI behavior. Whole-book deletion is recoverable archival; permanent whole-book purge is not exposed in V1. Retain original legacy diary date ordering (most recent first).

Integration requirement: custom book Done returns to selected cover, direct daily Done keeps reading mode; search opens the same editor then restores search and Journal root, library-origin custom pages return to the collection. After deletion/move, preserve nearest remaining page, not first page. These are source changes and require native acceptance.

Cross-book placement acceptance extension (N07): hold a subject, enter targets, hover a collapsed notebook header for one second, continue holding to a page row, hover to open its paper, then drop once. Confirm source return remains available, tapping with the second finger still works, clipped rows cannot open, first/last rows remain selectable at scroll limits, and cancel/release before reaching paper does not save. Exercise 100+ pages and both directions. Pure edge velocity algorithm passed 15,032 assertions; device/controller integration remains unverified.

N04/N10 browser polish: anchored pinch feedback and density focus restoration, full-page overview, adaptive raster tier. Exact isolated density module passed 20,683 assertions. See DEVICE-CHECK.md for native and physical device acceptance; all native gates remain open.
