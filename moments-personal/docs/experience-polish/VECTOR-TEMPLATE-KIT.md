# 矢量素材库与模板创作专项（VK01–VK08）
基线 949a0ae3c486bad34678afdeb9a0ea439c8b3bd8；原生 checkpoint 47758600211 双 SDK、unit、选定 UI 成功，full gate 跳过。关联 F02/F04/F06/F09/F15/F18/C13/V02/V03/V06/A07、V31-04/06/07/08、N06/N08、SL01–05。独立分支 feat/vector-template-kit-v1；不改日历、不覆盖贴纸专项、不发布。
## 资源冻结与审查
原包 moments-editor-kit-v1.zip，SHA256 46be22b655ae14def497c3a64171243ce20e8678f0f8f3e3c68379ea9ea6c9ce。实际解压并检查：187 SVG、187 矢量 PDF imageset（单页，无嵌入图像/字体，preserves-vector-representation true），116 editorial / 36 food-weekly / 25 shared / 10 photo-layout；78 vector、69 component、30 text-style、10 layout。40 variants 的 slot 数、边界及引用通过检查。COMPRESSION 12 的第4/8 slot 矩形交叠 0.002259（归一化面积），须真实轮廓/描边碰撞测试，不允许直接裁切或改确认图。其他变体不是逐个视觉确认，Food Notes 候选；不可宣称商用清权。原包 reference、preview、demo-only、HTML 不进入 App。源素材、许可、参考来源和字体轮廓授权逐项记录，未知不得进正式发行。
## 视觉与交互
既有 V31 Decor 横滑 dock/统一 inspector 内展示 Editorial / Food & Weekly / Shared，再按类型筛选；原生形状保留，Photo layouts 在照片工具单独展示。透明缩略图不加重框，留白、现有主题和图标。点击即落入纸面并选中，独立层，继承 transform/lock/arrange/undo；可着色字段按实际图形分类，不能将多色原图整体染色。69 component 按字段实现文字/日期/编号/对话框等原生参数，30 text-style 区分可编辑文字与固定艺术字；固定路径提供独立原生文字替代而非假编辑。保留 PDF/SVG 原始比例和视觉。确认 COMPRESSION 12 的不对称分区、标题及真实物件主次，OBJECTS 周报编辑式对齐、Food Notes 不冒充确认；实际渲染预览，禁止照片矩形占位与伪统计。
## 技术
现有 PersonalLayer/PersonalPage/PersonalStore 是唯一持久路径，复用 V31 decoration、PaperObjectEditor、JournalStaticCanvas、JournalExport、JournalAutoLayout review，扩展可选稳定 assetID/组件参数，不新建第二编辑器。版本检测、备份、WorkPackageCodec/近场分享、未知 ID 和旧 reader 防覆盖同步设计；不可把 vector 写入用户贴纸集或当日历代表。XcodeGen App 路径下装入经校验原始 xcassets、原始 PDF（按实际分辨率直接绘制的资源路径）、manifest 和 template JSON；SVG 原件另存为源资产。单一 renderer 服务编辑/预览/封面/导出；PDF 由 CGPDFPage 按输出 rect 绘制，按 zoom/output scale 有界缓存，不放大缩略图，原彩/适用单色独立处理。
模板 planner 无 IO：原始 JSON 解码校验、900×1200 normalized 坐标按现有340pt逻辑宽统一缩放（高453.33pt），保持原始选择顺序、真实 alpha bounds/长宽比 contain，安全描边和旋转边界，保持主视觉，碰撞时局部调整或提示，禁止静默裁剪/丢弃。保留已锁定和历史层；预览快照绑定原 page 与选择，确认时检查 stale source，一次原子提交、撤销/取消零写入。分页容量 12/16/12；Diary 每日唯一，不创建重复日期，超容量以同页连续版面区段表示（候选技术方案，验收须覆盖分享分页及旧内容），自定义本可使用同样连续纸面以统一模型，不改变 PageRef。选 30 时 12/12/6 或 16/14；每个区段按真实数量选 variant。模板文本使用实际来源日期、页码、数量，无数据不伪造。现有自动排版与已确认日历不改。
## 依赖和交付顺序
1. 资源完整性/布局 schema/纯 planner + 单测；2. 原始资源导入与共享 renderer；3. 装饰层及组件编辑、存储和交换兼容；4. 真实预览、生成事务及导出；5. 等 SL 专项合入后复用 collectExtractedBatch、分类和 sweep/tray 走完整 Demo；不在本分支复制 SL 实现。6. 原生/视觉/全量/设备；不降低历史门禁。主线目前尚未含 SL，已查 666fa92 分支领先5提交，依赖等待其验收及合入。资源从本地容器到 GitHub 二进制通道尚未建立（git DNS 不通）；不能用替代资源。
## 验收台账
| ID | 证据要求 | 状态 |
|---|---|---|
| VK01 | 原包哈希、187原始素材/PDF/40布局逐项校验，生产包排除演示和引用图，来源/商用审查 | P：静态通过，授权及生产入库待完成 |
| VK02 | 187入口显示、分类/类型、原生字段、各适用颜色、变换/删除/层级/undo/锁定，实际截图 | N |
| VK03 | 1×/2×/4×原生画布及2160px PNG/PDF 透明边缘对照、读编封面一致 | N |
| VK04 | 3模板×1/3/6/9/12/15/30，窄/宽/孔洞/透明留白，数量不丢、无越界遮挡，实际截图对照（12贴纸确认稿重点） | N |
| VK05 | preview/confirm/cancel/undo/stale/write failure，旧版归档、历史引用、冷启、近场交换/备份完整 | N |
| VK06 | 日历→今天→手帐→多图→仅收藏→模板→分类/最近滑选→生成→编辑→保存→高清分享；真实 Vision 与 picker | BLOCKED：SL 未合入 |
| VK07 | 双SDK、全部 native unit、相关 UI 及最终 full；精确SHA、run、日志、截图 | N |
| VK08 | 真机高倍率/双指手感/实际照片/分享与视觉审查，商用许可闭环 | N |
不将资源静态校验等同于原生验收，不降低原有台账标准。

