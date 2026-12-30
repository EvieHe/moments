# Moments · 录屏体验问题回归台账（2026-12-16）

## 基线与证据边界

- 原始记录：用户文件库《Moments-20261215-录屏问题清单.md》，5 段录屏、9:53、19 个问题（原审查时曾核对口述与画面）；本次仅重新阅读该完整记录，未能重新获取 MP4，不能宣称新一轮观看录屏或新包体验。
- 补入后续用户反馈 X01：多页面上下白条/背景截断。
- 核查源：integration/ios-v1 9c79e8a0f1c8748b127c01be7c7ab7a85711c217；候选 feat/experience-system-rebuild 29ba079e5b214b74bfc99d9e6251e1e8baf6aa26；参考 UNIFIED-EXPERIENCE-R1、UX-REPAIR-TRACKER、P1–P3、S0–S2。早期台账不是最新验收结论。
- 状态定义：PASS=实际验收通过；PARTIAL=相关实现或保护已存在/增强，原问题未闭环；MISSING=最新候选仍保留原问题的实现或无针对修复证据；DEFERRED=用户明确暂缓或角位尚需确认。全部 20 项：PASS 0、PARTIAL 8、MISSING 11、DEFERRED 1；这是源代码核查结论，不是宣称 19 个问题仍全部在真机出现。已实施的性能工作不重复开发。

## 原始录屏问题逐项核查

