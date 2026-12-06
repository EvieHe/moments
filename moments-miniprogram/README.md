# Moments Mini Program — Product V1 candidate
Open this directory in WeChat Developer Tools using a test AppID; touristappid remains a placeholder. Default entry is the product home, with calendar, notebooks, sticker collection and shared editor. Product data is isolated under moments-product-v1; prior spike uses moments-spike-v1. No network or automatic photo upload. Do not clear user data when testing upgrades.
## Verify
Run node tests/gesture.test.js, node tests/foundation.test.js, node tests/adapters.test.js, node tests/notebook.test.js, or use the isolated mini program CI.
## Device acceptance
1. Browse an empty date, return, verify no saved page; open today from + and calendar, write text, import real photos, restart and confirm same record.
2. Create a notebook, two pages on the same day, edit separately, return/reopen; check no cross-page mutation. Current notebook preview uses first real media/text, not a full composition.
3. Drag, rotate, pinch, cancel, undo/redo, lock, reorder, duplicate/delete, check saved data and export without selection border.
4. For model testing only, run bash scripts/fetch-model.sh on a network-enabled computer; transfer verified ONNX in a private WeChat file message. Select a photo, expand engineering controls, load local model and test cutout. Confirm actual transparent PNG, collection persistence and reuse on another day. Record device/base library, inference/load latency, errors; no proof yet of real inference or instance segmentation. No fake stickers.
5. For isolated old spike, directly open pages/spike/index in Developer Tools. Do not commit model or personal photos.
6. Real device checks, visual/Chinese approval, full backups, continuous take-and-drop, cross-device format, publishing and compliance are not complete. See docs/MASTER-ACCEPTANCE.md and docs/PRODUCT-V1.md.
