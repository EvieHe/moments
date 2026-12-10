# Sticker Art — 本地艺术贴纸专项
基线 949a0ae；基于用户已认可的 Python V3 离线实验和高级色调要求。与 integration/ios-v1、贴纸收藏及矢量模板专项分支隔离。关联 F02/F04/F05/F06/F07/F11/A07/A14/Q。
## 产品及交互
- SA01 单贴纸：现有贴纸详情 studio 工具栏新增 Art，复用原预览、返回、收藏及分享；子面板展示真实输入渲染，不开实验室或全局入口。选择 Oil Pastel / Soft Crayon / Retro Gouache 和 Warm Bread / Quiet Diary / Forest Studio，等待本地预览；取消零写入，明确另存艺术贴纸，保留原图。选择项中英文统一；中文候选待产品审核。
- SA02 数据：首阶段复用现有内容寻址不可变 PNG、collectSticker 和原图来源、原分类；不得覆盖已有媒体或页面，不新增网络权限。派生原始贴纸 digest + style + tone + algorithmVersion 作为后续缓存键；缓存命中需校验文件。正式阶段需明确持久派生关联及 GC/备份/分享/迁移，避免原图被清理；不能把首阶段另存副本当完整变体系统。
- SA03 批量：贴纸分类现有滑动多选/批量操作新增艺术化，统一选风格色调，逐张有界处理、进度/取消，确认后原子提交；不复刻分类或选择系统。
- SA04 编辑：现有选中贴纸 Effect/Style inspector，实时预览、Apply 单一撤销事务、Original 恢复原贴纸；保持图层身份、位置、几何、描边、来源、导出。
- SA05 模板：在当前统一 Templates 选择/预览链路中选艺术风格，统一渲染后复用既有 planner 和独立图层，取消不污染库/页。Object Atlas 不另建布局系统；等待上游接口稳定后合入。
## 算法和色调
V3 Python 采用均值漂移/色板聚类/多尺度方向笔触及纸纹，原生首阶段以确定性 CPU 分层笔触、局部平滑色块、色调映射和程序化纸纹验证接口，不声称逐像素移植。后续补 LAB 色域、轮廓保留和水彩湿扩散，按真实照片与 V3 做同输入视觉对比。色调保留物件辨识度，降低过强饱和度、控制黑位/高光、克制暖色偏移；三主题不是统一棕色滤镜。完全本地，无模型、API、联网或额外 SDK。已有 Vision 取贴流程不变。
## 验收
SA01 真正详情入口、9 种风格色调组合、等待/错误/取消、另存、同分类、原图保留、正常拖放/导出；SA02 重复生成确定性、Alpha/孔洞、原始 digest 不变、备份重开、清理/迁移及失败事务；SA03 多选 1/6/30 张、失败和取消、无重复；SA04 应用/取消/撤销/重启/读编导一致；SA05 原色和艺术模板均可用、无丢贴。SA06 真实照片食物/花/宠物/衣物对照、三主题、设备耗时与内存、高清不糊、审美审核；预览和导出尺寸及性能证据独立。先做有界原生单贴闭环，再做其余生产功能。所有 SA 初始 N；源码、CI、视觉和真机区分，交付前全量 CI，保留既有所有验收条目。

## SA01 原生候选实现
- 现有详情工具栏 Art → 原生 sheet → 3×3 配方真实预览 → Save art sticker，使用 collectSticker 同源照片/分类/日期另存，不写原页面。后台确定性 CPU 渲染，480px 预览/最多1600px另存，无上采样承诺；采用局部颜色平均、RGB聚类色板、分层方向笔触与颗粒。不是 V3 的 LAB/mean shift 精确移植；审美与性能均待真实输入验收。取消预览与失败不提交；存储沿用既有 immutable transaction；重复配方缓存/派生关联、批量、编辑器实例恢复及模板联动尚未实现。新增九配方 alpha/确定性单测，尚未执行。SA01/02/06 P，SA03–05 N。中文候选：绘画、绘画风格、色调、油画棒、轻蜡笔、复古粉彩、暖焙、静谧日记、森林画室、保存绘画贴纸，待审核。