## 首次源代码 checkpoint
新增 VectorKitCatalog/VectorKitTemplate 严格 schema 解码及 VectorKitPlanner（顺序分页、等比 contain、旋转边界、边缘安全余量、冲突显式拒绝）；新增合成布局 XCTest，尚未在 native CI 执行。真实 40 variants 测试、已知交叠局部修复、原始资源入库、渲染、图层和 UI 尚未实施。冲突拒绝是开发保护，不是最终可用体验。仅为本分支增加 workflow push filter，无门禁削减。VK04 P（纯代码部分），VK07 N。

## 资源与几何 checkpoint
322668a：187 SVG 原文件（Git blob 聚合指纹 3954185735 与 ZIP 一致）、3 套 JSON（40 variants）已进入 design-assets。fcb18f1：App 候选资源目录和 bundle loader 已进入源码，187 imageset 使用原始 SVG 而非重绘/位图；原包二进制 PDF 未入库，SVG 原生编译及高倍率清晰度未验证。manifest 基于原包与预览恢复，原始商业权利仍待逐项确认。preview/reference/demo-only 未进入生产目录。
当前修复 COMPRESSION 12 交叠：保留原 slot 中心、等比局部缩小两贴纸，单次修正下限 85%，仍无法避让则拒绝，不截断/静默丢失；仅保守包围盒，并非真实轮廓最终验收。Python 镜像几何检查原始 40 variants×49 个交替宽高组合（1960 个组合）：14 次交叠均在可修复范围，最小比例 0.86955。新增 XCTest 真实 bundle 187 资源查找及原配置矩阵，未执行。编辑器入口、图层持久化、原生组件、模板生成 UI、高清导出及全路径均未完成。VK01/VK04 P；VK02/03/05/07/08 N；VK06 BLOCKED（SL 未合入）。