| ID | 状态 | 当前候选证据 / 缺口 | 下轮验收 |
|---|---|---|---|
| C01 | PARTIAL | PersonalRoot 8032–8065/8254–8335：裁剪局部样本、有限值/尺寸/版本校验及提交恢复；未获崩溃栈，不能判定原闪退根因或修复。 | winter wish 原始路径、连续四边四角/越界/反向/取消、保存重开与撤销导出 |
| D01 | MISSING | DailyHomeRibbon 124–145, 462–464, 510–541 仍整排居中，短列表无可用滚动量；PersonalRoot 3182 仍以代表图或首项定位，跨日可选首尾。独立数值复现首张不能居中 20/20。旧 testCenteredPlatformLeavesSymmetricSpaceForShortDays 固化旧目标。 | 0/1/2/3/10 张，最新居中、首尾可居中、连续跨日，代表图独立 |
| D02 | MISSING | PersonalRoot 3160–3190 日期 tap 仅改变日和焦点；2743 openDailyCollection 仍由贴纸路径进入。 | 有记录日期一次进入集合；具体贴纸定位；空日/拖放/返回不变 |
| D03 | MISSING | 日历可用手帐缩略图回退（PersonalRoot 3190+），贴纸条只读 dailyRecords；PersonalStore 2866–2930, 3122+, 3190+ 建页和收藏未普遍记录 daily；直接记录能力已存在。原录屏查看 12/2 而非今天，不能断定原数据丢失。 | 成功新提取按目标日期记录、复用去重、普通照片/装饰不入列、旧日补记/取消/重启 |
| E01 | MISSING | JournalNewPageImportFlow 955–996 仍 91pt adaptive grid、102pt scroll cap。S2 解码非 UI 修复。fix/ios-creation-continuity 另有单入口/大字布局方案与测试，未合入且最后 CI 未全绿。 | 英/中文 1/多入口、小屏/大字、不拆词、所有操作可见 |
| E02 | MISSING | PersonalRoot 6320+ 普通 body drag 仍改变对象位置；8002 beginEditorCrop 默认 keepingFrame=false。已有显式 Reframe 不等于模板槽位默认框内拖/捏。 | 固定槽默认取景，框/文字/装饰不动，替换保留框；自由/已应用布局保持可编辑 |
| E03 | PARTIAL | 6528–6560 EditorObjectDragHandles 跟随 body drag，S2 affine 和对象信号；旋转/缩放/热区连续性待真实操作。 | 照片/选框/四角/命中区域共享当前几何，全过程一致 |
| E04 | PARTIAL | 6560+ 裁剪角仍 tap；8254+ 32pt 边缘热区不变；局部 crop 优化不等于可直接拖角或热区改进。 | C01 先通过，拖角首段生效、对边稳定、面板不抢手势 |
| E05 | PARTIAL | 6320+ prepared guides 和进入线时 selectionChanged；原平移反馈保留，角点缩放/裁剪与视觉边缘尚无同等证据。 | 单次吸附轻触、迟滞、反向、不连续振动 |
| B01 | PARTIAL | R1 已做可逆 shelf/reader flight、P1–P3 缓存隔离；PersonalRoot 1165/3082 仍存在 5/8 圆角差异，交接/邻页像素待验收。 | 同一封面、半途反向、取消、连续 20 次、邻页不串换 |
| B02 | MISSING | JournalPaperPreview 395–404 radius = 8*(1-q)/minScale，末帧仍归零；未实现原反馈轻圆角常驻。 | 翻页卡→大图→原路回，末帧轮廓一致、保持比例 |
| B03 | PARTIAL | NotebookBrowseMotion 122 普通照片权重仍 0.26、NotebookAuthoredArrival 100–101 默认照片 2pt/0.6%；R1 共享时间和 P1 960px/解码连续性已有。 | 自由照片惯性可见但克制、模板框稳定、自设动效跨态同相位、不重新播放 |
| B04 | PARTIAL | P1–P3/S2 已优化根更新、图片调度、预渲染、存储和动态素材；用户此前主观反馈卡顿改善；未采集本候选帧率、hitch、首帧或长时内存。 | 同设备 50 页/20 次开合、独立测首页纵滚与横翻，P95 首反馈<=100ms，hitch<5ms/s |
| B05 | MISSING | PersonalRoot 2749 详情 paper:ivory；1071 editing=false 才共享 reader environment，1208/4453 编辑器使用 workspace。 | 纸外空间柔和承接主题、对比足够，纸色、模板、导出独立 |
| V01 | MISSING | PersonalRoot 2848 仍旧 Notebooks 字体/层级，未见针对标题体系的后续修订。 | 统一页面/分区/书名/页数层级，不增加说明 |
| V02 | MISSING | PersonalRoot 2885+ 书名仍位于自动封面；HomeAppearance 214 自定义封面仍叠名。 | 名称与页数移到封面下方，封面保留完整图像、长名/空本/开合 |
| V03 | MISSING | 底栏既有胶囊，分类/选图尚未做统一的材质和选中态动效。 | 一套选中、按压、玻璃材质/实色降级规范；不增加控制 |
| V04 | MISSING | PersonalRoot 7758–7761 明确将 More 提前为 Release smoke 可见性，仍在 Crop/Replace 之前。 | 常用操作优先、More 末尾可滚到，保留所有高级能力；改验收路径而非删测试 |
| V05 | DEFERRED | 6558+ 当前左上 crop/右上 rotate/左下 More/右下 resize；原口述角位需确认，用户说右下先不优化。 | 不擅改右下快捷项；必要时合并进实时控点整体设计 |
| X01 | PARTIAL | 根背景已有 ignoresSafeArea（1199–1209、4453），不同页面内层仍可有不透明纸外背景和保留边距；不能仅凭修饰器宣称白条消失。 | 首页/贴纸列表/当日集合/书架/查看/编辑/分享，静态、滚动、转场、键盘、横竖安全区 |

## 本轮真实验证与原生阻塞