## P0 补充确认：画板全选 / 多选统一艺术化（SA07，2026-12-08）
用户明确要求模板内及编辑器内均可一键转换当前画板上的全部贴纸，最好支持多选。提升为正式交付 P0，不作为可选增强，不另建画板或入口。
- 未选中物件时：现有编辑器横滑 dock 提供 Art（绘画），默认作用范围 All stickers（全部贴纸）；选中单个贴纸时：现有上下文 Art，默认仅选中项；提供 Select stickers（选择贴纸）进入临时画板多选，可点选/取消、全选/取消全选、显示数量。多选态保持画布双指缩放/平移，不触发单物件拖动或修改，清晰退出并恢复原选择/工具上下文。首版不要求套索或画板滑选，避免与拖动冲突。
- 模板生成预览：同一 Art 面板，默认全部当前预览作品中的贴纸，支持改为多选指定贴纸；仅改变艺术外观，不重新执行布局算法，不移动/缩放/旋转、删减贴纸或改变文字、照片、装饰、纸材和层级。切换模板或重新排版时保留配方及稳定选择映射（重复素材按实例身份区分），无法映射的旧选择需明确重置，不静默扩大作用范围。既有手帐内容不应被追加模板预览误改。
- 作用范围：当前打开的手帐页完整逻辑画板（含滚动/缩放视口之外和同一作品的连续纸面区段），不是整个手帐本、分类或所有日记。模板预览的“全部”限本次生成的作品贴纸，编辑器的“全部”限当前页的可编辑贴纸；锁定图层保持锁定，默认跳过并提示数量。空选不可应用。
- 流程：选范围→选风格/色调（含 Original）→同一实际画面预览→Apply/Cancel。预览可反复切换，显示 N/M 进度，支持取消；同源配方复用渲染结果，不叠加前一绘画效果，不为每个重复实例重复渲染。配方以原贴纸为基准，保留真实原始 alpha。禁止把临时预览写入收藏或页面；正式应用全部成功后原子提交、一次撤销/重做，失败或取消保留原画板，不部分替换。使用原图恢复时保留图层 ID、几何与外观设置；不会强制在收藏库新增副本。预览/保存/导出/备份共享真实派生资产解析。
- 验收：模板预览和编辑器分别验证单选、非连续多选、全选、取消、恢复原图；1/6/20/30 张及同素材重复实例，页外/锁定/文字/照片/装饰不受影响；检查实例 ID、位置、角度、缩放、层级、原始媒体 digest、选区与布局均保持；错误注入、取消、重启、备份恢复、一次撤销/重做、高清导出、离线、内存及主线程响应。使用真实素材截图和设备实测，色调一致性需审美验收。SA07 N，SA04/05 原要求全部保留；在 SA07 闭环前不宣布艺术贴纸功能交付。

## SA07 快速验收候选（编辑器）
已有 Art 详情继续保留；现有编辑器 idle/贴纸上下文 dock Art 打开实际画板的复用预览，默认全选/单选，点击画板贴纸和下方实例缩略条可多选（遮挡可达），全选/取消全选、双向滚动及2倍预览按钮。三风格三色调/Original，后台按原始 cutout digest 去重渲染，预览仅内存，确认顺序渲染到临时文件、原子保存，一次 history；锁定/文字/照片/装饰不改。新增可选 layer.artOriginal，持久媒体引用纳入 GC、备份及校验，Work v1 仅发送已渲染外观（不发送艺术恢复源），新版本备份含恢复源，旧 reader 不保证支持。遗留无 aspect 图层冻结原有效比例。首轮快速检查失败为中文资源未同步候选 JSON，已同步并补审核表；不降低检查。新增 store 回归待执行。此候选非最终原地通用多选（暂在现有 Art sheet 的真实画板预览中操作）；模板专项合入后接统一模板预览，缓存/收藏批量/高清视觉和物理性能仍开放。SA07 P，SA04 P，SA05 N。原始 22efc93 双 SDK build 已成功，full UI/unit 未闭环。

