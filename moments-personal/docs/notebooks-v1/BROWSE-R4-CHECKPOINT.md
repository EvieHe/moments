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

### December · 交付复核

源码及测试版本 `b89e72d6427a483ede1aca9e389d8d8a642483aa`，已合入体验分支 `6c97c22f9184bd3b7000aff1ca43b2105b6a2029`。封面采用确认后的 Material Lab B，2–4 pt 薄页边、仅前封面转动，峰值 25°。本分支按 December 改内页侧向投影，同宽邻页 48°，窄幅邻页按相对宽度连续减到 20°。不改变用户的页面比例。

| 路径与编号 | 行为、步骤和视觉影响 | 可用证据 |
|---|---|---|
| NB01–04、B01、B03 | 点封面直接到上次有效页，返回原书架。保留长按换封面、空册与原始纸面，取消书架布局框之外的倾斜和飞行占位的白底。缩放、书脊、上提和两侧光照使用共享进度。 | 封面端点、尺寸、投影、弹簧与播放范围测试。真机连续性待验。 |
| NB05–08、NB11、B02 | 居中后点入查看，再进入原编辑器。查看和相邻固定页统一垂直定位，纸外空白及上滑逐层返回。既有缩放、长页、草稿恢复、原片、导出和保存路径保留。无额外步骤。 | 纸面比例、圆角、点击区域、取消及重抓测试。原生编辑保存未执行。 |
| NB09–10、NB12、B04 | 单列多页可直接拖缩略图，沿用原滚动位置与页 ID，保留布局菜单及页码跳转。最多挂载 13 项，开册时推迟静态预览，单页及小视口不占空间。 | 边界、反向、定位与可见窗口测试。新增 testNotebookStripScrubsWithoutEditingAndRestoresPage 待跑。 |
| D01–02、V01–03 | 默认月历首屏释放书架空间。已有年月弹层可选周视图，取消不生效，原跨日与空日入口保留。贴纸下日期可进入当日详情。日期标记、玻璃前景和封面下方标题统一，跨日预览收在边距内。 | 周边界、月历行高、短列表居中、跨空日和边缘淡出测试。新增 testWeekViewCancelAndMonthRestoreLeaveCreationUntouched 待跑。 |
| B05、X01 | 默认首页使用离线雾林，阅读时以预合成柔焦层过渡。主题预览和实际首页同源，自选照片、纯色、封面与动态背景继续生效。无联网等待、数据迁移或新授权。 | 资源尺寸和哈希已复核。安全区、背景和文字对比度需要实机复核。 |

上述 5 组路径均已接入代码。Linux Swift 6.0.3、Swift 5 模式下用临时 SwiftPM 测试目标运行实际可移植源码和测试方法。DailyHomeRibbonSwipeTests 14 项、DecemberNotebookTests 7 项、HomeVisualGeometryTests 中 13 项、JournalMotionTests 中 4 项，共 38/38 通过，失败 0。覆盖可移植部分，未将依赖 Apple 框架的测试计入通过数。App、Tests、UITests 全量 Swift 语法解析及 git diff --check 通过。ci-fast.py 六组便携检查通过，另跑过播放相位、页面事务和解码队列脚本。

本机无 Xcode。本分支独立原生构建 0/1、新增 UI 自动化 0/2、上述五组真机体验验收 0/5，均未执行。源分支 CI 不计入本版本验收。未改 workflow、签名、数据模型或发布分支。


### 集中合并决策 · 2026-12-16
用户要求把 December 原生优化与已确认 Material Lab B 合入唯一产品分支。December 11d14b4 已包含体验分支 6c97c22 的完整历史（6 ahead/0 behind），无需分别合两次。与 integration/ios-v1 9da33778 的 4 个共同改动文件逐 hunk 合并：DynamicStickerEditor 保留解码所有权并接入原 alpha 像素滤镜；JournalColorGrade 保留 tiledImage 性能实现及宠物滤镜缓存；PersonalStore 保留 page journal、导入/页面索引并合入 stickerFilter 及宠物模板样式；StudioControls 保留系统 segmented 及宠物模板封面、前景/背景。其余主线新增素材和模板保留原 blob。用户最新 B 设计优先：内页沿用大圆角 12.5%/30pt 上限，保留 December 的缩略图条、混合比例布局、首屏/背景、反向手势、48°/窄邻页20°自适应投影；玻璃局部浅底恢复 0.62 保证前景对比。无新步骤，原数据和素材不删。更新已有半径断言与正式视觉基线一致。
合并候选的源码差异复核并不代表设备验收。按 Runbook 的正式合并门禁，须以合并后的精确 HEAD 完成 full native、Release smoke、完整回归；先开启现有 workflow 的该候选分支 push allowlist，不改变任何断言、签名、正式门禁或发布流程。

### 合并候选原生回归修复
Run 49695190848: Debug Native build 成功；ARM64/Release 编译在 HomeVisualGeometry.swift 147 行 CGFloat 运算符歧义失败，显式类型修正。UI shard 0 实际失败：单页手帐宽度 277.33 未达到既有 84% 屏幕宽度断言；采用单页独立 90% 宽度上限，共享飞行/浏览/返回几何，多页不变，保留原比例和高度上限。原始裁剪测试未找到 topLeft 角点：补充父容器保留子元素和角点明确的 accessibility element，不更改手势和裁剪边界。原断言均保留；单页新增几何回归。上述修复待精确 HEAD 原生重验，裁剪根因及其他分片未确认，不宣称 UI 回归通过。
