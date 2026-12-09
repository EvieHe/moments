# Moments Art Studio · V5 + V6-C 产品冻结与交付契约

冻结日期 2026-12-09；用户确认 V6-C 彩铅 OK，要求先确认产品文档/参数/资产、再一次性完成实现、自测、CI。基线 ecae63ce8677b419c7fb68e7ef9c7fc3145d8df9，独立分支 feat/art-studio-v6-delivery；不得重复合入既有 iOS 专项或覆盖并行 Agent。继承 AGENTS.md、MASTER-ACCEPTANCE、STICKER-ART SA01–07、CI10 门禁和 F02/F04/F05/F06/F07/F11/A07/A14/Q。旧 v2 三画风及三色调保持可读、可恢复，旧输出和缓存不擅自改变。早期 90052f 的四个滤镜内核不是已确认视觉基线，不得代替下列算法。

## AV01 冻结视觉
|风格|锁定版本|用户验收标准|
|---|---|---|
|Minimal Line 简笔画|V5|少量可辨认结构，统一笔宽，圆头，少量自然断笔；保留眼睛、鼻、杯把等关键特征|
|Hand Draw Ink 手绘插画|V5|与简笔画共享线稿；填充近实色、减少摄影光影；墨线更深、与填充透明度分离|
|Colored Pencil 彩铅|V6-C natural|同一区域近似平行的直线，分区方向，长度与压力变化，天然笔间留白；不使用 V5 流线或 V6 A/B 规则排线；无独立黑描边|
|Watercolor 水彩|V5|无黑描边、颜料本色湿边和积色，保持关键五官结构，不增加锐利光影|
|Wax Crayon 蜡笔|V5|保留物体色相；粗笔触、少量笔间自然露纸，避免后期随机白点；边缘自然|
已认可的是两组实际 CPU 生成示例，不等同所有真实贴纸或 iOS 已验收；五官、真实 Vision 边缘和多类主体仍需验收。

## AV02 精确原型参数与来源
V5 工作画布 448×448；demo 预处理 subject longest edge=406（含手工遮罩与留边），纸 RGB 249/246/236，展示底 250/247/239。生产保持原长宽比/媒体位置，不把 demo 的方形留白作为存储几何。alpha>127 为分析 mask，内部距离≥5px alpha 完全一致，仅边缘内减弱，不外扩、不更改源；预览/HD 按 448 逻辑尺度归一。V5 palette k=10，V6-C k=14；最近有效像素补边、224 分析、mean shift 14/29/level1、bilateral 9/30/9；Lab L×0.82；kmeans seed73、30迭代/eps0.15/3次；labels median9、小区域<180px 合并 7px ring，palette 源 RGB median。tensor Gaussian gray2 / tensor5。原型依赖 NumPy、OpenCV、SciPy、scikit-image、Pillow，仅用于离线基准，不擅自引入 Python runtime。
- V5 line：erode13，bilateral9/32/7、Gaussian1.7和3；Canny 35/82、24/56；色度 Canny24/56；close3、skeleton trace、最短19、approx2.1；score length^0.60×strength^0.90，最多19条且长度 budget=1.65×sqrt(mask area)×2.8；补充 flattened edge 最长3条（Canny29/70、最短27、novelty≥.78）；dark landmark local sigma11，差24/gray<92、面积34–750、圆度>.40；外轮廓 approx2.6、resample1.5/sigma1.25。seed711，3×抗锯齿，固定笔宽2.65，wobble sigma3×.70，外线内移1.65；每45 samples 20%概率断2 samples；墨 RGB42/29/24。
- Ink：同一 line mask；HSV V=43+.78V+.36max(0,110-V)，S×.98；region sigma.65；fill .99 + coarse*.004 + fine*.002，pen .99+fine*.012 clamp .94–1。
- Water：HSV V=.94V+10，S×1.05；region sigma.7；64%区域 +36% bilateral11/28/7 Gaussian.75 结构；deposit exp(-dist/3.8)*.14 / sigma.9；wash clamp(.86+.036coarse+.014fine+deposit,.72,1)。无黑线。
- Crayon：seed93，双层流线，step3.1，length19–44，width3/4/5，密度 n/48 与0.54倍率；底色 .38+.018coarse，stroke opacity150–250，tooth .92+fine*.075 clamp .65–1；第二层颜料×.89；HSV V=.96V+3、S×1.08，无黑线。
- V6-C Pencil：seed981，grain sigma.48；paper+grain×1.05，tooth clamp(.88+.105grain,.52,1)；色彩62%区域+38% bilateral9/25/6 Gaussian1.0 细节，HSV V=.92V+5、S×1.10。每个颜色连通区域面积≥3；PCA elongation ratio>2.8 取长轴，否则 coherence² 加权双角方向（strength>.45，否则-.85rad）；面积>250方向相对-.82限制±.80。underpaint clamp(.38+.04grain,.25,.46)。两遍直线：每27/64px²抽一个起点，角度 jitter sigma .075/.14，第二遍+.12rad；长度15–45/10–32，3×绘制线宽4/5/6及3/4（约1.33–2与1–1.33px），opacity160–249，覆盖 .97/.85，pigment .96/.88；局部 detail accent clamp((Gaussian5−Gaussian1−12)/65,0,.45)×tooth，detail×.90，仅同色细节。边缘 distance+.75noise+.35 /2.2，noise sigma3，dist≥5 alpha保持。
- V5 paper/noise seed321；fine sigma.45/coarse16，paper+fine×1.2；simple/ink edge(dist+.55noise+.45)/1.6；water denominator2.7、wax2.2。源 alpha 不变；随机数生成器差异需要显式记录，不能声称 Swift 逐像素等价未经验证。