## 验收候选回归修复
5b1b959 的 47981926066：Linux、模拟器及 unsigned device build 成功；ui-3 10/11，原有 testReuseStickerRotateAndRemoveCollectionWithoutDeletingPlacement 在 Place in center 后未出现 Placed sticker（line453），其他分片及 unit 当时仍执行。候选修复显式 center 直接走逻辑坐标提交，绕开 viewport/basis/continuous-drop 转换，选中新摆放实例；物理拖拽及点选仍保持原行为。增加 fresh frame 存在时语义提交单测、正常详情与画板 Art UI 回归（预览、全选、取消全选、应用、撤销、恢复）。根因未由日志证明，修复必须以新 checkpoint 验证；不减旧测试。SA04/07 P，未达到安装/交付验收。

## SA02/03/05 下一轮实现候选
- 现有收藏库多选操作栏 Art：真实选中素材预览、配方切换、顺序去重渲染、可取消、全部成功后一次保存。同分类/来源/原始 cutout 保留。单贴纸另存改用相同持久事务。StickerArtOrigin（原始 digest/配方/版本）为可选字段，纳入备份、清理及校验；入纸继承原始引用，Work v1 仍仅分享显示结果。重复相同配方不新增相同 digest 或移动既有变体；完整源图不叠加绘画。内存 NSCache 48MiB/64项 + 已收藏完整尺寸变体校验 digest 后跨重启复用；画板专用变体尚无持久配方索引。旧 reader 不支持新派生语义，禁止降级覆盖。
- 当前已有 Auto layout 的模板预览新增 Art，使用同一画板选择/绘画面板，默认全部可编辑贴纸；取消回排版预览，确认“应用排版与绘画”一次原子写入/撤销，保持当前预览布局；不提前合入并行 vector/object atlas 分支。新模板的生成预览适配、跨模板保留配方、原地通用多选仍待集成。新增 library 原始保留/去重/备份、布局和绘画事务单测待 CI。SA02/03/05/07 P，SA06 视觉性能待真机。
- 上一轮 5b1b959 原生 138/138 单测通过（含九配方与 CanvasArt），其余全量 UI 分片成功但 ui-3 有已记录的失败。cdc6064 checkpoint 双 SDK/Linux、ui-1 已过，其余待结果；此次新 full 不取消 checkpoint。

## SA07 原地画板多选候选
- 当前编辑器右上角 Select stickers 与选中贴纸/空白 dock 的 Select 进入临时选区；画板按实例点击切换，保留空白点击与滚动/缩放时选择；暂停物件变换，忽略非贴纸/锁定；底部全选/取消全选、缩略条覆盖重叠/屏外实例、Art 和取消。取消恢复进入前单选，Art 子面板取消保留多选，成功应用退出选择；跨页/退出编辑清理。首阶段仅开放艺术化批量操作，不提供尚未实现的通用复制/删除。新增真实编辑路径 UI 测试待 CI，未完成物理双指验收。a44e425 双 SDK 编译错误为 if let failure 变量遮蔽，135224a 已改 self.failure；旧 center 回归仍未闭环。现有 Auto layout 已接入，新 vector/object atlas 分支仍隔离。

## 2026-12-08 e333474 全量反馈
47988291276：Linux、两 SDK 编译、141/141 原生单测、ui-0/2 通过；ui-1 多选取消失败（Cancel 多个同名 AX 匹配，进入选区、全选/取消全选、缩略选取及 Art scope 已执行），ui-3 原收藏中央放置仍失败。修复：Art sheet 独立 canvas-art-cancel 标识，精确定位 UI 测试且保留原取消恢复断言；显式放置独立固定全宽按钮，不走横向 scroll legacy dock；已有媒体同步复用 pending sidecar + manifest 的既有事务，不再等待无必要的 Task，失败保持可重试路径，新 cutout 仍后台编码。中央放置测试保持五秒可见贴纸断言，额外验证命中并在失败输出 AX tree 与截图。中央放置根因尚未由真机证据确认，本修复为待 CI 候选；不降低任何验收。


