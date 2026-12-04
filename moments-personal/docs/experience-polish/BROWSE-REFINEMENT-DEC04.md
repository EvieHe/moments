# Approved browse refinement
Global neutral pure background, English UI, equal segmented controls without repeated root headings; icon-only symmetric dock and existing Write today action. Journal browse is a single large round white sheet with subtle shadow, actual authored composition and date at bottom right. Preserve native horizontal snap, cover flight, original openCover and edit routes. Calendar retains month grid; below it one list of descending daily banners, no duplicate month summary or Open journal button. Timeline uses left date and content-adaptive editorial media/text without center rule. Sticker library: horizontal named collection chips with up to 3 overlapping actual stickers, All includes all. Create/rename/delete collection via menu; move via sticker or selection menu. Optional backward-compatible collection metadata, deletion unfiles only; editor tray is not filtered by collection. Drawer sticker lives directly on the ivory canvas with ample whitespace and source photo below if available, no inset colored preview. Save/Share export same artwork. No capture or editor flow changes. User device acceptance.
Custom filled calendar and layered library glyphs share silhouette across selection states; tint conveys selection. Minimum segment hit height 44pt. Regression cases cover collection persistence/delete and deduplicated banner projection.

## Calendar A — approved refinement
Keep pure ivory background (#FEFDFA rounded RGB); white calendar panel, opaque #EFEEEA date cells, #F2F0EC daily banners, #373531 ink. Browse month header uses left-aligned month and smaller baseline year, two round arrow controls on right with 44pt hit targets. 63pt browse row, 14pt outside margins, 8pt panel inset, 3pt column gap; recorded number top-left and available thumbnail region below, adaptive width (about 43–46pt on common 375–390pt devices). Lifted PNGs are already cropped by Vision; remove nested 0.8 scale, not a new image crop or storage rewrite. Alpha-composited contact shadows, 12%/1.25pt/1pt calendar and 10%/1.5pt/1pt banner, preserve existing edge choice. Today dot. Capture target grid, hover regions, routes and gestures unchanged. No new borders or texture. User device visual acceptance.

### Calendar A — lighter tiles and swipe-only header
Browse date cells use #EFEEEA at 55% opacity over the white calendar panel (approximately #F6F6F3); ordinary date ink #726F69, today retains dark ink and theme dot. Remove visible month arrows from browse header; horizontal month swipe remains, tap month/year still opens picker, VoiceOver custom month actions retained. Capture target calendar and its buttons unchanged. Banner tint, thumbnail sizing and contour shadows unchanged. UI test now exercises swipe navigation.

### Calendar gesture correction
Browse dates activate on taps only, not drag release. Horizontal drag state tracks movement from 10pt; month commit threshold remains 65pt with directional ratio. No post-swipe lockout. Target placement gestures and approved appearance unchanged.


### Collection reuse
The editor tray shares the collection-chip rendering with the library but owns its own selected category, search and recent filter. The main library is the management surface; the tray is a placement surface. Existing direct tap and continuous drag retained. Recent and All in collection are scope-local filters; no-match filters can be cleared.

### Collection and source browsing refinements
Empty collection → Add stickers → select → commit. Existing filed stickers show their source collection and require explicit move confirmation; Cancel writes nothing. The sticker drawer's View original action is read-only and returns to the drawer; Extract more stickers is the separate existing capture route. While holding a sticker, Other dates receives a soft neutral capsule; existing top geometry and target logic preserved.

Sticker preview: source photograph itself is the read-only viewing control, no extra visible caption or icon. Source-less records have no such control. The shared artwork adapts subject bounding area to aspect ratio, retaining white edge, soft contact shadow and pure background; export omits interaction. Save/Share still export existing composite format.

### Direct editing refinements
Write text directly on paper for initial and subsequent notes. New secondary note is provisional until content exists, using the same persistent inline transaction and history. New appended photo or note requests scroll to appended content; continuous sticker placement does not use this request. Deselect stays reachable beside the existing source thumbnail while other tools retain horizontal overflow. No new style palette.

Calendar browsing remembers vertical position on explicit departure to journals or other tabs and restores it within the same month. Does not intercept scrolling, add a cooldown, or apply to the target placement calendar.

### Browse continuity
Selection-only toolbar uses existing neutral surface and icons. Filter changes exclude hidden selections. Long narrow journal covers use a readable top viewport of actual authored content, not a recomposed collage; full journal opening and flight remain native. Search results use actual content and return to the same search.

Sticker share choices: swipe previews or choose PNG / Original + Sticker / Card. Default original composition remains; no source means Card default. PNG uses actual transparent cutout; card uses the existing neutral artwork, never a second decorative frame. Save/Share honor the selected format.

Cross-date object transfer keeps existing object geometry and atomic history; the date chooser previews the destination and completion can be undone in the same edit session. Journal export opens a full-content, scrollable preview using the existing renderer and Image/PDF switch; PDF guides are display-only. No change to stored paper or capture.

Multi-photo workflow: batch import still auto-arranges and saves; reopen a saved photo to switch between the same journal's original photos, without a new import. Existing long-press gesture, original thumbnail and placement target are preserved. A new unsaved photo remains in the original single-source mode.

Timeline uses an unobtrusive month/year heading, variable single-photo height, shorter single-sticker rows and up to seven lines for text-only entries. Object Arrange section keeps existing four operations with directional icons and boundary disabling, no added tool row.

Style panels share neutral surface and actual artwork renderer. No inset decorative card. Text preview follows alignment and width; existing controls unchanged. Apply failure leaves the sheet open, Cancel/dismiss discard proposals. Sticker/text can remain in medium sheet, photo starts large for crop.

Theme and paper selectors retain their existing controls and options. Preview selected theme with latest journal content, and each paper finish with the current journal; empty journals show a type/ink sample only. Preview is read-only.

Recovery conflicts: select a vacant date explicitly; existing journal and recovered composition both remain. Never merge or overwrite automatically. Backup explains scope and replacement, filenames use export date, legacy JSON stays available under Other backup options.

Cover browse identity no longer depends on flight eligibility; explicit taps open a cover, scrolling remains native. Selected category fallback and search visibility reset are consistent after notebook restore.