Linux Swift 6.2.1；直接 Git clone 不可用（DNS），从 GitHub connector 读取固定源并在本地编译便携代码。
- 生产 JournalDecodeTicket.swift blob 2400b0d185904220f50d1f7e495edd2eab6c74aa、测试 blob 62d3ecaff97ddab872a49204a0d7351c6ea3bc82：git hash-object 核对一致，重新运行 PASS 5,500 assertions / 1,500 admission cases。
- 生产 JournalPageEditLog.swift blob 84885198e6524a421c5534a55223094c1101aa84、测试 blob c74a880a61f18a4b8783cc0f3beab9caa64bde55：两者 git hash-object 一致，重新运行 PASS 6,009 checks，2,000 实际原子写入与恢复（简化数据模型，不含完整 Store/UI）。
- 从 EditorV3Geometry.swift 抽取实际 resizeCrop、PhotoCrop.valid/resized 及常量，在 Linux 运行 24,200 组合 / 92,700 assertions（8 手柄、5×5 源/显示窗、11×11 位移，含极端值、NaN/Infinity），均通过有限边界和不动边检查；不是完整 iOS app，不能证明 C01 闪退解决。
- 从 DailyHomeRibbon.swift 抽取 cellWidth/contentWidth/centeredInset，使用 5 屏宽×4 密度、gap=10、两对象，20/20 首对象无法到中心。明确 D01 几何需求与实现冲突，不是 UI 实机截图。
- 专项分支 GitHub Actions 无运行记录。主分支 49592753147 success 仅诊断任务成功，native/test/Release 全跳过；49592734472 failure 的 unsigned arm64 build 成功，但 native build 取消、测试跳过。不得借主分支证据为专项候选背书。
- 原生用例已有：testV3PhotoShapeInspectorAndOnPaperCrop、testDirectCropGeometryClampsAndKeepsOppositeCorner、testReaderPageTurnsReturnToExactPageAndCancelShortDrag、testTwentyCoverOpenReturnCyclesKeepSameEditableJournalAndAnchor、testReaderEditorWorkspaceKeepsSamePaperAndNoChromeSeam、testDailyRibbonThirtyRecordsPinchAndSettings、testSelectedCalendarDayShowsFivePhotosBelowCalendar、testNavigationAnchorUsesCompactJournalWithoutContentInvalidation、testLayerSignalsOnlyNotifyAffectedArtworkAndResetAcrossDays、testRigidPresentationMatrixUsesPivotAndThenTranslation、testVisibleThumbnailPromotesQueuedPrefetchWithoutSecondDecode、testPerformanceDensePagerAndReader 等。源码存在≠通过；需补充原始失败路径与视觉验收。
- 本环境无 Xcode/Simulator/真机；工作流未允许该分支 push、connector 没有 dispatch，未修改 workflow、未触发发布、未篡改产品代码。全量功能回归、 native gestures、真机视觉、设备性能指标仍未执行。不能给出新的 iOS PASS 数或帧率。

## 下一步：按可感知体验交付而非等 S3

1. 创作稳定性：C01、E02–E05、E01、V04（V05 保持用户暂缓约束）。先找崩溃证据、原生回归；固定槽取景与自由对象正交；照片、控点和命中共享几何；模板/裁剪/撤销/导出全部验证。基础缺陷不交给用户逐个发现。
2. 每日记录闭环：D01–D03。统一记录归属和来源，保留代表图独立性；先修短列表居中，明确旧日补记、去重、保存/取消，再做点击路径与恢复。
3. 空间与浏览：B01–B05、V01–V03、X01。统一纸外背景/安全区、圆角/转场终点、封面标题、相位与媒体生命周期、真实截图/视频验收。首页留白和默认主题遵循最新 R7，不改纸面导出。
4. S3 仅按这些场景实际瓶颈做针对性合成/播放/内存优化；不将全量 Metal/CALayer 迁移作为 UX 前置。B0=11712a98；当前代码候选=29ba079e。保留性能工作、优先完成原生安全门禁、再提供可体验 TestFlight；按既有交付规则协调 Dot，不以 Linux 算法验证代替 App 回归。

交付须显式列出实际通过/失败/未执行、前后用户路径、是否增加步骤/控件/文案、视觉与动效改动、功能回归以及需用户判断的审美点。此台账仅是核查文档，不代表批准新产品决策或已经修复以上缺口。