## SA02 持久渲染缓存增量候选
在原有内存缓存和收藏派生复用基础上，增加按原始摘要、算法版本、配方和尺寸隔离的本地可丢弃高清缓存（独立目录、排除备份、原子写入、内容摘要与图片源验证、损坏回退、64 MiB/48 项 LRU 上限）。画板与收藏共享渲染路径；不新增 manifest 引用、不改变媒体清理或备份格式、不保存预览。新增缓存跨实例读取、版本隔离、损坏与条目上限单测。源码候选，待 native 单测/full CI；真实批量耗时及设备内存仍未验证。上游模板/Atlas 仍在独立分支，不在本次持久缓存修改中强行合入。


## SA02 全量软件证据及 SA05/07 模板配方增量
c5872c4 / 47996467093 全量 CI success，双 SDK、142/142 unit（含持久缓存）及四个 UI 分片、verified simulator gate 均通过。新候选将当前 Auto layout 的 Art 改为临时配置：Apply 子面板只返回选区/配方及预览位图，切换现有模板保持稳定图层 ID、配方与预览；最终 Apply 才统一高清渲染及原子保存/单次撤销。允许高清渲染中取消（同步原子提交不可中断）；限定 Art scope 的可复用请求接口为追加型模板适配准备，尚未合入矢量模板/Object Atlas。新增 scope/布局保持单测及模板切换 UI 回归待全量执行。真实素材对照与设备验收仍开放。


## SA05/07 主线合入与矢量模板 / Atlas 连接候选
ce22ba5 / 48000198437 full CI success. 合入已通过完整集成门禁的主线 bea2c61，保留双方测试及矢量裁剪/布局和独立媒体路径。统一 Art 面板通过允许的实例 ID 限制为本次追加贴纸，原页面前缀不参与。每次模板请求生成稳定的实例 ID；更换矢量模板或 Atlas 排版保留配方、选区及实际预览位图。最终 Apply 才执行有界高清渲染，现有模板事务同时保存追加图层与派生媒体并记录一次撤销；已有艺术收藏的原始摘要传入实例。新增矢量/Atlas 跨模板 scope、错误回滚、布局不变、备份与撤销单测及真实入口 UI 回归。合入后原生及视觉仍待验证。沿用主线逻辑 center 参数、保留双方测试和全部 CI 门禁，未变更主分支或其他 Agent 分支。


## SA06 native real-photo evidence / integrated repair
ac224b6 / 48014421375: dual SDK and Linux passed, UI-2 passed; UI-1 executed 16 with 2 failures. Auto Layout art after cancel/reopen reached final Apply but XCTest AX IPC timed out before event synthesis; not established as an app save bug. Paper multi-select failed at Choose from stickers because old test skipped the integrated create menu; both Art editor-entry tests now use the existing verified tapWriteToday helper, retaining all assertions. Auto Layout final Apply now waits for child sheet dismissal and actual hittability; retains real tap/undo, no retries or bypass. Added visible render progress. Repair-first must verify failed and adjacent Art paths, then exact remaining full suite. Add CC0 coffee/pet real full-photo test resources only, actual Swift renderer generates 9 combinations for both plus contact sheets, source-resolution images and measured warm 1/6/30 repeated-input timing attachments. No real Vision cutout, high-res or distinct 30-input/device performance claim; flower/clothing and visual review remain open. Evidence is not produced until native run completes. No algorithm changes made without real output inspection.


