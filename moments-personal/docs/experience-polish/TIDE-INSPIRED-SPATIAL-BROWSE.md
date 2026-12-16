# Tide-inspired spatial browse — 2026-12-16
Baseline: integration/ios-v1 4f6421bf5f30a69624dbbbc9c234fd65cda5f413. Reference: user-provided 23.7s Tide screen recording, observed translucent tonal chrome, distinct selected glyph/background, quiet first screen, continuous scenery switching, restrained vertical reveal. Exact implementation and friction coefficients unknown. Adapt visual principles, do not copy assets or add navigation.

| ID | Requirement / acceptance |
|---|---|
| TB01 | Shared tonal dock and collection tabs: selected foreground and opaque contrast-safe backing pair; inactive controls readable over any imagery, dark/light surfaces, reduced transparency; no washed-out selected label, no stacked shadows. Existing targets and actions unchanged. |
| TB02 | Calendar and daily stickers retain first-screen direct access; shelf starts below initial viewport where space allows, controlled native deceleration, small presentation-only reveal, stable touch geometry; no delays, new steps or forced scroll snap. Compact screen content remains reachable. |
| TB03 | Persist device-level Card / Full screen preference, default Card preserves approved flow. Existing page-layout menu and Settings expose choice; choosing either opens same single-page rail on current page. Full screen uses width-sized native rail, aspect-fit artwork without cropping, no adjacent card perspective, existing header/footer and read/edit tap; card mode and 2–4 column overview preserved. No new required interaction. |
| TB04 | Shared geometry for opening/closing/reader return, no new per-frame document updates; reduced motion keeps direct native paging. Preserve page ID, pinch, strip (card only), browse/read/edit/back and accessibility. |
| TB05 | Native build, targeted geometry tests, screen recording A/B on same device; contrast, small/large screens, mixed paper ratios, fast reversing scroll, switching modes and last page. No claim of exact Tide curve or measured FPS without evidence. |

Implementation will reuse the native pager, existing motion observers, glass controls and store caches; no schema migration, new assets or parallel editor. Source/CI/device evidence tracked separately. User paths and step count unchanged; optional preference only. 
