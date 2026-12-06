# Moments Mini Program — engineering spike
Open this directory in WeChat Developer Tools with a test AppID. Current project uses touristappid; API availability in tourist mode is unverified. This is an engineering page, not approved product UI. It uses isolated local storage under moments-spike-v1, never uploads photographs and does not touch iOS data.
## Portable checks
`node tests/gesture.test.js` and `node tests/foundation.test.js`. 1300 + 1558 isolated JS assertions executed in the development tool against the authored functions; not a WeChat build or real storage/pixel test.
## Device spike
1. Choose a real photo. Move it, pinch/rotate, cancel gestures, close/reopen and compare positions and image. Import multiple photos and verify topmost hit. Export scene preview; selection frame must not appear.
2. Run `bash scripts/fetch-model.sh` on a network-enabled computer. The upstream fixture is ~4.7 MB; script verifies the rembg published MD5 and prints SHA256. Transfer that exact ONNX to a private WeChat file message, use Load local model in the spike. Model is never automatically downloaded or bundled. Do not commit model/photo files.
3. Select photo, tap Test subject cutout, inspect transparency and retained original photo; record model load, inference, total latency, base library, device, OS, quality and errors. Repeat 20 images and 3 devices. This is saliency, not instance segmentation. No real model execution verified yet.
4. Verify cancel/denied permissions/low disk/corrupt snapshot/missing image/unknown version using disposable data. The store uses two local snapshots; media MD5 is a local fixture identifier, not iOS SHA256 compatibility. No cleanup or backup yet; clear mini program may lose records.
5. Offscreen canvas and inference compatibility, platform privacy disclosures, device touch coordinates, actual alpha PNG, filesystem guarantees and model license/redistribution still open. All Chinese copy provisional.
See docs/MASTER-ACCEPTANCE.md for acceptance contracts.
