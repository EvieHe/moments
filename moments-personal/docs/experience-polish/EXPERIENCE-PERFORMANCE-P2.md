# Performance P2 — rendering and live interaction (approved 2026-12-15)
Base 64d31667c2f5eb345ce657c27669383c514e469a, branch feat/experience-system-rebuild. Scope 1–5 from approved plan. Preserve full visual result, gestures, existing transaction/export path; no product navigation or extra steps. Native evidence and measured ROI required before declaring complete.

P21: fixed pager static runs, contiguous original z-order, opt-out for authored entrance, movement, playback, masks or per-photo shader. Saved fixed cards only; editor, export, reader actions, flights retain live renderer. Cache only actual device-scale bounded rasters, idle admission and live fallback, no persistent previews or destructive changes.
P22: isolate pair/corner/group preview presentation; retain geometry constraints, revision guards and one final commit.
P23: repeatable fixture/scenario performance baseline and local trace, no personal identifiers.
P24: static paper surface composition/cache and GPU shadow geometry; no flattening moving layers or changing appearance.
P25: native video only on explicitly non-composited surfaces, pixel fallback for masks, filters and composited works.
Reference: Apple WWDC25 Optimize SwiftUI performance with Instruments; Apple Demystify and eliminate hitches in the render phase; AVPlayerLayer. Native measurements required.
