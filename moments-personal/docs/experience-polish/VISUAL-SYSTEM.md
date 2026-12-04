# Moments visual system — approved refinement (2026-12-04)

Scope: F01/F14–F16, V01–V08, M02/M05, Q06/Q10/Q11. User approved the nine visual changes and explicitly asked for substantially larger Journals and balanced navigation. This supersedes contradictory visual prescriptions in BROWSE-CONTENT, VISUAL-REVIEW and prior handoff; functional acceptance remains unchanged.

## Visual language
Content first: no decorative enclosing tiles around cutouts in Calendar, Timeline or Stickers, including when the authored placement uses the card edge style. Preserve the authored style on the actual journal and export. Photos retain their native rectangular silhouette, not a second card. No fake illustrations, notes, automatic decorative text, or recoloring. Use near-white existing app background, primary ink, theme accent only for active states. Consistent rounded glyphs, 44pt targets, serif medium titles, quieter secondary type, 8/12/16/24 spacing rhythm. Paper retains distinct materials with finer, less repetitive grain.

## Page specifications
- Calendar: six stable rows, seven columns, continuous visible horizontal solid week rules; date at top, one larger free cutout underneath, no cell background except an active drag destination; today underline and draft mark. Keep hit testing and target progression. Calendar/Timeline is a flat two-choice text tab with underline, no segmented pill.
- Timeline: retain central axis and alternating memories, one to three distinct actual media; responsive aspect-fit arrangement with no arbitrary rotation, no card edge in browse, no fake text icon. Text-only days show date opposite the actual text; media-only days show date once. Flexible minimum row height based on content, no duplication.
- Stickers: four columns, larger free objects, low-emphasis dates, default no search bar or filter chips; one ellipsis menu holds search/all/recent/select/settings. Active search and selection remain explicit. Detail: large unframed preview, quiet metadata, obvious place action, secondary actions still available.
- Journals: one dominant paper per viewport, responsive width near screen minus 40pt, use available height rather than 267x358 fixed card, horizontally snap and preserve source identity. Fit all authored objects including signed/extended board, preserving relative geometry and rotation. Keep paper edge only here; no fake cover layout. Long pages may make miniature text small; open actual paper for readability. Header remains aligned at top. No schema changes.
- Navigation: exactly three equal-width destinations centered across the screen, without outer capsule. Separate circular write action in a reserved trailing-side row above navigation; does not overlap journal/content, changes no destination. Preserve accessibility identifiers and write-today route. Chosen instead of squeezing four controls into one row; no floating drag customization this round.
- Editor: quiet flat tool rail, same source thumbnail position and 44pt targets. Keep all existing actions, use existing overflow for infrequent actions; no changes to capture gesture or persistence. Empty note placeholder is functional, not emotional. Settings and error/permission interactions stay native.
- Icons: use lightweight native rounded SF fallback and original rounded navigation glyphs implemented as a small drawing view; no vector catalog reactivation, no AppIcon change while launch recovery is protected. Final brand/AppIcon selection and native visual comparison remain open.

## Verification
Compare blank, mixed, text-only, photo-only, draft and long/signed journal at 320/375/390/430pt, three themes. Check no enclosing frame in browse even when an authored layer uses card, no duplicated date, cover occupies most of usable area, equal nav centers and independent plus, search/filter/selection paths. Existing twenty cover returns and three persisted cold relaunches remain required. Verify current SHA via native CI and actual screenshots; no visual PASS from static code. Physical over-install, continuous extraction and cross-date gesture still require device. Preserve prior accepted flows and data.

**Interaction protection:** the cross-day capture calendar retains the original compact 49pt date cells and reduced artwork size, while regular browsing uses 61pt rows. Do not enlarge the live destination grid at the expense of reachability during a held gesture.


**Brand implementation update:** [ICON-SYSTEM.md](ICON-SYSTEM.md) supersedes the temporary icon fallback provision. Use the approved Curved/Broken catalog with an actual AppIcon and a small UIImage-based view. Native system menu controls remain native. Brand and theme are independent; AppIcon rose/ivory is fixed, UI glyphs are tinted by the selected theme.


[Two destinations](TWO-DESTINATIONS.md) supersedes three-tab and browse solid-week-rule layout.


**Final approved brand:** the charcoal/ivory M mascot in [ICON-SYSTEM.md](ICON-SYSTEM.md) replaces the previous rose monogram. Fixed monochrome brand, theme-specific utility glyphs. Preserve the approved silhouette and both small trailing dots; no upper-right dot or additional decoration.