## AV03 资产清单（SHA256，不代表已上传到仓库）
原型/对照来自用户认可的对话附件，禁止用 AI 生图替代。当前实际本地文件已读取；下列文件名和校验值作为固定基线，后续将源码和合法测试 fixture 放入版本化参考目录。用户上传参考图仅作为私有视觉参考，不未经许可公开到仓库。demo coffee/chelsea 采用 scikit-image 样本和手工多边形遮罩（不是 Vision）。
- art_redraw_prototype_v5.py: 928db4d1b456a648d4cf5873405638027a572ade1fcf2123dd96d3e2ae8b8818
- art_pencil_v6.py（仅复用 axis_for_region）: 991f9d14af8dfad8dc4968a2b2631938f36bb7b80468a4774a367f07c95d5958
- art_pencil_v6_refined.py: a5220e1ca0a0854f9a82c1d51375be0449e11fc77bea1a650e1681541af9175e
- moments-art-v5/v5-all.png: 5669d9f60d7fe0fe3febfd236ef1d7eaeb3dc0cbc063749f8ce7f961a03875c0
- moments-pencil-v6/pencil-refined.png: 7844b05a2d2498c01fec1f6ac9ffc363d2ba6183aa45560121f962967f957b28
- 用户最新参考 image(20261209-032253).png: be437f1d0da96ced3e793f3c16833d1e6f5a43243a5b51498ad03b02f6c7be66

## AV04 统一产品体验与调色
现有 detail / library multi-select / canvas selection / Auto layout / vector & Atlas 复用同一 Art controls；不新开 demo。选择画风、真实预览、色调和自定义调色是同一组件，颜色能力与画风解耦；可对原始贴纸或不同既有画风批量仅调色，按实际底稿而非相同 root digest 去重，不能丢失各自画风。原三色调保留，新增 Natural、Cream Linen、Dusty Rose、Olive Mist、Blue Hour、Monochrome（候选命名及具体数值尚未用户审美验收，不冒称已批准）；brightness/contrast/saturation/temperature/tint/fade 六独立参数、重置、取消零写入。原图恢复与仅恢复色彩区分；不改几何、锁定、排序、原始照片、分类或已收藏引用。模板切换保留稳定选区和配方；最终 Apply 原子提交一次历史。缓存 key 包含输入 digest / recipe / 算法版本 / 尺寸 / 调色参数，预览480、saveEdge1600沿用现有上限；旧配方保持 v2 不变。备份/GC/Work 分享需保留 root 和调色底稿的引用语义，Work v1 仅传可见外观。

## AV05 实现及验收门禁
先完整编写、对照冻结参数、再整批提交一次代码；不把 Python 样例或早期滤镜伪装为原生实现。实现选型须对照 exact prototype：原生 Swift/CoreGraphics/Accelerate 或经许可证/包体/设备性能核验的 C++ OpenCV；不可引入远程服务。不同实现若不能 exact match 必须记录具体差异、实际生成同一 fixture 对照图供评审。保持旧9配方回归、真实双 SDK、全量 unit/UI、渲染取消、缓存、不同画风同源批量调色、原图恢复、备份/撤销、模板切换、边缘比例及高分辨率验收。扩展至少面包、花、衣服、手办、包、家具和真实 Vision cutout。无用户照片上传，原始数据不变；无失败或未运行用例标绿。CI 以 AGENTS CI10 full/repair-first 和 exact proof 为准，独立分支最终通过后才给集成负责人。设备真实操作及审美独立验收。