## VK02 first editor slice (source, not acceptance)
Run 47848567872 / 2430888: Linux fast and unsigned iPhoneOS build passed; simulator test build failed at VectorKitPlannerTests.swift:10 type-check timeout. Fixed by explicitly typed dictionary and intermediate numeric values; no assertions removed. Added kitVector decoration kind (old readers fail decode instead of discarding unknown art), optional stable asset ID and monochrome tint, bundle membership validation on add/update/reload/backup/WorkPackage shared validation. Same PaperObjectArt renderer and existing Decor panel, native preset buttons retained; Editorial/Food & Weekly/Shared and artwork type filters; 78 vector and 30 lettering assets available as vector artwork. Only monochrome originals (verified one explicit color in source) offer tint; original color reset supported. Artwork aspect-fit; corner resizing uses existing scale path for kit vectors. No changes to calendar or SL code. New backup/cold reload/invalid-ID/duplicate/remove regression; native results pending. 69 editable components and 10 photo layouts remain open, including native text alternatives; transparent hit testing and true high-resolution fidelity not yet verified. VK02 P; VK03/VK05 remain N. Existing asset catalog SVG is a candidate rendering path, not PDF export proof.

## VK02/VK04/VK05 source checkpoint: actual editable template proposal
- Native e-09 three-color circles (independent palette colors) and e-06 oval/text component implemented for original template references; library offers only real supported assets (110 of 187), not 67 unimplemented components/10 photo layouts. Fixed lettering remains original vector; editable alternatives not complete.
- Idle toolbar Templates chooses COMPRESSION/OBJECTS/Food Notes, opens existing tray in selection mode; selected IDs in existing visible grid order; Generate presents actual JournalStaticCanvas of proposed independent layers. No parallel editor, no calendar changes. Apply uses same atomic write/history, exact source-page and library snapshot, no recency update until confirmation, preserves every prior layer/finish/representative. Continuations append to one paper, 900:1200 section ratio; native text and original art; original media keys, no flatten. Actual selected sticker dates/count. Uses bitmap aspect metadata (alpha trimming/contour and transparent hit test still open), existing paper finish (reference background exactness open), conservative rotation/avoidance; original edge with no shadow for generated layers (editable), no fake photos. Only e-06/e-09 supported components are native. No actual screenshot acceptance yet. Source candidate 21 requested count/template cases in store tests, stale/backup/undo, two real UI tests with screenshots; full CI requested, results pending. VK02/04/05 P, VK03/07/08 open, VK06 still depends on SL merge and real photo path. Existing CI iteration f348a43 Linux success, native builds running at time of change; separate full group preserves old run.

### Real-config edge correction before full gate
Actual original COMPRESSION/12 includes four rule slots only 1.2523 logical pt high and folios 7.51/9.39pt high. Prior layer minimum would reject these. Kit-only geometry permits small exact frames; c-42 stretch-only draws the source line coordinates with proportional stroke, not other asset distortion. Native template text uses compact glyph measurement and existing editable text object (no 40pt empty minimum); old non-template note metrics unchanged. Compact text flag additive; old readers with no remaining new decoration could display larger text bounds; contents retained, backwards visual fidelity not claimed. Corrected new test undo call to existing undoEdit. 12-sticker regression explicitly asserts thin rule. Native/visual acceptance pending.

### Exact Swift planner verification and editor size boundary correction
Linux Swift CLI compiled exact planner Git blob ddfedaf273bc521134efebaf8ae5e58f00ba5a7a, verified hash, reading original asset-manifest and all 3 template JSON. 2,205 template/count/aspect-pair cases, 20,188 placements: all planner order/count/aspect/rotation bounding rectangles passed; 336 placements could not map to old editor scale floor (min requested 0.17617, max 1.96324). Not a PASS for the editor. Preserve planned geometry using optional per-instance base edge only if legacy 108.8pt base would force scale below 0.25; keep existing scale range and all original item behavior, add bound validation, tests and backward visual caveat if old app reads a sticker-only page after all new art removed. Re-run exact planner+editorSizing portable matrix; native, visual and full regressions remain open.

