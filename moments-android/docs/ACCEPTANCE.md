# Android acceptance ledger
Baseline bdfde80d9f695096ffd3d3e5fb75dbe1638693c8; all rows OPEN unless exact evidence says otherwise. Initial group matrix, not a replacement for complete upstream rows. P0 blocks core vertical slice; P1 blocks full parity; P2 blocks release as applicable. Verification levels: S source, J JVM, B SDK build, E emulator, D physical, V owner visual/copy. No Android acceptance inherited from iOS.
| ID | Priority | Scope / upstream mapping | Required acceptance | Status |
|---|---|---|---|---|
| A00 | P0 | Isolated branch, build | Gradle build/lint + unit tests, emulator launch, no iOS path changes | OPEN |
| A01 | P0 | F11/F13/N07/C02–C12 | Same pointer from real photo through target 1s dwell, fresh paper drop; source return, second finger, cancel/late mask/edge scroll; exactly one intent; J/E/D | CORE SOURCE ONLY |
| A02 | P0 | F07/F11/P01–03 | No-GMS offline segmentation on real photos, alpha, EXIF, no-subject, per-instance Add all, benchmarks | OPEN |
| A03 | P0 | F02/F12/Q/N08 | SHA256 immutable media, one atomic placement+library, fault injection, retry/kill/reopen, no duplicates or partial state | OPEN |
| A04 | P0 | F14/N01–N05/N10 | Daily identity, no untouched records, custom books, 1–4 density, restore anchors, search/trash, 100+ pages | OPEN |
| A05 | P0 | F04/F06/F09/F13/V31-01/03/06 | Same editor, signed board, move/zoom/rotation/lock/undo, text input, no empty placeholder jump, accessible dock | OPEN |
| A06 | P1 | F05/F08/F10/V31-02/04/05/07/08 | Photo crop/shape/corners/frame, real alpha outlines, fonts/colors, decoration, paper, edit/cover/export fidelity | OPEN |
| A07 | P1 | F01/F03/F16/N09/B1–B3 | Collection/detail/search/filter/style, long-press continuous placement, remove without losing placed media | OPEN |
| A08 | P1 | P02/P03/F18 | Single and multi-photo Add all, editable results, three layout templates preview/cancel/apply, undo | OPEN |
| A09 | P1 | F15/SH01–07/10 | Actual native-resolution transparent PNG, PDF, export parity, per-format preview independence, outlines, no clipping | OPEN |
| A10 | P1 | SH09/11/12 | Selective editable package validation, additive import, explicit authenticated nearby exchange without GMS | OPEN |
| A11 | P2 | SH08/13 | Recap and optional UWB separate from required exchange | OPEN |
| A12 | P0 | F/V/M/R01/N10 | Approved brand, real screenshot comparisons, 320–430dp/tablet, accessibility, no unwanted borders, all Chinese copy user-reviewed | OPEN |
| A13 | P0 | Q/N08 | Legacy/new archive import/export fixtures both platforms, malicious lengths/digests/ref rejection, crash-safe restore/trash | OPEN |
| A14 | P2 | Distribution | Device matrix, privacy, store filing/policy, SDK/signing, internal testing and rollback | OPEN |
Evidence: initial reducer source/tests and CI configuration, native SDK and device acceptance not yet run. Next: SDK project and actual segmentation/gesture vertical slice, then detailed individual upstream row mapping. No claims of feature completeness.

## M0 follow-up
Portable checks passed at afe08cbc4d09a5f542f116ab2bafcb52880bd05f, Actions run 47658392384 (not Android acceptance). Added mask-generation rejection for stale inference after return. Native Gradle/Compose/Room checkpoint: calendar to primary text and explicit Save/Back, one date key, no blank row, database close/reopen test. A00/A03/A04 remain OPEN until SDK/emulator checks; A01 remains partial. This is not the final editor; in-flight unsaved draft recovery, object/layer model, custom books, stickers and all other ledger scope are not implemented. Provisional app identifier matches iOS namespace; debug suffix .dev; no release signing. Native workflow uses pinned Gradle installed by CI; wrapper generation/checksum and schema commit pending. No install/release claim until actual build evidence.

## M1 source checkpoint
SDK CI failures: missing sdkmanager at ea526c1; obsolete default tools package at cc708e9; explicitly install platform-tools/android-36/build-tools 36.0.0 at 9b756cc. Latest portable check at ea526c1 passed (47658683142). M1 source adds Photo Picker/immutable bytes, real model adapter and alpha processing, Room media placement+collection and schema migration. The explicit photo/subject preview is a diagnostic path, not continuous drag. A01/A02/A03/A04/A05/A07 remain OPEN. No SDK or inference result claimed. See SEGMENTATION-SPIKE.md.

CI update: SDK installation and verification succeeded at 9b756cc; Gradle configuration failed because Maven Central returned HTTP 429 for multiple pinned dependencies (run 47662002548); no Kotlin/native compile occurred. Added CI-only Google Cloud Maven Central mirror per https://docs.cloud.google.com/docs/buildpacks/java, enabled branch Gradle cache, selected AOSP emulator (no GMS) and added database transaction test. Dependency versions and normal local repositories unchanged. Build remains unverified.