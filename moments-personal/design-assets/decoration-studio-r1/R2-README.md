# Decoration Studio R2 implementation contract (review only)

- `property-contract.json`: 32 original assets, explicit typed field defaults, per-asset renderer family and sizing/flip policies; prototype only. Adapter must validate before exposing any field. Default date resolves once at insertion, not on reopen. SVG coordinate stroke units convert through a nominal size adapter and stay independent of width/height edits. Distinct spacing semantics never batch together.
- `legacy-routing.json`: 188 stable IDs (187 frozen manifest + originalHeadphones), proposed browse taxonomy only. This does not change old entries, style, favorites, or runtime support. Legacy UI-like items remain addressable but are not recommended. Photo-layout assets are not decoration assets.
- `acceptance.json`: 14 executable-test design cases, all NOT_RUN. Links to M04/ED/MF in the product document; no existing test is removed.
- `scene-gallery.svg`: eight actual authored scene pages in one SVG, not real-photo or native app screenshots.

JSON generation checks: unique IDs, complete defaults for declared semantic fields, 188 legacy IDs. Full asset XML parse, browser/native rendering, real-photo design review and native regression remain open.