## SA02/03/06/07 consolidated preflight (2026-12-08)
- ebd6562 / 48018112587: both SDKs/Linux passed; 169/169 native units, 5/5 priority UI exact proof, three complement shards passed; remaining ui-2 13/14, CalendarMonthAndTabContext physical swipe did not change month before the AX wait expired. Previous Art failures and photo-reader case now passed. Full gate not green. Real full-photo native test passed: coffee/cat nine combinations, cold preview 3.056–6.232s, source resolution 3.836–5.650s, warm repeated 30 (2 unique) 0.016s. Do not generalize to physical device or 30 distinct HD cutouts.
- Candidate retains algorithm version/grade/pigment/alpha/random order. Precompute straight-color samples and coordinate maps; conservative rotated elliptical row bounds with original exact Float d predicate. Local Linux Swift 6 compiled -O: 1600 randomized stroke cases, exact accepted pixel order, 19,929,776/39,019,952 candidates (51.08%). This is mathematical-kernel proof, not end-to-end runtime or native pixel parity. Portable regression added to ci-fast. Source-digest checking and reads off the main actor even with collected variant; single detail now shares verified persistent cache with canvas/template/library; warm memory hit can populate a new cache directory. All three durable art transactions share complete PNG, size and collision validation; never overwrite corrupt digest-named immutable data. Progressive canvas preview retains atomic apply gate. New native tests: corrupt source/destination rollback; 30 distinct real-photo crops; 1600x960 synthetic masked photo alpha, dimensions and cache re-open/cancel; public-fixture contact sheet log and full attachments. Actual high-res photography, Vision cutout, flower/clothing, aesthetic and device memory still open.
- Latest main 3ed1e4b device-build fixes integrated with two expression simplifications; retain existing sharing placement/style/export and Work callbacks because actual integrated modal/Artwork signatures support them and the prior unsigned SDK build passed. Main deleted those arguments, which would regress verified sharing or fail the integrated initializer. Resolve on art branch only. Calendar regression now starts the real horizontal drag on a verified central date, matching existing passing swipe test; no month mutation injection, no retries, keep month-change and three navigation roundtrips, attach AX and screenshot on failure. Cause of prior intermittent failure not established until native rerun.
- Pre-push review: staged Git tree before moving ref, examined changed paths, retained test inventory and existing feature APIs. Linux container cannot access GitHub network or UIKit/Xcode; actual iOS type check, full XCTest, visual artifact review and real-device checks remain on hosted CI/device. No claim of local native verification. Whole candidate submitted once with repair-first exact priority/remaining full gate; do not merge before success.

## Actual local preflight, before any new CI push
- The paint core (including grade, LAB clustering, underpainting, deterministic strokes and alpha) is extracted to StickerArtKernel.swift, called by the existing ImageIO renderer without altering recipe/version, PNG path, or preview/save sizes. Linux locally compiled the exact Git blob (4a3a563f4703299105a725525f9fe0b77e938b79), with the exact StrokeBounds blob 85018965596ac06ec9f4e551f59d7c4faacb0085. Compiler exposed complex palette seed type inference; split the unchanged integer expression into explicit sampleCount/position before pushing.
- Local optimized Swift run with identical premultiplied input raster and reference implementation of pre-optimization inner loops: all 49 raster comparisons exact (coffee/cat 18 recipes, 30 distinct photo crops, masked 1600×960 stress), all alpha exact, 2.7102s -> 1.4729s total (45.65% reduction, Linux -O kernel ONLY). Added flower (CC BY 2.0) and public-domain spacesuit fabric crop: 18 further exact outputs, 1.7095s -> 1.0144s total; 67 raster matches in all. Actual Swift output contact sheets reviewed locally: oil pastel visible brush regions, soft crayon grain, gouache coarser palette; cat fine fur becomes softer by design, subtle tone variation. No aesthetic equivalence to V3 or real-device performance claim. Linux decoding/resampling via Pillow; actual iOS ImageIO path independently tested in native CI. Native photo fixture test now includes four licensed subjects, actual source-resolution attachments and logs. No user photos, network dependency, or extra production assets.
- Local executable portable contracts: exact accepted stroke order for 1600 randomized cases, nine distinct/deterministic alpha-preserving full painting recipes, premultiplied bounds, empty/invalid input rejection, cancellation and 1600×960 analysis dimensions. Both new kernel and regression script verified against staged Git blob. Fast suite runs the same contracts. Native tests added for HD synthetic masked input, 30 unique smaller crops, cache and corrupt-source rollback. Everyday outfit, true Vision cutout/native image decoder comparison and physical performance/memory plus visual signoff still open. Do not label a crop as a genuine segmented sticker or the resampled HD test as an original HD photo.