### Portable verification evidence — 4a1b6d8 (not native acceptance)
- Linux Swift CLI exact planner Git blob `61b42b847bc7185d60c7a3cd042b7d286d708fd4`; tested harness Git blob `7497a3ed3e834aaaa25840d0d5ad99e2ae792b34`. Reproduction from moments-personal: `swiftc App/VectorKitPlanner.swift docs/experience-polish/vector-kit-validation/main.swift -o /tmp/vector-kit-check && /tmp/vector-kit-check /path/to/original/moments-editor-kit`.
- Actual result: `cases=2205 placements=20188 failures=0 customBases=336 minScale=0.2857142857142857 maxScale=1.963235294117647`. Covers all 40 variants, overflow and 49 alternating aspect-pair combinations, selection order, page count, containment, AABB collision, aspect and representable editor sizes. Does not cover actual alpha silhouette, SwiftUI/UIKit fonts, persistence, visual comparison or export.
- Original ZIP vs App resource JSON normalized FNV32 fingerprints matched: ordered variants compression 3664796057, objects 926865125, food-notes 663566294; metadata 1922283246/1524942737/3418705690 respectively; manifest assets 307146610, source mapping 2027056306. These are cross-check fingerprints, not cryptographic proof of byte identity.
- Native status observed: f348a43 run 47853467588 Linux fast and unsigned iPhoneOS SDK compile passed; simulator still in progress at check. Full run 47855590983 for cumulative source 4a1b6d8 queued. Superseded 7cfd202/fbc519b full runs canceled by later fixes, not counted as passing. All VK rows remain open; no signed-device install or visual approval.

## OA01–OA04 Object Atlas / 纯贴纸自适应排版 V1（独立子分支）
用户确认 2026-12-07 最后一张纯物件拼贴：真实贴纸为唯一主体、无标题/符号/分割线、细白边、无阴影、大小错落、局部聚集与非对称留白。复用 VK04/05/07/08 与 F02/F04/F05/A07；不改三套已存在模板 JSON，不修改日历或 SL。
- OA01：复用 Templates 菜单/选择/预览/原子确认，新增 object-atlas 策略；独立图层、保留历史内容、选中顺序及源图，连续纸面区段，15 个/区段且均分末段。已有纸张背景保留，不强改全页主题。
- OA02：纯 Swift 多候选动态矩形布局，实际宽高比、大中小权重、局部聚集、轻旋转、边缘候选、平衡/覆盖评分、保守碰撞/安全间距、确定性无丢失 fallback；不读取固定槽位。V1 尚无真实 alpha 碰撞、语义主件或色彩权重；不能冒充轮廓嵌合或最终审美达标。
- OA03：复用原始素材、现有白边宽度 1 与无阴影，验证预览/编辑/重开/高清导出；不用概念图做内置模板。
- OA04：1/3/6/9/12/15/16/30 数量、宽窄混合、无越界/交叠、编辑尺寸、原始顺序、确定性及不同输入产生不同布局；新增 XCTest。真实贴纸截图、耗时和视觉审批、原生 UI/全量/设备验收未完成。OA01–04 P/N，所有 VK 原有未闭环项保留。

### OA02 alpha checkpoint
Original media ImageIO oriented 128px thumbnail → 32×32 alpha sampling + luminance; no persisted crop. Full bitmap coordinates match existing layer aspect. Rotated occupied-cell conservative padded footprints share an 80-cell-wide quantized canvas; AABB is broad phase, sampled bit rows narrow phase, unknown/unrepresentable masks fall back to AABB. Alpha coverage moderates size; luminance-weighted mass scores balance. This is approximate, not full-resolution collision proof; no semantic category inference or local refinement yet. Added footprint tests, store preview/atomic apply/reopen/stale/undo, native UI smoke+screenshots. Full original run 47858440332 Linux passed; native queued at observation. New checkpoint requested without canceling original full. No visual/physical performance acceptance yet; OA02/03/04 remain P.
