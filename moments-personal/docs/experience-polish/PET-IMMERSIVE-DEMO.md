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


## V3: local physical inertia, no new scrolling mechanism

- Reuse the V2 notebook native pager and its single CADisplayLink, plus NotebookPreparedTexture for the homepage's 31 independently rendered pieces across 9 artworks (first/second/peek/mews/small-love, 24 clock heads, two photos). Full-bleed photography background `issue` stays attached to the paper. All titles, graphics, clock faces, glass chrome and fixed layout remain stationary relative to the page. The original V2 complete posters remain unchanged; home-only non-photo plates and alpha masks derive from the same local design; no independently distributable source photo is added.
- Reuse the existing native layer driver. Shared bounded spring (k=190, damping=15, mass=1, 120Hz substeps, max ±10 points) now continues with zero velocity input after native rail settles. Smooth velocity target, same offset/rotation function for native prepared texture and fallback, physical tail reaches identity before sleeping; normal photo slots have lower weight than stickers, locked/calendar/empty and paused content stays fixed. Existing reader-arrival eligibility is not changed. Reader route-completion behavior is unchanged. Reduce Motion bypasses local effect.
- Background actor prepares tight masked crops from existing poster once, serial and cancel-aware, with 42 MiB cost-limited cache. Per-frame work only transforms the admitted native CALayers; no alpha raster or UIImage generation in the scroll tick, no per-element display link, physics engine or new gesture. Cold asset preparation displays the complete poster until ready.
- Path/steps: launch, swipe, hide/show chrome, open existing create/calendar/material and select saved work unchanged; zero new UI, navigation or storage. Nine presets have motion; the full-bleed photo background remains still. Ordinary diary photo and sticker media use common weights. Home title and composition unaffected.
- Browser actual test: 390×844 touch swipe midpoint 0.487 with nonzero local offset, native-like snap reaches exactly page 1 while displacement remains -4.97, crosses positive 0.67, decays to zero and RAF stops. All 31 pieces decoded; photo weight 0.4; gallery selection, chrome hide/restore, Reduce Motion and no JS errors. Standalone numeric reproduction at 30/60/120 Hz: rebound, bounded under 10, settled after roughly 0.67–0.70 seconds. Original spring test criteria preserved; photo slot assertion intentionally updated for newly requested behavior, now verifies lower weight and locked zero; added release/settling across refresh rates XCTest. Native Xcode compile, XCTest, device GPU/frame time/memory and real visual feel **not executed**, CI/TF not requested. No claim of 60/120fps on device.
- Asset identity (Git hashes verified):
  - moments-pet-motion-adventure-base.imageset/adventure-base.jpg: 726155497d4254c38c6f7d08a777d5a977308c88
  - moments-pet-motion-adventure-mask.imageset/adventure-mask.png: 0a32e207e6902d8b85bba29e1066f6d39383dbe2
  - moments-pet-motion-trouble-base.imageset/trouble-base.jpg: 0fb00ca47a34535460cf80586e1b469767847f50
  - moments-pet-motion-trouble-mask.imageset/trouble-mask.png: ce811948516cbaf6a1e5d413a6b0850f5dc41d49
  - moments-pet-motion-mews-base.imageset/mews-base.jpg: 8cf25c4c2ad9fec683bfc0ef33fa38369cf97180
  - moments-pet-motion-mews-mask.imageset/mews-mask.png: 3df498a01929e5e4a60cdceb82c2fe843fb213b0
  - moments-pet-motion-peek-base.imageset/peek-base.jpg: 18cf1c1f6e5f52183c1dd3ee7326a6cde38d698a
  - moments-pet-motion-peek-mask.imageset/peek-mask.png: 556362d21a80a956f3e83f953be551716eeb9eb5
  - moments-pet-motion-small-love-base.imageset/small-love-base.jpg: c5ac77bfbfc2a6640076609e4983a4ac91484aee
  - moments-pet-motion-small-love-mask.imageset/small-love-mask.png: 7ea77cdfd5381c3e061a2364ffc18ade2a43c3a5
  - moments-pet-motion-darling-base.imageset/darling-base.jpg: 0fb0e1c9a828a1ece1ec242187584e5c33b4df5e
  - moments-pet-motion-darling-mask.imageset/darling-mask.png: 2eaf3c7688a33bc3589728235625312d7702765d
  - moments-pet-motion-chaos-base.imageset/chaos-base.jpg: 06381367ac2f84d861b7db4d9af10d7f1b50920b
  - moments-pet-motion-chaos-mask.imageset/chaos-mask.png: dbecb2736e367612279b5b7c7ddb68d537d24b29
  - moments-pet-motion-hours-base.imageset/hours-base.jpg: 5393711d4685d01d7daa40e1665a519e58172e75
  - moments-pet-motion-hours-mask.imageset/hours-mask.png: d0518be4264100acfc094f5637042230b6c16e58
  - moments-pet-motion-busy-day-base.imageset/busy-day-base.jpg: c78e7eb7b5b8f7e20c7210af871b661d757749e9
  - moments-pet-motion-busy-day-mask.imageset/busy-day-mask.png: 8c50972b0f55b55af7b2090182708fc55c24104a
