# REL01–05 privacy audit and copy review
Status: preliminary evidence, not final disclosure. Baseline 497e4ac. No new server, SDK or analytics authorized.
| Evidence | observed | remaining check |
|---|---|---|
| project.yml | no packages in YAML, automatic signing, iOS 17, iPhone-only, ID com.eviehe.moments.personal | all source/build files, linked frameworks, generated entitlements and SDKs |
| MomentsPersonalApp.swift | Application Support/MomentsPersonal; DEBUG fixture path; UIImagePickerController camera | Release excludes fixtures; file protection, OS backups, temporary fallback |
| PersonalRoot.swift | @AppStorage for language, lock, library density; PhotosUI, LocalAuthentication; user-directed share/import/export | all permissions, locale strings, cancellation, export metadata, temporary copies, system backup |
| PersonalStore.swift | JSON/hashed media, atomic writes, staging/restore, fileSize resourceValues, legacy JSON backup cap | validate actual timestamps/disk API use, protection, retention, deletion, low-storage recovery |
| PersonalCapture.swift:561 | systemUptime timing | confirm elapsed-event reason and never export boot time |
| NearbyPairing / NearbyWorkNetwork | X25519/HKDF, TLS PSK, Bonjour candidate, no product UI start per source | complete reachability, security review and actual runtime traces; encryption export questionnaire even if compiled but unused |
| App/PrivacyInfo.xcprivacy | expected path returned 404 | check other target resources; do not assume absent everywhere |
No evidence of developer upload in sampled core, but no exhaustive source tree or binary audit. No final App Privacy label. Data processed on device is not automatically collected by developer. User-directed exports, system iCloud/Files and Photos, website and support contact are distinct. Do not promise all data never leaves the device or backups are encrypted.
## Reproduce full audit (Mac)
```sh
git rev-parse HEAD
git ls-files moments-personal
rg -n -i 'URLSession|https?://|NW(Connection|Browser|Listener)|MultipeerConnectivity|CloudKit|Firebase|analytics|tracking|Crashlytics|Sentry|openURL|WKWebView|UserDefaults|AppStorage|systemUptime|mach_absolute_time|creationDate|modificationDate|attributesOfItem|resourceValues|statfs|volumeAvailableCapacity|activeInputModes|PHPhotoLibrary|requestAuthorization|LAContext|print\(|os_log' moments-personal/App moments-personal/project.yml
find moments-personal \( -name '*.xcprivacy' -o -name '*.entitlements' -o -name 'Package.resolved' -o -name 'InfoPlist.strings' \)
```
Read every relevant match and linked dependency; inspect built Info.plist, entitlements, manifests, Xcode archive privacy report. Verify Release clean launch with airplane mode, then online with traffic monitoring; exercise camera/picker/Face ID/export/restore, log/temp lifecycle and device backup behavior. Run explicit nearby two-device cases only if enabled. Record exact SHA, OS/SDK, steps and results. Grep is not proof of absence.
## Manifest candidate
NSPrivacyTracking=false, empty tracking domains and collected types only if full audit confirms. UserDefaults CA92.1 for app-only preference storage, SystemBootTime 35F9.1 for elapsed event timing (no off-device transmission); verify official reasons against all calls. File size alone does not imply timestamp API; inspect timestamps, disk capacity, keyboards and all listed APIs. No speculative reasons. Required resources must actually appear in built app. No ATT if no tracking. Candidate in docs only until exhaustive inventory and packaging path confirmed.
## Permission copy (pending owner approval)
| key | English | 简体中文 |
|---|---|---|
| NSCameraUsageDescription | Take photos to add to your journal or turn into stickers. | 拍摄照片，用于手帐记录或制作贴纸。 |
| NSPhotoLibraryAddUsageDescription | Save the artwork you choose to your photo library. | 将你选择保存的作品存入系统相册。 |
| NSFaceIDUsageDescription | Use Face ID to unlock your private journals. | 使用面容 ID 解锁你的私人手帐。 |
| NSLocalNetworkUsageDescription (only if SH12 ships) | Find nearby Moments devices when you choose to exchange work. | 当你主动交换作品时，查找附近的 Moments 设备。 |
Use system picker; no blanket read permission without actual need. No prompts at launch. App entry Settings > About: Privacy Policy / 隐私政策, Terms of Use / 使用条款, Support / 帮助与反馈, Version / 版本. Include approved local text for offline access and public HTTPS link; no analytics. No mandatory new onboarding.
## Label worksheet
Candidate no developer data collection, no tracking, no advertising, no accounts, no third-party analytics: each pending full source/build/runtime verification. Photo, journal, stickers, preferences remain device-local in core; optional sharing initiated by user. Support contact may receive email and attachments outside app; website provider logs and privacy need review. Do not submit until evidence and owner review. Encryption: CryptoKit hash and candidate key agreement, OS security/transport; answer actual App Store Connect questionnaire, do not set false exempt flag without classification.
