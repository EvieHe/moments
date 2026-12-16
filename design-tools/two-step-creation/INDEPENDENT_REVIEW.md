# V4 独立代码审查 · 2026-12-16
结论：**设计有条件通过，原生开发尚不可宣称通过；先消除 P0 并补齐原型验收。** 本轮只审查/修订设计资产，不改 Swift，不合并、不发 TF。基线 integration/ios-v1 961bcffca60478a076a3948be2eae968cbb6221e；设计审查前 27c420814bda621999f52d9aeade994b7708fe2f。分支比较为 ahead 6 / behind 0，差异仅设计工具及其 CI，没有 Swift。
证据链接使用固定基线：[原生源码](https://github.com/EvieHe/moments/tree/961bcffca60478a076a3948be2eae968cbb6221e/moments-personal/App)；[原型](https://github.com/EvieHe/moments/blob/27c420814bda621999f52d9aeade994b7708fe2f/design-tools/two-step-creation/logic.js)。以下行号为上述基线。静态审查不替代 iOS 构建、真机或浏览器运行。

## P0：原生实现必须遵守的缺口
|ID|发现及代码证据|修订/实现约束|
|---|---|---|
|R01|PersonalRoot 12802–12846 / Store 1711–1776 / Root 12656,12721：空白及无素材模板使用临时草稿；有素材才直接持久化。V4 P08/S13/A04/A12 混淆。|保留草稿 Done/退出语义；空白选已有页仅打开原页，不新增空追加；空模板应用到已有内容不静默覆盖，走原编辑器明确应用；创建本随页事务提交。|
|R02|Root 12754–12846；CreationFlow 3–49；ImportFlow 1248–1259,1422–1435：现有目的仅 free/collage/template/extract 等，选布局 ID、提取后选模板及日期槽位尚不能完整表达。|在既有提交模型扩展显式款式、统一有序媒体引用与日期槽位分配；原子提交一次，禁止先建页再二次套模板；原有提取准备和动态媒体复用，不转为收藏 ID。|
|R03|Store 2963–3026,3327–3373,3253–3278：新提取并创作会同事务写每日贴纸；普通原图、已有库贴纸不写。V4 无意改变此行为。|保留原有新提取记录规则及去重；原图/已有记录复用、月历生成不新建每日记录。提取并收藏与提取并创作保留原 alsoCollect 选项；若要取消自动记录属于产品取舍，本轮不改。|
|R04|Store 6663–6712、CalendarRecipe 92–98：homeCalendarDailyMark 默认 records.first，而 dailyRepresentative 多张未指定返回 nil。MomentTemplate 653–735：periodDriven 含周/年，lamp 也有月历。|快捷月历只选实际月历 recipe，按浏览年月/时区和真实日期槽位快照，调用 homeCalendarDailyMark 只读；不得改变 dailyRepresentative 全局语义。预览/提交共享日期→媒体→槽位映射，缺日不压缩，空月手填与日期记录分离；有月份切换时冻结已选 period。|
|R05|Root 2830–2923 / Store 6749–6807：每日生成旧路径选本并调用 createDailyJournal，保留 DailyPlacementEvent、source 及 retainedDailyStickers；一般 creationStickerLayers (3210) 无 record identity。|每日款式输入使用 record UUID（不是 asset hash），保留逐条元数据和独立 layer ID、来源、稳定顺序；库删除后每日保留资产仍可创作，已失效记录/资产明确失败，不偷换。选本可达，既有日记追加确认保留语义，不覆写。|
|R06|ImportFlow 448–464,861–875,1035–1084；Store 2963,3327：原图新页自由/拼图总数 12，纯贴纸自由 30，模板 store 上限100，但旧模板 picker 按剩余槽位限选；现有 append 非自动最多30。|按目标和实际能力校验；选材总上限不等于槽数，已合法选入的模板溢出保留 offPaperMedia；不默默截断或开放未支持混选上限。只在有几何可用、媒体类型合法时启用布局；模板槽位不足允许留空。|
|R07|ImportFlow 1186–1258 / Store 3204–3218：跨来源 permutation 目前只传 template，free/collage 会按类型合并；source order 和 prepared cache 已有。|所有款式共享稳定跨来源顺序；提取多主体以来源+ordinal 保序，重试按原 index 插回；用途/款式与素材类型解耦。选材变更后清理失效预览，取消/后台 epoch 防晚回调污染。|
|R08|ImportFlow 458–471,527,1123–1126；Root 3520,3662：现有 creationRef = destination ?? preferred ?? .diary，并非最近本。|本内 preferred 当前本；无可靠最近目标记录使用 diary，不能从 store.books.updated 猜最近创作本。保留 UUID 目标、已有页 baseline；目标删/归档/并发修改拒绝后复选，禁止隐式 fallback。|
|R09|Root 2668–2722：browseMonthHeader 同时用于 target 选择和首页，target 为左右箭头；首页含 Today + journalBrowseActions。|仅真实首页非 target 分支添加一枚图标（月份标题右侧独立 sibling、44pt 热区），不嵌套按钮；不动标题、下拉、Today/搜索/设置、周视图或其他页面。窄屏/Dynamic Type/VoiceOver 必测。|
|R10|ImportFlow 914–938：.date、.collection 是专用菜单，不是 global；Root 12764–12798 dailyRecord 另有收据。|只替换 global/journal 的新建手帐重复层，原 date/collection/dailyRecord/编辑器入口及现成透明贴纸、相机取物、原日历开日记继续可达；不将每日添加变成普通照片创作。|

## M01–M16 功能映射独立复核
“保留”表示静态可定位，不代表 V4 已实现或验收通过。
|映射|结果|证据/缺口|
|---|---|---|
|M01|保留、待回归|ImportFlow 26、840、1128–1199；真实相册 provider/camera、Live Photo 与权限预算必须保持。|
|M02|部分需新增|CreationFlow 7–33、Store 2963–3026；原 collage 布尔值不能表示明确选中的 layout ID，R02/R06。|
|M03|保留、待回归|ImportFlow 1014–1085：default、全部、我的及分类，预览周期条不能丢。|
|M04|部分需新增|ImportFlow 1035–1106、1186–1258；Store 4707 起；顺序、超容量及真实 slot availability，R06/R07。|
|M05|保留、待回归|CreationFlow 7–33、ImportFlow 1351–1470；透明导入、动态 tracking、静态回退、手动主体编辑。|
|M06|需新增桥接|ImportFlow 1248–1259、1422–1435；现有 confirm 即提交，V4 提取后待选款及 alsoCollect，R02/R03。|
|M07|保留、待回归|CreationFlow 52 起 / Store 1851–1871；不能把管理库替换成 HTML 简化 grid。|
|M08|保留、待回归|Root 4154–4497、DailyCollectionBrowser 549 起；需在真机逐项验证搜索、批选、收藏夹和菜单。|
|M09|保留、待回归|Root 2830–2910、Store 6670–6747；日期、记录身份、代表、分享、描边、删除保持。|
|M10|需新增桥接|Root 2911–2923、Store 6749 起；每日记录层生成方式不可退化为普通库引用，R05。|
|M11|部分需新增|CalendarRecipe 1–132、MomentTemplate 653–735、Store 4384 起；快捷月历日期槽位明确化，R04；周/年原入口保留。|
|M12|部分需修订|Store 1711–1776、ImportFlow 1110–1126、Root 12802 起；空白草稿/新本/追加语义，R01/R08。|
|M13|保留、待回归|Root 4497、5203、7623、9048 起；编辑器与系统资源不得路由至新建页。|
|M14|保留、待回归|Store 4707 起、MomentTemplate 913–993；模板转换与我的模板，不重写 renderer。|
|M15|保留、待回归|Root 3338 起及 12640–12740；设计 diff 无 Swift，不能宣称真机未回归。|
|M16|需补强|ImportFlow 1233–1279、535–570；容量、预算、重试、取消、commit lock 与 scene guard，R06/R07。|

## HTML 实际代码审查（原型非原生）
- H01：logic.js v4Engine.commit 把空白直接写 pages；A12 用 blank 追加并断言 additions +1，和原生不符。修订为草稿/打开已有页的验收，不得拿原测试作证。
- H02：logic.js previewMedia/create 把手选素材映射进 marks，日历真实日期记录与手动 slot 混淆；固定 2026、示例 marks 只取第一张。须拆成 dateSnapshot/manualSlots；实际 year/zone 及 representative 无法由此原型证明。
- H03：style 的模板过滤 !isCal 隐藏所有日历，且无分类/我的模板；calendar-manual 硬编码 quiet。普通选材后仍应有实际全部适配模板；空月先选实际款再填。hero 无基线证据，不新增。
- H04：template handler 从 center 清空 media；跨 Tab 会丢选中；failure 全局且 retry 追加到尾；new-book 立即修改 books；取消和失败可能污染后续会话。修订状态契约并补测试。
- H05：reviewCandidates 用样例，review-confirm/created 不验证真实动态、透明素材、alsoCollect、来源和每日记录副作用；daily-create 用 asset ID，无法表示同素材不同 record。原生须按 R03/R05 实现。
- H06：target 可对已有页任意套模板；结果 canvas 不画 additions/overflow；模板预览使用样例、纸比例固定，不能判定原生实际适配/追加。结果视图仅边界。
- H07：test-v4.mjs 复制 v4Engine 不是读取实际 logic.js；浏览器 A10/A13 注入是假数据，A12 错误语义；A15 仅一个窄屏 smoke，A14 未跑。原型测试证据不可视为全量通过。
- H08：HTML 首页月份箭头/简化日期/本子列表、三张贴纸和底部 dock 非原生视觉；外置说明和 demo 按钮不是产品控件。U04 必须对比真实截图。
- H09：picker 的浏览器文件输入是假相册，不能导入 App 内照片库；样例库/新用户状态只为演示，不能推导任何新数据模型。

## 原生架构和交接门禁
复用 JournalNewPageImportFlow + JournalCreationSubmission + PersonalRoot.commitCreation + PersonalStore 原事务；将 style/slot assignment 作为数据输入而不是新建第二路 Store、编辑器、资产模型。明确异步 prepare→冻结 plan→commit→receipt；同一个 session token、目标 baseline、media identity、序号、真实容量/几何与日期键必须贯穿。模板预览缩略图缓存与实际成页同 recipe/ratio；不得每次 Tab/滑动全量解码或逐帧布局。沿用原生手势、Motion、背景、原按钮。
原生开工前：完成 R01–R10 设计契约、修正原型/测试不一致；待产品确认。原生最终逐项 M01–M16、A01–A15 及追加 A16–A25；无未授权 UI，检查 Swift diff、原生窄屏和真实设备截图；不能将原型或 CI 当真机结论。
本轮未跑 iOS/浏览器，未对全仓库所有文件做动态验证；M08/M13/M14/M15 等非改动链路仅定位，全部标待回归。无须新增产品方向；保留原生既有副作用，如要改变提取自动记录必须由产品另行授权。
