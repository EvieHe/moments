# Notebook Browse r4 — implementation checkpoint
Base: b08f41cfcc7ab79df6e9855d6c6e1af68ec9353f (integration/ios-v1 at start). User confirmed r4 demo and independent development branch. Scope remains NB01–NB12 in main:docs/MF-20261214-NOTEBOOK-BROWSE.md with approved inertia override.

## Implementation
- NB01: real home tile art extracted and reused; measured source, one progress cover rotation/size, actual inner page. Reverse uses last actual page and verifies restored home tile frame; stale frame falls back to fade. Home layout and normal entry retained.
- NB02/NB03: native iOS 17 scroll rail and view-aligned snap. B perspective with interpolated mixed focus width and distance depth/fade; bounded artwork overlay (max 12 page views), real page IDs, actual frame capture, fixed aspect / legacy full page. Side tap centers; centered stable tap opens.
- NB04: continuous shared spring fed by scroll velocity; default 10pt cap, ~3.8deg, slight material/order differences, static photos/text, decoration subdued, reduced-motion zero. No arrival restart. Actual dynamic media center/reader retain existing playback policy; transition phase continuity remains unresolved/untested (flight currently static).
- NB05–NB08: source-sensitive notebook reader context, measured paper flight, horizontal reader navigation reused, interactive upward collapse with cancellation, second tap edits, Done/Back after reader-origin edit return to viewer. Existing draft recovery/direct creation retained. Read-only return does not call finish or cancel a draft.
- NB09/NB10: existing density probe, overview morph, capture/menus reused; fixed fit reader scroll is disabled to avoid competing with route swipe; enlarged/legacy reader keeps existing scroll. Noninteractive flight guards, scene/reduced-motion cancellation.
- NB11/NB12: no persistence schema or editor transaction rewrite. Existing storage/ID/render/cache mechanisms reused; no new product UI controls. Actual native hit testing, complete data/adjacent-entry regression, dynamic playback handoff, accessibility, large-page performance and device visuals remain unverified.

## Evidence and blockers
Four targeted XCTest methods added to JournalMotionTests. Standalone Linux Swift 5 language-mode harness of pure geometry/spring equations ran 5,391 assertions successfully (320/375/390/430 widths, five ratios, 0–1000 pages, 30/60/120Hz, bounded range, reversal, settle, reader thresholds). This does NOT compile the SwiftUI/UIKit target or run the repository XCTest suite. No Xcode in this environment; this isolated branch is not in the current workflow push allowlist and connector does not expose workflow dispatch. Native CI, UI automation, real dynamic assets, and device recordings are outstanding. Do not merge/distribute as an accepted release.

## Follow-up: actual experience code, not deferred validation
NB04/NB05: browse, flight and reader now use a shared page-scoped playback epoch and bounded last-decoded-frame cache. The existing dynamic sticker and raster movie decoders resume at the shared phase; flight renders real dynamic content instead of a frozen preview. Offscreen decoders retain their existing cancellation. Authored arrival replay is suppressed for notebook reading. Reader chrome is faded independently of the shared sheet; a normal photo tap enters editing from notebook reading, while the original photo remains available through context menu/accessibility action. Exact cross-surface visual continuity, native compile, physical interaction and memory behavior still require native execution; no claim of passed device tests.

Home transition correction: keep both real home and book surfaces mounted during the one progress-driven transition; defer route teardown until close animation completes. Inner paper scales continuously from the cover geometry, independent of cover aspect. On scene interruption/Reduce Motion, settle the intended route. Added two targeted tests for the shared playback epoch/eviction; these require native XCTest.

## December 原生视觉迭代 · 2026-12-16

基线为 feat/experience-system-rebuild 的 07f3da8 与用户确认的 Moments-December.html。实现以现有 SwiftUI 纸面、滚动容器、缩略图缓存和播放会话为准。原型示例照片与日期只用于构图参考，不写入用户手帐。

- P0 / NB01–08、NB10–12。点封面绕书脊展开，纸面先出现，再淡出封面。反向拖动使用同一进度，书架在下方时先上提。翻阅按原比例适配，侧页先居中，点中心查看，再点进入现有编辑器。上滑或点空白逐级返回，保留页 ID 与首页滚动位置。查看返回的邻页、圆角、转场尺寸跟随真实纸面。减少动态效果时保留平面浏览。
- P1 / NB09、NB10。单列增加可拖动的缩略图条，只有真实多页且可用高度足够时显示。保留页码跳转、双指概览、1–4 列、加页、长按和全部管理动作。缩略图只读，只保留附近页，复用原生滚动状态。
- P1 / V01–03、D01–02、B05、X01。首页保留日历、每日贴纸、双列书架顺序，常规屏幕露出书架。标题、纸边与装订、玻璃控件和背景调色统一，保留自定义主题、纯色、背景图、单册封面、贴纸选材与跨日手势。小屏与辅助字号以内容完整和可滚动优先。

真机核对单页、空册、长册、混合比例、重开上次页、换页后返回、半程取消、编辑保存与草稿恢复、降动态和降透明度。视觉与帧率以 iOS 实际运行结果为准。
