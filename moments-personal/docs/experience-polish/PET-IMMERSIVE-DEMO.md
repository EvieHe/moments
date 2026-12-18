# Pet immersive home visual candidate

Branch-only UI review; base integration/ios-v1 5aace4c. No merge, CI or TestFlight requested.

- Preset posters are display-only; original creation pipeline, PersonalStore, privacy lock and existing user data remain intact. Calendar and sticker views are reused in an overlay drawer. The center plus invokes existing creation. The overflow menu selects a real diary/notebook, returns to presets, opens settings, or opens the prior home. Pinned notebook preference is separate from page data; deleting a notebook falls back to presets. Swipe uses native page scrolling; tap hides/restores chrome without changing selection; saved content uses the existing JournalCoverPreview including motion. Presets are static photographic compositions in this first visual candidate.
- Four 1080×1440 compositions: adventure, small-love, hours, busy-day. Original source photographs from existing receipt, not enlarged poster pixels. Clock face and hand are independently rebuilt; existing slot IDs preserved. Subtle default media outlines updated for new creations only. Other six poster images unchanged. Native fonts and editable layer alignment require actual iPhone review.
- User path: open → swipe → tap full frame → tap restore → create or open calendar/material drawer → select home notebook via overflow. Existing home remains accessible in overflow. No mandatory additional steps in creation. No backend/data migration. No claim of native compilation or device smoke (Linux environment). Check launch, all ten frames, drawer dismiss, plus cancel/create, pin and relaunch, and return to original home before approving.


## V2: screen-first art and the existing notebook native pager

- Home-only 1080×2340 (9:19.5) artwork: all ten preset posters have a separate `moments-pet-home-` catalog asset. The initial blue page has a full-height textured field, larger cat and manually refined forehead mask; second page reflows the burst design. Eight other compositions adapted to the tall canvas (clock layouts retained). The original creation recipes, previews, 9:16 journal page defaults, and existing stored pages are not changed. Photos are the prior pet receipt sources; these are complete display-only compositions, not reusable source photos or separate cutouts.
- Replace the prior TabView with the same native ScrollView rail, NotebookPagerArtwork, NotebookPagerMotion, CaptureScrollProbe, NotebookBrowseGeometry and NotebookBrowseSnap used in PersonalRoot.bookPages. Existing NotebookProjectedCard gives full-screen retreat/24pt corners/4.6% shrink on a drag, native paging and limited neighboring artwork. Tap is home-specific (toggle controls rather than open editor) and gated until centered/not scrolling. Reduce Motion retained. The three controls shrink to 46/56pt, overflow 44pt. No extra action, screen, confirmation or data write. Calendar, create, material drawer, selection, settings, legacy home unchanged.
- Actual offline HTML browser validation at 390×844: ten 1080×2340 images loaded, touch swipe midpoint position 0.487, scale 0.954, snap to page 1 exactly, hide/restore controls, gallery selection, no JS exceptions. CSS approximates the same retreat function; native is the real shared engine. Native Xcode compile, launch, touch feel and other device dimensions not tested (Linux); no CI or TestFlight requested. Presets remain static art; layer movement on saved diary pages remains the existing renderer. User needs first two screens and paging approval before broader feature work.
- V2 home-only assets (Git blob hashes recorded and verified):
  - moments-pet-home-adventure.imageset/poster.jpg: 6f8dcfa9ad753f5acd36b61d103b00f2a582b378
  - moments-pet-home-trouble.imageset/poster.jpg: 92fbbfe9f377fbd68506ebfbb62672d2da120022
  - moments-pet-home-mews.imageset/poster.jpg: 9dfebd9a8da10685a684eb95c70ff8ef1d7d036c
  - moments-pet-home-issue.imageset/poster.jpg: ad538abd0ddf1b584273fbd1e97cf44fbb043c1a
  - moments-pet-home-peek.imageset/poster.jpg: 870ba4b4b0f5932ff43a5ea36b5defec486af5f8
  - moments-pet-home-small-love.imageset/poster.jpg: 6498da3d6963a7fec1effc2f8f79bd642addba88
  - moments-pet-home-hours.imageset/poster.jpg: 9d4d0439f52a04fc738d849935f67c296e633b55
  - moments-pet-home-darling.imageset/poster.jpg: b4ca568d8989d8620da209ce64f83ecd80cda6d4
  - moments-pet-home-chaos.imageset/poster.jpg: 008b1c8d58bceca4b29a2f20e8b2f3fceb14881e
  - moments-pet-home-busy-day.imageset/poster.jpg: 46f3deae596ea2f5bf61688a342ac28ef1cc65af