## 当前证据
产品文档已按实际 V5/V6-C 源码冻结；新分支尚未实现这些新算法或 UI；已存在的原始主线能力不能计作本专项完成。当前无 iOS 编译或本专项 CI 通过证据，不发布，不合主线。


## 2026-12-09 原型冻结与本地原生验证证据
- 参考目录 `art-studio-v6-reference/` 中三份 Python 源码已通过 Git blob 摘要与原附件逐字节核对：V5 ee30325843e5feb61e6e70d543677ab8631a8810，V6 axis e9cc719f32986d099692c9ca4486ce571b53d5ef，V6-C 55824c8982bee8ef8dd5846e420a43326cdb2373。仅为离线 reference，不进入 iOS App target。
- 在本地环境重新运行已确认参考：OpenCV 4.13.0、NumPy 2.3.5、SciPy 1.17.0、scikit-image 0.26.0、Pillow 12.3.0。Coffee/Cat ×5，10/10 与批准 PNG 解码 RGBA 完全一致。输出资产清单见 reference-manifest.json。素材是已有授权示例和手工遮罩；用户参考图未上传。
- 本地 Swift 原生候选实现 V5 四画风 + V6-C 彩铅（结构分析、色域、连通区、Canny/细化/路径、统一笔宽、分区直线排线、颜料积色、高清目标像素笔触、六参数独立调色）。实际 Linux Swift -O 通过五种 preview 的重复/差异、五种 1600×960 合成样本、1×1 半透明、24 参数和异常/取消检查；两个真实样本的原生完整入口五种画风 10/10 重复一致。视觉对照与 Python 非逐像素相等；Swift 随机数、mean shift、Lab/kmeans、抗锯齿等独立实现有差异，猫五官/边缘仍需真实设备及用户验收。1600×960 测试为合成图，不是实际真机性能；本地 HD 单次约0.69–0.82s，不外推 iPhone。
- 已编译的本地 Swift 源文件 Git blob 1351671a291344e0954387ba23d0bfd47c7794a9（ArtStudioNative.swift）和 f1ba2797ea378f5470335b64586ce6f3f65262d3（ArtStudioNativeCheck.swift）。本会话的可下载源码及离线恢复脚本保留确切字节；当前连接器未取得这些新生成文件的内容引用，不能声称已上传源文件。产品 Art 配方、UI、持久事务、模板、缓存及双 SDK/CI 尚未集成验证；为遵守一次完整代码提交要求，不提交半成品 App 修改或触发全量 CI。

## 2026-12-09 原生产品集成候选（更新前述阶段状态）
- 已验证的两个 Swift 文件按冻结 blob 原样进入 App 与 portable test target。接入五种新画风、独立 Color only 和六参数、可选色调、共享 detail/library/canvas/template 控件；旧 style/tone 默认与原 v2 cache key 保持不变；新配方使用 v6。调色使用实际 artwork base digest，保留 root 和未调色底稿，含恢复、引用清理、备份、Work 只导出可见外观、模板配方和单次提交路径。
- 添加 native renderer 回归、同源异画风批量调色/undo/backup/GC 回归与真实 UI 调色/重置/取消回归，原有测试继续保留。中英文新增文案为候选，尚未用户审美验收。
- Swift 独立内核本地通过，不等于完整 App SDK 编译。整批代码候选仅在独立分支触发 full CI；双 SDK、全量 unit/UI、实际 iPhone 取贴、其他真实主体、端侧性能及最终视觉仍待证据，不得标为已通过或发布。


### 2026-12-09 AV05 native compile repair
Full run 48226555244 @ cd26e4f: Linux passed; both unsigned iPhoneOS (148039589380) and simulator/test-bundle (148039589495) failed on the same two compiler type-check timeouts, ArtStudioNative.swift original lines 27 and 282. No native unit or UI executed. Split the two vector bilinear interpolations into explicitly typed Float weights and RGB/SIMD3 rows, preserving arithmetic order, parameters, seeds and source/alpha rules. Exact repaired Git blob 8c861f6f957605e63045f6095133649526cd2bb6: local Linux Swift 5 Debug -Onone typecheck passed; optimized full portable check passed five distinct deterministic previews, five 1600×960 synthetic HD renders (0.61–0.79 s kernel only), 1×1 translucency, 24 grade settings, invalid input and cancellation. No iOS or visual parity acceptance implied. Repair-first selected actual six Art UI tests plus all native units, then remaining exact complement per CI10. No test or gate removed. Device/aesthetic and full combined gate remain open.

