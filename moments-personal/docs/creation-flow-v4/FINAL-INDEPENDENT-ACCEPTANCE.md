# Moments V4 独立最终验收（2026-12-16）
## 结论：NO-GO
审查冻结快照 [2748ce9](https://github.com/EvieHe/moments/commit/2748ce945aa819f50e4178434b57696474c3e093)，设计 [28928c7](https://github.com/EvieHe/moments/tree/28928c7/design-tools/two-step-creation)，主开发起点 [961bcff](https://github.com/EvieHe/moments/commit/961bcffca60478a076a3948be2eae968cbb6221e)。读取设计 PRODUCT_SPEC、INDEPENDENT_REVIEW、UI_CHANGE_SCOPE、ACCEPTANCE 和候选 ACCEPTANCE-AND-HANDOFF，独立对比 refs、核查实际 Swift 关键实现、原生测试断言、CI 元数据及历史日志。不是开发自评复述。比较返回 9 个文件（5 App Swift、2 测试 Swift、workflow、交接文档）；workflow 与主开发起点逐行比较仅 push 分支白名单增加 V4，行数同为 1040。未改业务代码、测试或发布门禁；不合并、不发版。
证据等级：S=静态源码可定位；D=实际 CI/动态日志证实；U=未运行/需实机。S-fail=静态明确不满足契约；S-risk=有具体触发条件的风险，不冒充实测失败。所有 A/M 的原生动态通过数为 0（本审查无可用成功结果，不代表全部失败）。P0 是放行阻断，风险项必须通过针对性复现或测试关闭；P1 功能/体验不符须集中修复；P2 细节或维护项。

## 1. 问题清单（位置均为冻结快照 2748ce9；可直接按行定位）
### P0-01 原生验收证据缺失（D/U，阻断发布，不声称编译失败）
候选 a6922ae 的 push run [49792185530](https://github.com/EvieHe/moments/actions/runs/49792185530) 查询结果 pending、conclusion null；jobs=[]、artifacts=[]；2748ce9 push 查询返回 []。历史 run [49790850597](https://github.com/EvieHe/moments/actions/runs/49790850597) Linux fast 153397861145 和 scope 153397861958 success，但 native build 153397933751、device SDK 153397862457、Test 153400215292、full gate 153400216839 cancelled。实际读取 [fast log](https://github.com/EvieHe/moments/actions/runs/49790850597/job/153397861145)：portable geometry 3944 assertions、batch/density 2672350 assertions、CI checkpoint checks passed；日志明示 prior native failures remain open until rerun successfully。不是候选 XCTest 结果。缺少本候选 native job logs、xcresult、screenshots、真机及性能数据。本环境不能运行 Xcode。修复：对最终业务 SHA 取得完整现有 gate、实际测试 ID/通过记录、截图及真机复现，不能只重跑 Linux、删断言、拿旧 SHA 代替。验收 A01–25/M01–16 全部仍需执行。
### P0-02 选材和提交竞争条件（S-risk，R07/A09/A11/A21）
[ImportFlow L472,L1052–1069,L1102–1109,L1181–1185,L1583–1608,L2028–2066](https://github.com/EvieHe/moments/blob/2748ce9/moments-personal/App/JournalNewPageImportFlow.swift#L1052)。busy 仅 task/committing；switchSource、prepareStyles、finishTemplateFill、submitCreation 没统一阻止 permission/preparingShot。相机权限/照片后台处理使用 token；切来源没有更新 token。复现：相机拍照后原图准备尚未完成，立即切贴纸 Tab，选已有贴纸并确认款式/模板；注入慢解码或权限回调，观察照片是否在预览后到达、意外在隐藏页面追加、提交丢失，或相机在贴纸界面打开。另 L708–715 background 仅在部分场景更新 token，pickerEpoch 不随所有进入/离开/后台变化；L769 只看当前路由，旧回调若回到 album 时到达可被接受。修复：统一 session/generation 与 frozen plan，阻止未完成输入时选款或明确处理取消；切源/返回/后台重置仅相关回调，严格检查 scope 与 active phase；不能简单清空合法选材。加延迟 provider/camera callback、后台/恢复、连点及零副作用断言。此为代码推导竞争，不宣称已出现数据丢失。
### P0-03 预览后提交仍重新解析输入（S-risk，R02/R04/R05/A18/A19/A25）
ImportFlow L1117–1143,L1317–1335,L1379–1414；[Store L3241–3301](https://github.com/EvieHe/moments/blob/2748ce9/moments-personal/App/PersonalStore.swift#L3241)、L2984–3024,L3420–3440。preview/commit 共用算法但不是同一冻结 plan；预览层重新生成，提交重新解析 live record、display asset/媒体及 slot；记录日/asset/source 对比有 guard，但表现版本及目标 geometry 未冻结；month 卡片以 request.dailyRecords.asset 绘制，而实际 snapshotLayer 按当前/retained sticker；已有页预览只绘槽内媒体。复现：含艺术化/描边/动态/已从库删除的每日素材，选月历和普通模板；在预览到提交间注入记录删除、显示资产变更、目标比率或槽变化；比对同一 record/slot/media identity、渲染及 tray。必须验证删除拒绝且无写、无版本偷换。修复：复用同一冻结的身份+有序输入+recipe+ratio+slot/overflow plan（提交重新验证而非静默换版），复用实际渲染输入；补跨层 golden/快照和真实 UI 测试。现有测试只验证 quiet 日期槽和部分 Store 结果，不证明视觉一致。
### P1-01 月历有记录时无法主动选择目标（S-fail，R08/A01/A12/A22）
[Root L12771–12775](https://github.com/EvieHe/moments/blob/2748ce9/moments-personal/App/PersonalRoot.swift#L12771) 无 preferred；ImportFlow L567 默认 diary，L692 month 直接 .templates，L928–934,L1289–1308 无 targetChip，L1319–1325 有记录卡片直接 submit；无错误前无目标入口。空月直接使用同样无法在 .templates/.templatePreview 改目标（填照片才有）。复现：准备自定义本及已有页→首页导出非空月→尝试改目标/追加，找不到入口；点款直接写默认本。与 P07 既有目标控制持续可达冲突，A25 月历追加仅 Store 测试不能证明 UI 可达。修复：仅复用既有 targetChip 到允许的抽屉头部，不加常驻首页入口、默认不询问；保持非空月两次主要动作；测试已有本、新本、已有页、取消。
### P1-02 混选容量规则不闭合，存在无响应确认（S-fail，R06/A05/A08/A20）
ImportFlow L462–469,L1052–1069,L1102–1109,L1175–1185,L1285,L1554–1567；L20–25 pickerLimit 强制至少 1。贴纸先选 12/30 后切相册，系统仍可至少选 1；itemLimit=max(count,limit-stickerIDs.count)，相册可呈现超过12的混选；贴纸端 limit=max(stickerIDs.count,remaining)，保留超额使确认可能可点。精确可复现链：选 30 贴纸→切相册加 1→回贴纸确认，prepareStyles→loadCreation，容量逻辑与 styleFreeAvailable/store 上限不统一；结果可能禁用所有自由/布局、只能模板或无提示，需实际 UI 确认具体表现。另一确定缺口：用户通过已选贴纸超过槽位后，切 fill 来源的上限用 max 保留已选但允许确认条件不统一。修复：统一有效上限与可执行款式/预算模型，0 容量时不可继续添加照片并明确反馈（复用既有机制）；允许合法超槽进入 tray，不截断已选；超限必须可纠正且不得静默 no-op。补 12/13、30+1、纯贴纸 30、已有页 30、模板空/满槽测试。
### P1-03 失败后重选目标的恢复路径不完整（S-risk，R08/A11/A22）
ImportFlow L665–684,L1434–1438,L1423–1428,L1583–1608：draftRetry 捕获提交，但选另一本/已有页后直接置 nil；只有 .styles 刷新预览；.album/.templatePreview/.templates 的不同路径需用户自行重新触发。复现：模板填充后注入磁盘失败或目标归档，选另一本，检查预览和选材仍在、原来选择的 recipe/布局仍明确、可继续一次提交。修复：把 retry intent 和旧 target invalidation 分离，重选后重建同一逻辑计划，不沿用旧 baseline；不自动提交、不清素材。测试实际 fault injection。
### P1-04 款式准备与提交的主线程 IO/解码（S 确认热路径，耗时 U，A15）
ImportFlow L1102–1147,L1583–1592,L2145–2170；Store L2738–2749,L2856–2866,L3175–3220,L3229–3253,L3290–3301。thumbnail 生成有 detached，值得保留；但 refreshStylePreview 同步调用 Store；每日每条 bytes(asset/source/display) 全文件读取、mediaAspect，提取 previewImage(原图/切图) 解码至1600、动态帧 digest；随后为所有布局运行 initial。最终 onCreation 在 MainActor 同步 durable media/manifest transaction；历史写入机制虽非全新增，但新款式入口增加重复 prepare。复现：31 日高分辨率记录、30 贴纸、12 照片/多个动态主体，冷缓存连续进入/返回款式，滚动、切目标并提交，记录 signpost、主线程栈、hitch、峰值内存。修复：immutable metadata/geometry 异步准备、缓存和复用；按需读取必要元信息，避免用完整 Data 验证存在；主线程仅轻量发布和最终一致性边界，不能破坏原子性。真实设备 60/120Hz 帧预算作为测量参考，不把静态推断写成帧率。
### P1-05 每日追加旧能力与错误恢复尚未继承证实（S-risk，R05/R10/A03/A14/A24）
[Root L2863–2864,L2873–2919,L12777–12783](https://github.com/EvieHe/moments/blob/2748ce9/moments-personal/App/PersonalRoot.swift#L2863)：两个 generate 回调均改 beginDailyWork；旧 dailyAppendConfirm/dailyOverflowConfirm 及 picker 仍留代码，但新路由走 generic commit。已有页选择虽显式，仍需对照原 createDailyJournal 的追加/溢出/确认语义；通用错误不能代替明确溢出恢复。复现：已有当日日记有内容，选中记录→目标已有页，检查不覆盖，空间不足提示、取消、再次选款和记录 identity；对比 baseline 961bcff L2830–2923。修复仅继承旧行为，不强行恢复已批准移除的二次选本步骤。不要把死代码当回归证据。
### P1-06 布局 gallery 的选择与预览、模板留空/已有页需真实验证（S-risk，R01/R02/R06/A04/A06/A16/A25）
ImportFlow L1128–1167,L1379–1415；FixedLayout L940–1043；Root L1381–1388,L12852–12876；Store L3257–3285。已有页可执行性在完整 target 上测算，但 gallery 使用仅 incoming 的 preview page；同一 Choice ID 不代表已有内容下视觉几何一致。空模板已有页 receipt→stageStudio 有 editing/baseline guard，静态已接通，若 guard 失败是否明确恢复未证实。复现：不同纸比、已有布局/锁定模板、目标已有页有图层、无素材模板及 overflow；比对 gallery/实际 group geometry/slot、原成员和退出/Done。补实际像素/geometry 断言，不增加确认层。
### P1-07 模板优先及贴纸入口的返回和视觉状态待补（S-risk，R07/R10/A05/A09/A13/A21/A24）
ImportFlow L913–925,L982–1008,L1052–1099,L1450–1507；CreationFlow L170–229。独立制作保存原选择的机制存在，但 suspendedMaker 不冻结所有路由、stickerIDs/target/错误及 picker 回调状态；slide sweep 通过 Set 后按 records 排序，批次新增顺序可能与手指经过顺序不一致（此排序在旧选择器也存在，不将旧行为自动归咎 V4）。复现：先选图 A→贴纸 B→再选图 C，取消/独立制作/收藏后返回、重选、中间失败重试、滑选反向；检查选择顺序、选中态、旧已收藏事务与取消选款副作用。修复：统一顺序事件并保存/恢复相关状态，优先验证原滑选语义；现有 permutation 单测是纯函数，不覆盖真实回调。
### P1-08 UI 语义与可达性（S/U，U01–07/A15/A23/A24）
ImportFlow L1013–1049 四列 shortcut 58pt，无 accessibility size 自适应列或外层滚动；L1929–1931 目标页数量仅 count/loaded，日历/每日/贴纸选择可显示 0 selected（明确静态缺陷）。L1803–1807/L1744–1753：提取并创作按钮仍称 Add to journal，但现在只是进入款式，语义变了（不是擅自新增按钮；应按已批准流程核对原文案）。L1357–1365 选材和溢出提示需和旧版本对照，不能依据出现就判未授权（baseline 也有部分文案）。Root L2677–2738 仅新增月历 sibling 静态符合，实际窄屏/辅助字号/VoiceOver/Reduce Motion、Home Tab/背景/每日空间动效未逐屏证明。修复：既有可访问布局自适应、准确计数及语义，无新增解释条/弹窗、无改首页。
### P2-01 清理已迁移死路由与测试证据（S-risk）
Root 保留旧 dailyBookPicker/dailyAppendConfirm/generateDailyJournal 等路径，ImportFlow 保留 .journal/.reuse 多分支；确认没有专用入口使用后只清理真正不可达的重复状态，保留旧 date/collection/dailyRecord 的必要入口。测试 UI ID 及日志需准确表达原生状态。不要为清理重构范围。
### P2-02 测试覆盖口径（S）
[JournalImportExperienceTests L357–509](https://github.com/EvieHe/moments/blob/2748ce9/moments-personal/Tests/JournalImportExperienceTests.swift#L357) 纯 permutation、quiet 月历槽、record identity、explicit layout ID、混合 Store 测试有价值；未模拟 PhotosUI/真实跨 Tab、真实故障及动态模板。 [PersonalNavigationTests L1426–1477](https://github.com/EvieHe/moments/blob/2748ce9/moments-personal/UITests/PersonalNavigationTests.swift#L1426) 有记录月历仅一个 fixture/灯下卡片/一个 placed sticker；空月只退出草稿和重启，无手填/Done。打印 timing 不含阈值或 frame metrics。扩展针对性断言，不降级原测试。

## 2. R01–R10 独立台账
|ID|静态结论|证据/缺口|
|---|---|---|
|R01|部分符合 S/U|Root 12852–76、1381–88，空草稿及已有页 staging；P1-06，Done/取消/故障未测|
|R02|部分符合 S-risk|Store 2963–3044、3411–59，choice/事务；P0-03/P1-06|
|R03|部分符合 S/U|ImportFlow 1744–54/1117–23、Store 3030–31/3447–48；原 prepared/alsoCollect 规则存在，P0-02/P1-07|
|R04|部分符合 S-risk|CreationFlow 51–89，Root 12771–75，Store 3257–85；缺日不压缩，P0-03/P1-01|
|R05|部分符合 S-risk|Store 3241–55，Root 12777–82；UUID/retained/拒绝删除，P1-05|
|R06|S-fail|ImportFlow 462–69/1061–70/1175–85 与 Store 2974/3418；P1-02|
|R07|S-risk|ImportFlow 1450–1517/769/1052；P0-02/P1-07|
|R08|S-fail|Root 12851–54、Store 2993–3013 有 guard；month 目标不可达 P1-01，P1-03|
|R09|静态符合，U|Root 2677–2738；仅独立 icon，截图/窄屏未验 P1-08|
|R10|部分符合 S/U|ImportFlow 1187–1207、Root 12796–12831；原专用路由可见，P1-05/P1-07/P1-08|

## 3. A01–A25（每行原生动态结果均 U；非通过声明）
|ID|静态结果|须修/补验|
|---|---|---|
|A01|两次 action 路径、日期 plan 存在|P0-03/P1-01；代表不回写、真实月历截图|
|A02|空月分支存在|P1-01/P1-06；换月、手填、Done|
|A03|按选中 UUID 输入|P1-05/P0-03；多选及目标|
|A04|临时草稿|P1-06；实际空槽/Done/退出|
|A05|跨 Tab 路由存在，容量不闭合|P1-02/P1-07；混合 UI 顺序和一次提交|
|A06|choice ID 透传|P1-06；多图各 ratio/选中非推荐款|
|A07|free 非 automatic|P1-02；真实相册/视频/组为空|
|A08|贴纸→styles→template|P1-02/P1-07；空槽、overflow、顺序|
|A09|取消和 token 路径存在|P0-02/P1-07；manifest/媒体目录零副作用|
|A10|retry 与 loaded items 路径|P0-02/P1-07；权限、相机取消、失败原序|
|A11|commit lock/receipt guard|P0-01/P0-02/P1-03；双击和真实磁盘故障|
|A12|本内 preferred/已有页 guard|P1-01/P1-06；本内追加、空白打开|
|A13|三用途分支、maker suspension|P0-02/P1-07；原透明、收藏与取消|
|A14|原管理和编辑代码大多未改|P1-05/P1-07；全量回归|
|A15|thumbnail detached；新同步热路径|P1-04/P1-08；真实长列表、冷缓存、减动效|
|A16|draft/receipt 分支|P1-06；保存失败、空本、已有页退出|
|A17|prepared/alsoCollect 保留|P0-02/P0-03；动态、取消、已收藏、去重|
|A18|year/month/zone + day mapping|P0-03；跨年、时区、代表失效及手填|
|A19|UUID/source/retained guard|P0-03；删除/艺术化/动态实际预览|
|A20|Store 约束存在、UI 不闭合|P1-02；真实 12/13/30、100、tray、比例|
|A21|source order/cache/permutation|P0-02/P1-07；跨源、重试、后台、late callbacks|
|A22|target baseline/commit lock|P1-01/P1-03/P0-02；归档/删除/并发改页/连点|
|A23|home icon 静态符合|P1-08；baseline vs candidate 截图逐屏|
|A24|date/collection/dailyRecord 分支|P1-05/P1-07/P1-08；透明、我的模板、周/年、库|
|A25|slot/choice 算法共用|P0-03/P1-01/P1-06；冻结计划、已有页、撤销|

## 4. M01–M16（每项动态回归 U）
|ID|静态去向/证据|回归缺口|
|---|---|---|
|M01|ImportFlow 26–85/2028–66 系统 picker/camera|P0-02，Live/视频/权限|
|M02|FixedLayout 940–1043，Store 3026/3442|P1-02/P1-06，真实比例/裁切/1–12|
|M03|ImportFlow 1289–1376 默认/分类/我的/周期|P1-06，完整模板库及兼容款|
|M04|ImportFlow 1052–1070/1495–1517，Store 3257–85|P1-02/P1-07，混选及 tray|
|M05|ImportFlow 654–663/1871–88 主体编辑/原图回退|P0-02/P1-07，透明/动态|
|M06|ImportFlow 913–925/982–1008/1744–54，Store 3030–31|P0-02/P1-07，收藏/取消/副作用|
|M07|CreationFlow 140–229 搜索/集合/滑选|P1-07，实际来源切换和顺序|
|M08|库管理未独立逐函数重审；diff 未含其独立文件|U，描边/艺术化/分享/移动/删除|
|M09|Root 2862/2865–71 保留每日控制|U，记录/代表/日期/删除|
|M10|Root 12777–82、Store 3241–55|P1-05，已有页和溢出|
|M11|CreationFlow 72–89、ImportFlow 1291–1303/1356|P0-03，周/年/闰年/锁格|
|M12|Root 12851–76、ImportFlow 1434–38|P1-01/P1-03/P1-06，草稿、建本、已有页|
|M13|非创作编辑器添加仍有原 ImportFlow L835–850/L1611–19|U，系统资源和编辑器手势逐项验|
|M14|Root stageStudio、Store studioProposal 复用|P1-06，双向模板、保存/复用|
|M15|Root 12626 起原阅读 open 路由复用；无独立 reader diff|U，密集页/翻页/分享/全屏性能|
|M16|ImportFlow 665–684/708–715/1583–1608、Store 2974–83|P0-02/P1-02/P1-03；真实故障/预算|

## 5. UI 白名单结论
U01 四快捷操作/双 Tab 已定位，窄屏待验；U02 复用 gallery 与 template list，但实际几何及竞争风险；U03 fill 一次确认路径存在，留空/已有页及 overflow 未验证；U04 月历 icon 独立 sibling 符合静态范围；U05 每日旧生成操作改回调，首页日历之外视觉未获截图证明；U06 本内/库复用入口，旧编辑/手势待回归；U07 普通 styles/center targetChip 存在，月历遗漏。未发现新增照片库/首页每日快捷按钮的明确证据；未全面逐行审查全部大型文件的非 V4 功能，不声明全仓没有白名单外变更。必须对 baseline 与最终候选同 OS/设备/fixture 做首页、目标日历、每日列表、全局、本内、库、编辑器/reader 截图及交互对照。无截图时不得写视觉通过。

## 6. 修复顺序与放行
1. 原开发 Agent 集中解决 P0-02/03 的状态和提交契约；若可证明特定风险不可达，提交反证测试而非大改。P1-01/02 优先处理可达性/容量；同时修 P1-03/05/06/07/08，保留设计范围和原数据语义。
2. 针对 P1-04 先采样再按 ROI 优化，重复使用 immutable metadata/geometry，禁止逐帧业务更新和重复 IO；真机测量并附原始日志。
3. 最终 SHA 使用现有 CI，逐条补 A/M 证据并独立复验。P0-01 必须关闭；所有静态 failure、P0 风险与 P1 修复/反证，真实截图/测试/性能结果可查，才允许申请用户验收和后续发布。P2 不应扩大产品范围。
4. 限制：本次只读取到指定候选及部分基线关键函数、测试和历史 Linux 日志；没有 Xcode/真机、当前原生 job 或截图 artifact，未执行测试、未验证整个仓库所有原功能。问题分级为独立审查判断，不是开发自评。任何后续业务提交须重新固定 SHA，本报告不自动适用于未来版本。

## 7. 产品负责人追加硬性门禁：原生 UI、交互、转场与性能（2026-12-16）

**本节为最终验收必需条件，与 R01–R10、A01–A25、M01–M16 同等有效。功能接通、状态正确、CI green 不代表体验通过。功能正确但体验明显不合理的缺陷一律至少 P1，未完成体验验收不得放行。** 本节不是新产品设计，不授权新增界面或扩大范围。继承现有原生设计语言、JournalMotion、原生抽屉/导航/手势、主题、背景、编辑器和阅读器；HTML 只作已确认交互契约，不作为新视觉设计或渲染方案。若原设计未覆盖某一衔接，优先继承旧原生行为，确需改变可见交互则登记，不擅自增按钮、文案、弹窗或操作步骤。

### 7.1 实际操作验收矩阵（E01–E16，补充 A/M，不替代）
所有条目初始状态均 U（无录屏、截图及动态证据）。每项从实际入口开始操作，观察中间帧、落定状态、反向转场及重复操作；不得用静态截图或单个按钮存在断言代替。

|ID|必须完整录制的路径|体验验收重点|关联|
|---|---|---|---|
|E01|首页全局+→抽屉→关闭/重复打开；本内+→关闭|抽屉锚点、背景/磨砂、圆角、遮罩、层级、底部 Tab；开合无白闪、底层页面重排、重复弹出；关闭回到原状态|A09/A12/A23|
|E02|全局抽屉模板/贴纸 Tab 来回切换，滚动后切回|容器尺寸、内容稳定、顶部和底部对齐、无意外高度跳变或占位闪烁；已有滚动/选中状态按契约保持|A08/A09/A15|
|E03|相册→选1/多图→布局→成页→编辑→返回|系统 picker 连续性、选中反馈/数量、进入款式的加载及首帧、选款立即响应，纸面成页与编辑过渡连贯|A06/A07/A25/M01/M02|
|E04|相册A→贴纸B→相册C→模板/自由/布局；撤选/重选|来源切换无重建闪动、顺序及选中态一致、确认按钮位置/状态稳定；没有无响应点击|A05/A20/A21|
|E05|模板优先→预览→直接使用→Done；重复并取消|缩略图、预览、空槽、实际纸面比例/设计一致；无二次确认、无样例闪出、无空白页闪现、返回原模板列表或入口|A04/A16/A25|
|E06|模板→填照片→切贴纸→填充并使用→编辑|填充槽位及素材顺序可预期，进度不遮断主要操作，确认后一次转场，真实编辑内容与预览一致|A05/A08/A25|
|E07|贴纸 Tab→搜索/收藏夹/滑选→款式→成页|真实旧贴纸网格、选中反馈、滑选、缩略图稳定；滚动/选材无明显 hitch；已选状态不随 Tab 意外丢失|A08/A14/M07/M08|
|E08|相机取物→主体预览→静态/动态提取→选款→成页；原透明导入|权限/拍摄/加载/追踪反馈连贯；动态贴纸首帧无突跳、重复播放或静态替代闪烁；返回不破坏选材|A10/A13/A17/M05/M06|
|E09|独立制作贴纸→收藏→Done/贴到手帐；从混选中进入并返回|独立收藏与创作的结果语义一致；恢复原来源、列表/选择、正确目标及退出行为|A09/A13/A21|
|E10|首页非空月→导出→真实月历选择→成页；空月直接用/手填→退出|首页仅新增允许的 icon，月历日期/代表与预览相同；月份标题、日期区及底部无位移；不发生预览空白到图片跳变|A01/A02/A18/A23|
|E11|每日集合→全部/多选→款式→目标/成页→返回每日|日期及原集合上下文、旧选中反馈、追加和溢出、返回后视觉层次连续；不改变首页每日贴纸动效|A03/A19/A24/M09/M10|
|E12|本内+→当前本/另一本/新建本/已有页→成页/取消|封面/本内位置、目标切换、原纸比、已有内容和撤销；建本和选页弹层不能产生多层闪白/瞬跳|A12/A16/A22/A25|
|E13|已有页空白打开、模板预览应用/取消；成页→编辑→Done→阅读→翻页→再次编辑|纸面位置、比例、背景、材质、对象及编辑工具条连续；不先展示旧页、空页或无关页面；不二次跳动/意外重放入场动效|A12/A14/A16/A25/M13–M15|
|E14|原 date/collection/dailyRecord、库管理、编辑器添加、周/月/年、我的模板原入口逐项走完|与旧原生页面和手势一致，返回正确上下文；无 V4 无关 UI 渗入；功能及视觉均不回退|A14/A24/M05–M15|
|E15|权限拒绝/相机取消/部分失败/重试/目标失效/连点/后台恢复|错误反馈真实且简洁，原位置恢复，进度与控制状态准确，无重复弹窗、白屏、锁死、遮挡或意外导航|A09–A11/A21/A22/M16|
|E16|窄屏、常规及辅助字号、Reduce Motion；密集/空素材、冷/热缓存、反复前进返回|可访问性/触控、动态布局稳定、缩略图无反复解码闪烁；帧时间、交互延迟、内存和长期稳定性|A15/A23/M15/M16|

### 7.2 横向检查（对 E01–E16 全部适用）
- 视觉：不得有非设计预期的白/黑闪屏、上下白条、突变遮罩、背景或纸面断层、裁切、未授权配色/字体/控件/说明文案。检查 safe area、键盘、动态字体及系统权限界面衔接；系统自带过渡与 App 缺陷分开记录。
- 交互：点击、滑动、选中/取消、关闭、返回、重复进入必须及时且结果可预期；无误触、失效控件、隐式跳页、重复确认、手势抢占、等待无反馈。保持所选状态和返回上下文，取消不留下隐式副作用。
- 动效：复用现有原生 motion/容器；进入与退出方向、层级、位置/尺寸/圆角、遮罩和编辑器首帧连续；不出现瞬移、布局跳动、内容重复入场、双重转场或缩略图闪烁。快速操作和中途打断同样要正确；Reduce Motion 不得强制复杂动效。
- 性能：不允许肉眼明显卡顿或新热路径回归；不要仅以平均 FPS、CI 耗时或静态分析通过。慢设备、重素材、冷缓存、返回/重复进入分别验证。先定位瓶颈，复用现有缓存和合成层，禁止逐帧更新业务状态、无谓布局/解码、重复持久化。不要为了性能删除设计要求或降级视觉。

### 7.3 强制交付证据
1. 最终业务 commit SHA、build/version、设备型号、iOS、刷新率、Reduce Motion/字号、fixture、缓存条件、操作步骤、证据路径及记录时间。测试环境不一致时标注，不能混用 SHA。至少真实 iPhone 操作；模拟器录屏只能补充，不代替真机手感/性能。
2. 完整实际原生录屏：覆盖 E01–E16 的每条子路径，可按场景拆成多段但不剪去加载、中间转场、错误、返回或重试。提供可访问的 artifact/链接和时间戳索引，明确正向/反向及重复操作。不可用 HTML、生成视频、静态原型或摆拍代替。
3. 关键截图：同设备/OS/fixture 下，对照原生基线与最终候选，覆盖首页、目标日历、每日详情、全局/本内抽屉、来源 Tab、款式/模板、成页/编辑器/阅读器及异常；记录转场异常的相邻帧。未改变页面应保持原视觉。动态问题必须录屏定位，截图仅补充。
4. 性能原始证据：实际 Instruments Animation Hitches/Core Animation、Time Profiler（主线程调用栈）、内存及 os_signpost/现有 trace；至少对抽屉开合、Tab 切换、选材→款式首屏、模板预览、点击款式→首个稳定可编辑帧、返回及翻页进行同条件测量。覆盖1/12照片、30贴纸、31日月历、动态素材与模板溢出。分别报告 cold/warm、重复次数、交互端到端延迟、帧时长分布/P95、hitch 次数及持续时间、峰值内存、主线程长任务；60Hz 16.7ms、120Hz 8.3ms 是单帧参考预算而非硬性平均 FPS 指标。建议每个关键动作至少重复5次（本审查建议的最低采样量，非产品既有 SLA），与基线同条件对比；新增路径无直接基线时对照最近的原生等价操作并说明。原始 trace/log 保留，不只给汇总数字。没有测量不能给性能通过。
5. 每个 E 项独立填写：状态（通过/失败/未执行）、设备/业务 SHA、录像及时间戳、截图/trace、发现的问题 ID、严重度、修复 SHA、复验结果。一个录像可以支撑多项但必须有定位。真实体验异常即便功能断言 green 也应记录；未跑不填通过。

### 7.4 体验问题分级与最终放行
- P0：核心创作/编辑不可达、闪退、无法恢复的白屏/卡死、严重数据损坏等。发现立即阻断。
- P1：明显闪烁、跳动、转场断裂、卡顿、布局不稳定、按钮反馈或返回不合理、原生视觉语言回退、白名单外可见变更等；即使功能正确也须修复。按“入口→操作→发生时刻→期待/实际→证据→根因→修复→复验”登记，优先归并共性根因，避免逐页面打补丁。
- P2：不影响关键流程、没有明显体验回退的轻微细节；需登记，不授权扩展产品设计。
- **放行条件：** R/A/M 原门禁、现有原生 CI、E01–E16 真实体验与性能证据均满足，所有 P0/P1 修复并复验。未获取真实录屏/截图/性能证据、存在明显体验问题、仅静态审查或 CI 通过，均为 NO-GO。最终独立审查者亲自检查录屏中间帧和对照截图，不能只采信开发 Agent 的总结。

### 7.5 当前状态
本次追加为用户明确要求的验收门禁，不是实际动态验收结果，也不新增任何业务代码。E01–E16 全部 U；当前会话没有 Xcode、真机及最终候选录屏/性能 trace，不能凭源码生成或冒充实际证据。原报告 13 项问题仍保留，后续真实操作发现的体验问题按本节追加编号。
