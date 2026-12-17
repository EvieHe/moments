# Moments · media feasibility lab

Isolated research only. No credentials, service, upload or iOS change. Run from a clean repository root without a local assets directory. Fetch integration/ios-v1 including commit 5f7b0501edbb5769b086a7116294e11881cdf02b. Use Python 3.12, Pillow 13, NumPy, FFmpeg with libx264 and Node with @napi-rs/canvas 0.1.100 available outside the app.

    python wechat/labs/probe.py > run.log
    node wechat/labs/verify.cjs > canvas.log

Compare the 21 fixture SHA256 digests to evidence.txt. Outputs in lab-out are local review only. Do not publish fixtures. Motion-AB.mp4 shows original alpha on the left, threshold GIF on the right, both on charcoal. The actual GIF has 60 full local palettes and 90/90/80 ms delays. Errors use black and white composites before video encoding. The video uses uniform source sampling. The HTML embeds all frames to isolate drawing from IO. Never use this caching pattern in production. Node renders that same paint function twice from new contexts at 0/3120/5200 ms. This checks reproducibility within one engine only. Photos use center cover. Grade, shadow, native text metrics and reveal are not matched. Swing is simulated. Policy assertions are in-memory, not network tests.

picker.js is a standalone unexecuted device probe. On iPhone WeChat use a test Live Photo with known motion, ordinary still, GIF and separate movie. Run image, mix and video independently. Log OS/device alongside the report. File keys and format alone cannot prove paired video access. Require independently decoded motion from one original selection, matched orientation and duration. Manual video selection does not pass. Verify GIF frame count and delays after selection separately. Do not log paths, submit personal media or run on production.