## 2026-12-09 AV01–05 delivery audit and boundary repair

Source audit of 1bb0aef: AV01/02 five new media route to the frozen native strategies, old nine recipes still use the legacy algorithm/cache path; new styles default to Natural on transition from legacy/Color only. Native analysis/antialiasing/RNG differences from Python remain documented; source-level parameter trace is not aesthetic equivalence. AV03 three frozen Python files and manifest already versioned; reviewed sample images remain offline reference. AV04 single detail/library/canvas/template/Atlas/auto-layout share StickerArtRecipeControls; recipe cache includes algorithm/version, input digest, size, tone and adjustments; color-only targets actual retained artwork instead of merging by root, neutral restores that artwork, canvas Original restores root; selection, locks, positions and one-transaction save remain under existing store gates. Pending drag uses insert/inheritArt, reuse and reuseBatch inherit, template append inherits, GC and backup reference both artOriginal and artColorBase, Work v1 deliberately strips private recovery metadata. No service or permissions added; no downgrade guarantee for older readers.

Two actual audit issues: a single opaque pixel at (3,3) in 1600×960 can be entirely missed by bilinear analysis downsampling (all five styles threw invalid before repair). Seed analysis from the strongest valid original pixel ONLY if the logical mask loses all coverage; preserve original alpha if analysis missed coverage or stylized edge would erase the entire sticker. Normal drawing parameters remain unchanged. Separately, extracted batch import of bytes matching an existing collected artwork lost the art provenance on the new layer; reuse existing inheritArt in that transaction. New unit test exercises two different artwork bases sharing root, library-only grade, neutral restoration, batch reuse, pending placement, duplicate import, GC and backup after removing original/base collection entries.

Actual optimized local Swift test on repaired core blob 4d1f0e7ffd288600d9e1baa3ac9e9a9eca12586a and local expanded check (local blob 495c15af4edf7d10a03008da6f1e76235caeabe4; connector returned aa13926794bb7ef84e9c53915424b798eebae465 with matching visible test logic but unconfirmed byte identity): PASS five deterministic preview media, five 1600×960 HD renders (0.63–0.85 s kernel only), 1×1 translucent, 40 additional edge scenarios (opaque/translucent/disconnected/extreme aspect/sparse/thin), 24 grades, invalid input, cancellation, total 23.29s. Initial combined Debug typecheck/optimization command timed out; split test helper and optimized compile/run succeeded; no new Debug SDK claim. Native store test not locally executable. At audit time repair run 48229952984 @ 1bb0aef Linux and unsigned device SDK passed; simulator build reached repair-first priority UI/all units, no completed native test results yet. Exact latest SHA must rerun full required gates. Unchanged approved preview baselines must not be relabeled as newly verified until compared; physical Vision cutouts, bread/flower/clothes/toy/bag/furniture samples, 30 distinct HD device timing/memory, final aesthetic and Chinese copy approval remain open. No release or main merge.


### AV06 — 2026-12-09 real-device preview stall investigation
- User reproduced an indefinite spinner when selecting newly added V5/V6 styles from sticker detail. This is a P0 functional failure until verified on device.
- Added cancellation-state recovery in both single-sticker and library batch preview sheets: when the current preview task is canceled while its sheet remains visible, clear `busy` and expose the existing localized retry message. A superseded recipe task cannot overwrite the newer recipe's state.
- Added a real-photo preview timing regression across Minimal Line, Hand Draw Ink, Colored Pencil, Watercolor and Wax Crayon. It asserts a complete PNG and records each preview time; target is <15s per preview on the CI test device. Actual timing and visual equivalence remain pending native CI artifacts.
- An initial coarse-analysis speed experiment changed the frozen 224px/14px mean-shift/1-in-3 palette parameters; it was reverted before acceptance. AV02 parameters, visual reference and output fidelity remain unchanged. Any future optimization must preserve or explicitly re-baseline those approved parameters with before/after contact sheets and real-photo review.
- User-visible indefinite spinner is not considered fixed until the exact current SHA passes the five-style real-photo test and the user confirms on physical iPhone. Original media remains immutable; save/export path unchanged.
