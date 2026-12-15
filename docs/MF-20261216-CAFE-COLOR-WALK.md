# Café & Color Walk · V5

## Scope and approval
User approved the 11 V4 template directions, requested real photography replacement and delivery to the product development branch. SOP V3: 57d2dc81c5c0062c6d103a31c7333a99c3aaf2dc.

- 11 Life templates, 30 logical user photo slots; 31 photography sample uses from 27 unique supplied photographs. No AI-generated photography. Pexels originals remain private; only composite catalog posters are bundled, never inserted into user pages.
- Moon notes: full-paper replaceable photo, editable independent chalk decorations. Rain in pieces: one logical photo, same crop for complementary regions. Template placements deterministic; existing winter, calendar and layout paths retained.
- 11 independent transparent decorations including two brown chalk variants; reused ds2-ins system decoration registration. No separate editor or duplicate data storage.
- Existing installed iOS fonts approximate the approved preview; exact font embedding/license not verified. Some sample crops retain less than 65% of source area. User media and crop remain editable.

## Delivery and verification
Product branch integration/ios-v1 and feature branch feat/templates-cafe-color-walk landed at dda193e94f48f4e894275c3bb682dd176a12e5e1 via non-forced fast-forward. Full asset provenance and final Git hashes: moments-personal/App/VectorKitResources/cafe-v5-candidate.json.

| Gate | Evidence |
|---|---|
| Implementation | 11 recipes registered, 30 slots, 11 independent decorations and 11 composite posters committed. |
| HTML | 11/11 papers and 49/49 images decoded; replacement, crop and paired mask sync, empty state and preview checked. No JS errors. External font requests may fail offline. |
| Asset integrity | 44/44 asset and configuration Git blob hashes match final tree. |
| Native | XCTest cases added/updated; build and XCTest not executed in this environment. Initial push run 49591410321: portable asset verifier failed; native validation was in progress at inspection. Follow-up run 49592476102 covers the verifier repair; see below. |
| UX/visual | Native font, edit/gesture/save/reopen/export, existing calendar and winter regression, paired Live playback synchronization/performance pending actual device verification. |

No TestFlight or external distribution requested. Do not claim native release readiness from HTML or asset checks; use actual CI and device validation before formal release. Pexels composite use and generated sticker provenance recorded; no blanket guarantee of third-party rights.

## Follow-up: portable asset gate repair
- Initial exact-source [run 49591410321](https://github.com/EvieHe/moments/actions/runs/49591410321), job 152709535982, failed on `ds2-ins-winter-crescent`: the verifier hard-coded `artwork.png` rather than the image filename declared in `Contents.json`. Café assets use the same named-file convention.
- Product repair [`7c16d07`](https://github.com/EvieHe/moments/commit/7c16d07d1f32146c8099839b82bde61aa3d6acdf) reads the declared local PNG basename, rejects unsafe paths, symlinks and extra PNGs, retains SHA-256/unique digest, PNG header, CRC, size, alpha and manifest/catalog equality checks. No product UI, path, steps, data or visual change. Remote source read back; actual portable verification pending in [run 49592476102](https://github.com/EvieHe/moments/actions/runs/49592476102).
- Native code review confirms a full-paper slot for Moon Notes and a single `rainPair` contour with shared crop. The paired renderer currently constructs two `PaperRasterMovie` views; synchronized Live playback, duplicate decode cost and export fidelity remain unverified and must not be called passed. Native font parity and sample crop quality also remain open. Existing delivery owner dot remains responsible for full CI/release coordination; no duplicate release request created.

- Follow-up run 49592476102 reached the next strict PNG check and failed on `ds2-ins-winter-crescent` (8-bit indexed PNG with tRNS). Remote bytes inspected: crescent, full moon, and silver heart all contain PLTE and nonopaque tRNS entries. Repair [`9c79e8a`](https://github.com/EvieHe/moments/commit/9c79e8a0f1c8748b127c01be7c7ab7a85711c217) validates indexed alpha palette bounds, presence of image data and nonopaque alpha, retains all other assertions; does not change product assets or native code. New exact-source run: [49592734472](https://github.com/EvieHe/moments/actions/runs/49592734472) (in_progress, no conclusion)
