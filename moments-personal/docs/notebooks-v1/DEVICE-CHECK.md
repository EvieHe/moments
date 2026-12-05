# Native validation and device checklist
## One-time assistance
CI has repeatedly reported failure without steps or available logs; the Linux environment cannot run iOS XCTest. On a Mac with Xcode, an installed iOS simulator runtime and XcodeGen, check out the current notebooks branch and run from the repository root:
```bash
bash moments-personal/scripts/verify-notebooks-native.sh
```
The script tests committed HEAD in a temporary project and newly created simulator. It does not overwrite the developer's local Xcode project or touch real-phone data. It preserves diagnostic logs and xcresult outside the build directory. Use --build-only for compile diagnosis, --all for full regression. If setup/build fails, send diagnostics.log and (if available) summary.txt from the printed report directory. Keep the complete xcresult locally for investigation.
## Real device — check only after successful compilation
Back up current data before upgrading. Use the same existing bundle ID/signing team; do not uninstall to install an update.
1. Home: only Diary initially; existing dates still visible, no Timeline/Journal switchers, real media banners, create a named book.
2. Open book, edit Page 1, Done returns to same page, create Page 2, name it; swipe between pages, pinch 1→2→3→4→1 near the second page, verify focus and no accidental editor opening. Try page-number jump and reopen app.
3. Create a sticker from a photo, hold without release, hover a collapsed book then a page, move and release; check only one copy persisted, original-photo return still works. Scroll to first/last pages while holding and cancel a lift; cancellation must not save.
4. Compare daily/custom editor with text, photo shape and sticker controls; no duplicate editor, preserve zoom/rotation/undo. Check export and collection share modal.
5. Delete/restore a test page or book, copy/move it, verify originals and shared stickers remain intact; export and restore a backup with both kinds of books using a disposable test data set.
6. Inspect actual screenshots on the device, especially the home banner, one-page cover, 2–4-column overview and expanded target list. No clipping, overlapping toolbar, or placeholder art. Check Reduce Motion.
All these are open until evidenced. Do not treat algorithm results as a device acceptance.
