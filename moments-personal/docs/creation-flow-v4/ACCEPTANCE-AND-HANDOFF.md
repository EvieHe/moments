# V4 创作路径 · 原生候选与独立审查台账

> 2026-12-16 更新：下文为 a6922ae 历史候选及原始验收索引。独立审查已提交，整改后最新候选与实际证据见 [FINAL-VALIDATION-LEDGER.md](FINAL-VALIDATION-LEDGER.md)。最新结论仍 NO-GO；历史状态不能替代当前验证。

## 0. 基线、范围、证据规则
- 冻结设计：[28928c7](https://github.com/EvieHe/moments/tree/28928c7568a9b68afc836e02158ac4cab2bd0185/design-tools/two-step-creation)，以 PRODUCT_SPEC、INDEPENDENT_REVIEW、FEATURE_MAPPING、STATE_MATRIX、UI_CHANGE_SCOPE、ACCEPTANCE 为规范；本次用户已确认设计。
- 主开发起点：[961bcff](https://github.com/EvieHe/moments/commit/961bcffca60478a076a3948be2eae968cbb6221e)；原生候选：[a6922ae](https://github.com/EvieHe/moments/commit/a6922ae4a89ff626550c9639e827bbb8995bb749)。此文档后续独立提交不改变候选 Swift/测试 SHA。
- 本轮无合并、无 TestFlight 发布。CI 仅在现有 moments-personal.yml push 白名单加入 feat/creation-flow-v4；没有新增 workflow、改签名、发布门禁、降低断言或转用 HTML。
- 状态严格区分：**已接入** = 源码路径已接通，未证明通过；**待验证** = 需要实际 XCTest/UI/真机操作；**缺证** = 尚无针对性动态证据；失败与未执行不算通过。本文创建时 A01–A25 原生验收通过 0/25，M01–M16 实际回归通过 0/16，独立审查未执行。不能将候选代码覆盖率算作验收通过率。

## 1. 实现路径与产品影响
|路径|原生 AS-IS → V4 TO-BE|实现位置|
|---|---|---|
|全局 + / 本内 +|重复新建菜单 → 原抽屉四快捷入口、模板默认 Tab / 贴纸 Tab；本内默认当前本|JournalNewPageImportFlow.creationCenter; PersonalRoot.beginCreation|
|模板优先|模板库→原预览→选材→二次应用 → 预览→直接用或填充并使用，空模板仍临时草稿|creationTemplateCard/templatePreview/finishTemplateFill; beginCreationDraft|
|素材优先|相册/拍摄/贴纸→用途直接创建 → 同一会话切换来源→实际布局/模板/自由明确选款|prepareStyles/stylePage/styleSubmission; JournalDirectLayoutLibrary|
|制作贴纸|原主体预览/动态追踪/收藏保留；提取并创作后明确选款才写页及新提取记录；独立收藏暂存并恢复原选择|confirmSubjects, SuspendedMakerSelection, resumeMaker, submitCreation|
|每日|详情原生成操作→先选本→默认版式 → 当日/明确所选记录→款式，目标控制仍可达|beginDailyWork, creationDailyLayers|
|月历|首页无预填快捷生成 → 仅月份标题右侧导出图标→当月真实模板→成页；空月使用或手填|beginMonthCreation, JournalCreationMonth, creationTemplateSlotPlan|
|专用入口|原 .date/.collection/.dailyRecord、透明导入、编辑器及库管理原路径不替换；库中复用已选进入统一款式|creationMenu, creationActions, 原 store/编辑器|
|已有页/新本|明确目标及追加；空白只打开原页；空模板进入原编辑器预览确认；新本随页草稿或媒体事务|commitCreation, stageStudio, seededNotebook, appendCreationMedia|

减少的操作：全局中间“新建手帐”、本内重复入口、模板填充后的额外应用确认；素材优先增加唯一必要的显式款式选择（不是自动应用）。月历有记录时两次用户动作；相册/系统权限、选择和必要目标不是伪装成两步。首页/阅读器/背景/底部 Tab/编辑器没有视觉重构，UI 改动限 U01–U07，实际截图尚待验收。使用原布局库/模板 art、原 Store 和编辑器预览，不创建新资产持久化路径。无照片库、无首页每日快捷按钮。

## 2. R01–R10 代码审查索引
|ID|候选实现|独立审查重点|
|---|---|---|
|R01|PersonalRoot.commitCreation: 空白/空模板 beginCreationDraft；已有空白仅打开；已有页空模板 receipt→stageStudio 原编辑器预览|Done/退出、既有模板页、不留空本、失败重试|
|R02|JournalCreationSubmission.layoutChoice/dailyRecords/month；Store createImportedPage/appendCreationMedia 单次事务；JournalCreationTemplateSlotPlan|显式 recipe ID、预览与提交几何、非默认款|
|R03|styleFromSubjects+prepared 原结果；原 recordNewPageExtractions/registerCreationStickers 事务|alsoCollect、重复素材、动态/静态、取消选款零写|
|R04|JournalCreationMonth 冻结 year/month/timeZoneID；homeCalendarDailyMark 快照；日期 slot plan|缺日不压缩、旧模板不补空日期、代表不回写、空月手动填槽|
|R05|creationDailyLayers 以 record UUID 解析源/保留资产；DailyPlacementEvent 与独立图层|同一 asset 不同记录、删除和艺术化显示版本、追加|
|R06|Store 原图/混合新页12、纯贴纸30、模板最多100、追加原上限；原 template fill 真实槽容量；已合法选入溢出保留|容量边界、真实 recipe/几何、媒体预算、不可用版式|
|R07|JournalCreationSelectionOrder、subjectPermutation、源 ordinal；picker epoch、token、独立制作贴纸暂存|切源/取消/失败中间重试/后台/相册回调、真实选择顺序|
|R08|creationRef 当前本或 Diary；page+baseline/UUID校验、Store 目标有效性、失败保留选择|新本/归档/删除/并发改页、恢复后不偷换|
|R09|browseMonthHeader 仅 !target && !weekView 新 44pt sibling|窄屏、辅助字号、VoiceOver、搜索/Today/设置及目标选择界面|
|R10|v4Center/v4Work 区分，专用 .date/.collection/.dailyRecord 保留，透明导入原 action 保留|旧专用真实路径、相机、编辑器、每日记录确认|

## 3. A01–A25 验收台账
以下每行原生结果均为 **待执行**。证据列是候选中已存在或新增的可运行原生测试及必须补做的检查，不是测试通过记录。测试文件缩写 JI = Tests/JournalImportExperienceTests.swift，PN = UITests/PersonalNavigationTests.swift；PS = Tests/PersonalStoreTests.swift。

|ID|目标及实际核查路径|源码/测试证据（尚未运行）|
|---|---|---|
|A01|有月记录首页导出→预填实际月历→直接生成，日期空白和代表不变|PN testV4MonthExportWithRecordedStickerCreatesPageInTwoActions；JI testV4MonthSlotsKeepMissingDaysAndDailyRecordIdentity|
|A02|切换空月、留空草稿及手动填充，不偷其他月记录|PN testV4EmptyMonthExportCancelAndDraftDoNotCreatePage；还需操作空月手填和换月|
|A03|每日详情生成→全部/明确选中→款式→成页|PN testDailyGenerateInNotebookPreservesDiaryAndCancelDoesNotCreatePage；JI testV4DailyRecordReuseKeepsRecordIdentityAndDoesNotWriteNewDailyRecords；多选 UI 待验|
|A04|+→模板→直接使用，真实空槽、Done 保存|JI testCreationDraftDoesNotAllocatePageBeforeEditOrDone；PN testCustomNotebookCreatePageBrowseAndReopen；空模板 Done 待测|
|A05|模板优先混合选材、单次确认、顺序|PN testTemplatePhotoPreviewOpensPopulatedEditor；JI testV4FreeAndCollageCommitRespectMixedMediaPermutation；真实跨 Tab 混合待测|
|A06|实际相册→多图→指定原生布局，容量与几何|JI testV4ExplicitLayoutChoiceIsCommittedOnceAndInvalidChoiceDoesNotWrite；PN 真实多图布局点选待测|
|A07|相册→自由，无布局组/模板组|PN testGlobalCapturePickerSelectionUsesExistingTodayJournal；JI testFreeCreationAndTemplateOverflowRetainEveryOriginal|
|A08|贴纸 Tab→模板，保留空槽/溢出|JI testSelectedStickerReuseAndUndoDoNotChangeCollection、testFreeCreationAndTemplateOverflowRetainEveryOriginal；实际 Tab 点选待测|
|A09|返回/切换/取消不写页或隐式收藏|PN testGlobalCaptureDirectPhotoPickerCancelDoesNotCreateJournal；本内取消与每日取消测试；混合及 maker 恢复待测|
|A10|部分失败、权限拒绝、相机取消、原位置重试|JI testV4SelectionPermutationKeepsRepeatedSubjectOrdinalsAndRetryOrder；PS testOrderedDraftImportRetainsOriginalSelectionAfterFirstItemRetry；实际 OS 权限/失败待测|
|A11|连点幂等、真实保存失败、重试|submitCreation commit lock、request id/receipt guard；JI 非法选择不写 manifest；真实 UI 连点与磁盘失败待测|
|A12|本内新增、当前本、追加、空白已有页无追加|PN testCustomNotebookCreatePageBrowseAndReopen；每日自定义本测试；已有页空白/空模板需逐屏验|
|A13|空白、收藏、提取并创作不串线|JI testV4PreparedExtractionStylesPreserveOriginalRecordingAndExplicitCollection；maker suspend/restore；主体确认 UI 待测|
|A14|库管理、每日添加、编辑、浏览、旧手势|PN 全量原有套件；未执行原生全回归|
|A15|窄屏、Reduce Motion、长列表、预览性能|PN testDailyPickerSingleActionAtAccessibilitySize、截图附件；CreationStylePrepare signpost；真实设备帧耗时、内存待测|
|A16|空白/空模板退出、Done、保存失败、新建本取消|JI testCreationDraftDoesNotAllocatePageBeforeEditOrDone；PN 空月草稿取消；实际已有页预览退出/保存失败待测|
|A17|提取后布局/模板/自由、取消及 alsoCollect|JI testV4PreparedExtractionStylesPreserveOriginalRecordingAndExplicitCollection；动态 tracking、真实取消、already-collected 分支待测|
|A18|跨年、2月、时区、代表有效/失效、空月手填|JI testV4MonthSlotsKeepMissingDaysAndDailyRecordIdentity（2024-02 闰年/上海时区）；原代表规则测试；跨年/空月手填/失效代表待测|
|A19|同一 asset 多 UUID、保留素材、记录删除明确失败|JI testV4DailyRecordReuseKeepsRecordIdentityAndDoesNotWriteNewDailyRecords、testV4MonthSlotsKeepMissingDaysAndDailyRecordIdentity；库删后 retained 与动态媒体待测|
|A20|纯贴纸30、混合12/13、模板超容量/恢复、比例几何不兼容|JI testFreeStickerThirtyOnOccupiedPaperPreservesScaleAndUndo、testV4FreeAndCollageCommitRespectMixedMediaPermutation、testV4ExplicitLayoutChoiceIsCommittedOnceAndInvalidChoiceDoesNotWrite；真实 UI 数量上限待测|
|A21|跨来源交替/取消/重选/中间重试/后台回调|JI testV4SelectionPermutationKeepsRepeatedSubjectOrdinalsAndRetryOrder；pickerEpoch、token；实际系统 picker 恢复及后台生命周期待测|
|A22|目标归档/删除、已有页 stale、连点|JI testSelectedStickerReuseAndUndoDoNotChangeCollection；Root 和 Store baseline guard；实际 UI 目标失效恢复待测|
|A23|真实首页、目标日历、每日区及其他原入口逐屏对比|PN testWeekViewCancelAndMonthRestoreLeaveCreationUntouched（周视图无新按钮、月视图44pt）；候选月历截图测试；真机前后对照、VoiceOver/Dynamic Type 待测|
|A24|原 date/collection/dailyRecord 专用、透明贴纸、库管理、默认/我的模板、周/年|PN testDailyPickerSingleActionAtAccessibilitySize 及原库管理套件；全量逐入口实际回归待测|
|A25|具体 layout ID 与实际模板槽位一致、已有页模板追加/取消|JI testV4ExplicitLayoutChoiceIsCommittedOnceAndInvalidChoiceDoesNotWrite、testV4MonthSlotsKeepMissingDaysAndDailyRecordIdentity（已有页旧素材入 tray，缺日不补）；普通已有模板追加 UI 待测|

## 4. M01–M16 功能迁移台账
下列状态均为候选源码接入/保留，实际回归 0/16。

|ID|V4 去向及约束|回归点|
|---|---|---|
|M01|原 PHPicker/Camera/Live Photo/视频，新增 preselection epoch 不建照片库|真实权限、原视频、相机返回、混选|
|M02|原 JournalDirectLayoutLibrary，Choice 进入 Store 单次生成|指定布局、单图/1–12、比例、自由、裁切|
|M03|原模板库、分类、默认/我的、预览|完整库、留空、原比例、周期条|
|M04|同会话来源 Tab；ordered permutation；slot plan；offPaperMedia|跨源顺序、容量、恢复、锁定槽位|
|M05|原主体提取/动态跟踪/透明导入/手工主体编辑|原图回退、动态失败静态恢复|
|M06|独立收藏 vs 提取后选款；原事务副作用|alsoCollect、去重、取消、已收藏不回滚|
|M07|原贴纸选择器、搜索、收藏夹、滑选；管理库未替换|滑选/取消、来源切换、密度及空库|
|M08|原贴纸管理无 Swift 改动|描边、艺术化、分享、移动、删除|
|M09|原每日记录添加和代表/时间地点/删除|日期切换和 representative 只读规则|
|M10|每日原生成按钮接统一款式，record UUID 与 placement event|目标、追加、失效与 retained asset|
|M11|原周/月/年模板；新增快捷月历真实日期槽|周/年原入口、闰年、锁定格线及空日|
|M12|原草稿、已有页/建本目标及原编辑器确认|退出、Done、保存失败、归档/删除|
|M13|原系统贴纸/装饰、编辑器添加未重构|所有编辑资源、动态贴纸|
|M14|原编辑器模板双向转换、我的模板未改|自由/模板往返、保存复用|
|M15|原阅读、翻页、全屏、分享、动效未改|原真实密集页面性能及视觉|
|M16|原错误、容量、字节预算、原位置重试，新增 epoch/明确目标锁|故障注入、后台、重试和重复连点|

## 5. 实际 CI 证据与截图性能状态
- [49790850597](https://github.com/EvieHe/moments/actions/runs/49790850597) 对 bd491d：真实 Linux 快速检查 job [153397861145](https://github.com/EvieHe/moments/actions/runs/49790850597/job/153397861145) success、scope job 153397861958 success；后续 Mac build 和 arm64 job 被更新提交取消，整轮 conclusion cancelled。**只能证明历史候选的 Linux 检查，不能证明当前候选原生成功。**
- [49791489441](https://github.com/EvieHe/moments/actions/runs/49791489441) ae75f9b；[49791959031](https://github.com/EvieHe/moments/actions/runs/49791959031) dc79220；均旧候选，禁止拿旧证据代替最终候选。
- 最新候选 full run [49792185530](https://github.com/EvieHe/moments/actions/runs/49792185530)，查询时 pending。等待真实结论、逐失败 job 分析、仅重跑失败项或提交修复后的新 SHA；最终必须核对 native build、unit、UI、device SDK、完整 gate 与准确 SHA。不能用 scope/fast/HTML green 代替 native。
- 原生候选新增截图 attachment/log 标签：V4-global-center、V4-native-style-gallery、V4-template-selected-native-photos、V4-home-month-header、V4-month-home-recorded、V4-month-prefilled-choices、V4-month-created-page、V4-month-home-empty、V4-empty-month-choices；原有截图仍保留。尚无实际截图产物；不得宣称已视觉对比。独立审查应对 961bcff 和候选同设备、同 fixture、同系统设置截图。
- 性能：新样式 preview 复用已有媒体/缩略图、目标切换复用已准备图层、无 Photos 需求时不挂载系统 picker；已有原生绘制机制不改。CreationStylePrepare signpost + UI 测试 MOMENTS_V4_TIMING|monthly-style-open|... 已接入。**尚未有原生帧耗时、内存、操作时延数值**；需在 Mac/设备检查密集素材、切换 Tab、首次款式、月历 31 张、确认提交、返回，不把静态优化当测量。
- 现有主开发基线 961bcff 的 CI 49748789264 conclusion failure；未定位此历史失败原因，不据此归咎 V4。最终 rebase/merge 前重查最新 integration/ios-v1。

## 6. 独立 Agent 交接与已知风险（非通过声明）
1. 在 macOS/Xcode 先核对候选 SHA 及 49792185530 实际结果；当前会话不具备 Xcode、独立 coding/review agent 调度或真机，不能执行独立审查。发现编译/测试失败直接修 Swift，不删测试、不改发布门禁。
2. 最优先 P0 检查：空模板已有页编辑器 staging 的进入时序、提取后未提交取消/后台 epoch、日历稀疏 slot 及旧模板素材 tray 恢复、日期/记录删除和目标 baseline/归档、Store 实际 undo 与耐久事务。A11/A16/A17/A19/A21/A22/A25 不允许仅静态验收。
3. P1 检查：V4 大抽屉在窄屏/辅助字号的四快捷操作、月份标题 sibling 44pt、系统相册跨源预选回调、主体多选准备缓存、真实模板兼容性与重复选择、密集 31 日及 30 张贴纸的 MainActor 预算。StylePrepare 当前在主线程做一次实际媒体几何准备和可执行款判断，虽不逐帧且目标切换复用结果，是否可感知卡顿仍需实测，不能标为性能通过。
4. 与 baseline 对比 UI 白名单，特别 A23；A14/A24 保留旧测试的断言，迁移的是批准路径，不是减少验收内容。对没有针对性原生自动化的场景补实测/自动化和截图。
5. 使用本表逐条记录实际 XCTest test ID、job/run/artifact、截图、设备/OS、测试 SHA、通过/失败/未执行。独立 Agent 明确列 P0/P1 并修完后再准备发布；用户未授权本轮合并或发布当前未验证候选。