## 3836f6f native compile repair
48030551654 Linux passed; both SDK builds failed at StickerArtRenderer.swift:178 (`==.statusComplete` parsed as postfix operator). Corrected explicit whitespace and type comparison parentheses; scanned new/changed Art source/tests for same operator/member syntax, no additional unspaced enum comparison found. Local Swift compiled and executed equivalent enum/status/type guard contract (3 checks); native ImageIO typing still requires SDK validation. No algorithm, tests, or acceptance gates changed. Repair-first retains original eight priority methods and exact remaining UI/full units.


## Integrated delivery candidate — user authorized merge
0974856 / 48032944932 completed success: Linux, device and simulator, all native units and UI, full verified simulator gate. Active main advanced six commits to 90f3e2f after the tested Art SHA; merge into Art first, not overwrite main. Art HEAD concurrently advanced to a9a70bd with one change removing placement/appearance arguments in card export. Preserve that commit as a parent but explicitly restore the exact 0974856 share export blob: both supported arguments exist in StickerShareArtwork and are needed for matching configured appearance/placement; the verified dual SDK/full gate used them. Main restored required sharing callbacks; preserve them and new Art callbacks, camera-first global + / actual photo picker, latest object drag session with history, M17/M18 paper-first reveal and density focal point, latest motion scalar fix. Explicitly block stale body drag callbacks during Art multi-selection. Merge all compatible changes and both ledgers. 536 English/Chinese/catalog entries matched exactly; 187 vector SVGs intact; no files lost; store suite 84 methods, navigation suite 65 methods (main's obsolete create-menu test replaced with sticker tab regression and new camera picker tests). Motion and density tests retained. This is source-level three-way merge verification; native combination not yet tested. Repair-first on combined SHA prioritizes global capture, selected drag, pinch and Art multi-select/template interactions, then exact complement. User authorized final merge to feat/moments-personal once combined full gate is green; do not merge stale or unverified source. Physical device and subjective visual acceptance remain separate; no release.


## Integrated picker repair
 ec1f9c3 / 48043654560: Linux and both SDK builds passed; priority exact inventory 183, 182 passed, one failed at testGlobalCapturePickerSelectionUsesExistingTodayJournal line 87 (matching AX node exists but is not hittable). No evidence of a failed media import because tap was never attempted. Candidate waits for a genuinely hittable matching photo tile rather than immediately asserting on the first arbitrary matching node; still taps real system picker and confirms Add, preview, counts and cold restart. Adds screenshot and AX hierarchy on timeout. Hypothesis is remote AX readiness/duplicate node, not established until native rerun. No production change or test removal; native gate pending.


## Remote picker frame repair
5a18882 / 48053546934 cancelled overall after priority assertion failure (182/183); Linux and both SDK builds passed. AX dump proves seeded photo exists as first Image in photosView_content_scroll_view, frame (0,343,129.9,130), with aggregate grid label and no hittable matching node. Scope to individual grid images, validate finite visible center, use real screen tap at that center when AX activation unavailable, require enabled confirmation before tapping. All import/preservation/restart assertions unchanged. No production change; native validation pending. Cancellation does not justify infrastructure rerun because actual assertion failed.


### AV01–05 Art Studio V5 + V6-C 冻结
[ART-STUDIO-V6.md](ART-STUDIO-V6.md) 固定用户已确认五种风格、参数与原型源码、golden SHA256。10/10 离线参考 RGBA 复现；本地 Swift portable 全五画风及高清合成样本验证通过，但尚未提交 App 代码、未执行原生双 SDK/CI/设备验收，不关闭既有 SA01–07 门禁。独立分支，主线不变。
