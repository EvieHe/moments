# Moments Release 1.0 — 串行集中交付总纲
2026-12-16，产品负责人已批准。此文件为本批任务编排和交接入口，不替换 AGENTS.md、现有 Runbook、原产品契约或正式发布门禁。

## 1. 目标与事实基线
首条宠物 Demo：普通小猫照片轻松变成一本会动的专属手帐。真实用户第一次创作即获得漂亮作品；首版稳定、流畅、有统一质感。日历、咖啡、圣诞分别用于后续宣传；不追求所有模板同等精修。
- integration/ios-v1: 961bcffca60478a076a3948be2eae968cbb6221e。
- feat/creation-flow-v4: 374f2f113000e07d0a35700ed8db4c510f003753，领先主开发21个提交、落后0；继续此已有候选，不建立V5或新发布分支。旧性能/视觉专项已在主开发祖先中。每阶段开工重新核实 refs、在途 owner、实际 diff；若变动，协调者先整合并记录新的准确基线。
- 设计契约 28928c7；读取 moments-personal/docs/creation-flow-v4/{ACCEPTANCE-AND-HANDOFF,FINAL-INDEPENDENT-ACCEPTANCE,FINAL-VALIDATION-LEDGER}.md；按需定位 MASTER-ACCEPTANCE.md、notebooks-v1、editor-v3 文档；模板遵守 main:docs/moments-template-production.md。
- V4 业务候选 d62da33 的历史全量 [49798740080](https://github.com/EvieHe/moments/actions/runs/49798740080)：Native build、Device SDK、Release cold-start 成功；[UI-3](https://github.com/EvieHe/moments/actions/runs/49798740080/job/153468958433) 29项执行3失败，其余UI分片取消，Full gate skipped。不得当作当前候选已全绿。失败 testPaperImportShowsBothModesWithoutSecondPickerAndCancelIsZeroWrite → S1；testReaderEditorWorkspaceKeepsSamePaperAndNoChromeSeam → S3；testSelectedCalendarDayShowsFivePhotosBelowCalendar → S4（若根因为滚动状态，S3负责，S4复验）。
- 用户录屏现象：相机/空白/排版完成及替换闪退；历史日期回到今天；贴纸提取后布局或部分模板点击不生效、部分成功；预览与成品不同、默认定位不佳、动效丢失；抽屉死白、贴纸底色过深、视觉割裂。现象不是已确认根因。S1优先从实际日志、公共事务与选款状态排查。

## 2. 统一研发契约
唯一业务代码写者，S1→S2→S3→S4→S5。前一阶段业务补丁完成、自检并提交后，下一阶段以其精确SHA接续；无需等待全量CI。测试/日志分析/独立审查可并行且只读业务代码；CI失败归当前写者或协调者安排，禁止上一阶段Agent返回并发修改。每阶段开工、交接核实HEAD；禁止force push、重复实现、覆盖未整合改动。交付协调者遵守 main:docs/moments-loop-state.json 现行 direct owner；不恢复停用的自动任务。
开发候选暂用已有 feat/creation-flow-v4；仅满足原合并门禁后由唯一协调者合入 integration/ios-v1，后续沿实际产品主线，绝不并行维护两个产品分支。main只存协调文档。按Runbook使用 [skip ci] 中间检查点及必要定向CI，最终精确业务SHA全量CI。日常交付默认给本地验收 SHA，仅用户明确要求时按现行安全门禁配对内部TestFlight；只请求最新，去重并安全替换排队构建。不得降断言、删用例、跳过已知失败、绕过签名或以旧SHA冒充通过。
保护V4信息架构、既有原功能及正向反馈（分类切换、相机流程、制作贴纸收藏、goodnight成品、双图排版）。不增加无价值入口、文案、确认、等待。只修公共根因或针对性缺陷；不建平行Store/模板引擎/渲染体系。代表作惊艳，其余正确可用。非阻塞问题记录延期；现有硬门禁及影响核心体验的P0/P1不得延期。记录用户路径、操作步骤及UI/动效影响。
证据分级：实际日志/测试、实际设备/截图录屏、静态推断、未执行；分开记账。阶段定向验证不重复完整V4审查，不用未执行冒充通过。局部定向CI在途可交接，但已知阻断当前阶段的失败须有修复或明确依赖；启动下一阶段不等全量队列。最终独立验收保留R01–10、A01–25、M01–16、E01–16及其他原门禁。

## 3. 阶段边界与完成标准
### S1 创作稳定性与功能正确性
所有权：JournalCreationFlow、JournalNewPageImportFlow、PersonalStore创作事务、PersonalRoot创作路由、JournalFixedLayout必要正确性及相关测试；不做模板美术、通用渲染和首页视觉。
- S1-01 多入口闪退：相机/相册/空白/排版/替换，查实际崩溃栈、保存/成页/退出公共链路；原子写、幂等提交、取消零写入、失败保留草稿、过期异步隔离。无日志须标未证实，不能推定同根因。
- S1-02 日期、目标手帐、目标页、跨源顺序及容量、后台/权限/重试；历史日期记录不回今天；月历导出和已有页追加、溢出恢复保持旧语义。
- S1-03 提取后选款无响应：确认成功1/2/3/12贴纸及部分失败；追踪 styleFromSubjects、refreshStylePreview、busy/inputSettled、styleFreeAvailable、creationTemplateSlotPlan、submitCreation，区分准备中、适配失败、提交失败。复用已准备素材，统一可执行状态，合法款式点击一次即用；明确现有轻量反馈，不添加操作步骤，不为掩盖错误延时。保留素材和动效，溢出进入tray。
- S1-04 实际UI-3取消导入断言及原独立审查未关闭的事务/上下文问题；核查修复已有实现而非重写。相关 issues #13/#14/#15 开工核实最新状态，避免重复修。
交接：定向测试覆盖上述真实路径、迟到回调、取消零写、重复提交、日期/月历、部分提取失败；相关已知行为失败处理；记录真实崩溃证据及缺口，提交业务SHA和测试/CI证据。模板外观留S2，后台渲染优化留S3。

### S2 模板成品质量
基于S1交接SHA。所有权：现有模板定义/槽位/实例化/预览及必要Store模板域、布局几何、替换逻辑；不改创作路由与通用渲染实现。
统一照片/透明贴纸/通用槽、alpha宽高比、contain/crop、位置/尺寸/层级、空槽与overflow、动效/编辑能力继承；预览、编辑、阅读消费同一计划。空槽保留经授权且属于模板设计的默认装饰或自然隐藏/待填；禁止把目录展示样例暗中写入用户作品，示例照片策略以SOP和批准契约为准。替换保持槽位设计，不污染素材库。
代表性模板优先从现有宠物（Breaking Mews、A Very Busy Day、goodnight/moon notes）、咖啡、圣诞各选可用高质量款；只改实际偏差，其他模板正确可用。遵守现有SOP与字体/资产授权，禁止用临时占位冒充成品。
交接：真实预览/编辑/阅读并排截图，1/多张、混合、少于/超过容量、替换、取消/撤销、动效描述及几何一致性定向验证；提交SHA、代表模板清单、证据和延期项。

### S3 渲染性能与交互动效
基于S2 SHA。所有权：JournalMotion、JournalPaperPreview、JournalPreparedRaster、JournalThumbnailLoader、NotebookAuthoredArrival、NotebookBrowseGeometry/Motion、NotebookEnvironmentTransition、NotebookPageStrip、StickerContourCache及PersonalRoot浏览/转场、Store缓存域；不重写创作事务及模板语义。
打开封面/手帐、翻页、全屏、进入/退出编辑、创作完成转场、首次到页独立素材出现动效及后续晃动；保持跟手性、纸面几何、素材裁切、原导出质量。优先现有原生滚动/合成层、预取缓存与细粒度更新，避免重复解码/逐帧布局。修背景接缝CI失败；每日贴纸居中若属滚动根因在本阶段修并交S4复验。
交接：同设备/同fixture/同OS冷/热前后对比，记录帧耗时p50/p95、hitch、内存、打开/转场耗时；60Hz 16.7ms/120Hz 8.3ms作参考，不以静态代码推断帧率；真实录屏、定向原生回归与SHA。没有设备/trace须明确缺口。

### S4 视觉统一
基于S3 SHA。所有权：公共主题/材质/控件、HomeVisualGeometry、PersonalRoot视觉层、创作抽屉与分类外观适配；不调整V4信息架构、状态机、事务或已稳定的转场逻辑。
统一抽屉、玻璃层次、颜色/对比度、贴纸背景、分类、首页logo及视觉层级，保持安全区与无障碍。修每日贴纸居中回归（若S3已修则复验）。保留已认可的设计，不逐页重新装修、不新增说明文案。 
交接：同主题/亮暗/不同背景/窄屏关键截图、原路径步骤无新增、无白条/接缝/黑色玻璃退化，定向回归与SHA。

### S5 集中验收与发布
基于S4 SHA，独立验证者先只读验收，唯一业务写者集中修阻塞P0/P1，不另开重构。真实黄金路径：干净启动→相册/相机/贴纸→选择款式→保存→替换/编辑→返回目标日期/手帐→打开/翻页/全屏→重启数据一致；覆盖空白、月历、历史日期、取消、失败恢复、全部旧入口。核心路径连续10轮无闪退/丢失/重复写；无明显闪烁、白屏、跳动、卡顿。宣传Demo只展示普通小猫照片→贴纸→漂亮模板→会动的手帐→翻阅，不代替全量门禁。
按现行Runbook冻结唯一业务SHA，集中原生全量、Release安全、独立实际体验验证、现有门禁及真实设备性能；默认交付可检出的本地验收版本，仅明确要求 TestFlight 时交最新包并核实际上传与 Apple 可安装资格，用户真机结果独立记账。未经授权不对外发布。未执行、失败或阻塞不能标通过，NO-GO直到正式门禁全部满足。

## 4. 单一交接记录（阶段负责人原地更新，保留历史）
| 阶段 | 输入SHA | 输出业务SHA | 定向验证/Run | 未关闭/依赖 | 状态 |
|---|---|---|---|---|---|
| S1 | 374f2f113000e07d0a35700ed8db4c510f003753（开工复核） | — | — | 录屏根因及CI取消导入待修 | READY，待实际Agent认领 |
| S2 | S1输出 | — | — | S1 | WAIT |
| S3 | S2输出 | — | — | S2 | WAIT |
| S4 | S3输出 | — | — | S3 | WAIT |
| S5 | S4输出 | — | — | S4 | WAIT |
每次交接：branch、精确输入/输出业务SHA、文件/接口变化、需求ID、真实验证分子分母及链接、失败/未执行、剩余项归属、产品路径/步骤/UI变化、CI与发布状态、下一阶段可开工条件。文档提交SHA与业务SHA区分。下一Agent先读取本表和最新实际HEAD；不以聊天概述代替仓库证据。无需新增审批层。

## 5. 独立Agent启动提示词
### S1
你是Moments阶段一唯一业务开发负责人。接管EvieHe/moments已有feat/creation-flow-v4，先读main:docs/moments-release-1-serial-plan.md、AGENTS.md、Runbook及V4设计/验收台账，复核HEAD、认领与CI原日志。完成S1-01~04：多入口闪退/保存/退出、异步生命周期、日期月历及目标上下文、取消零写、贴纸提取后选款无响应。基于真实日志和复现修公共根因，保护V4信息架构；不改模板美术、首页、通用渲染。不等待全量CI，执行必要定向验证、提交并回读，原地更新交接表的精确业务SHA、证据、缺口。不要擅自合并或发布；交接S2后停止业务写入。
### S2
你是Moments阶段二唯一业务开发负责人。阅读main:docs/moments-release-1-serial-plan.md、AGENTS.md、Runbook、模板SOP及S1交接，基于其准确输出SHA接管同一候选。统一现有模板素材类型、槽位几何、定位、空槽、overflow、替换和动效继承；预览/编辑/阅读一致。优先宠物、咖啡、圣诞代表款，其余正确可用；不重做创作信息架构及通用渲染。按真实截图、定向回归提交SHA、证据、剩余项，更新交接表后停止写入，交S3。
### S3
你是Moments阶段三唯一业务开发负责人。读取总纲、AGENTS.md、Runbook、浏览/性能文档及S2交接，以准确SHA接管。实测定位打开手帐、翻页、全屏、编辑进出、创作完成及素材动效热点；复用已有原生合成层、缓存和预取，修复实际背景接缝等回归。保持原功能、几何及模板语义；不牺牲动效或清晰度。提供同条件前后trace、帧耗时、hitch、内存及录屏，未测如实记载。定向验证、提交并更新交接，交S4。
### S4
你是Moments阶段四唯一业务开发负责人。读取总纲、AGENTS.md、Runbook及S3准确SHA交接。通过公共主题、玻璃材质、控件与视觉层级统一抽屉、贴纸分类及首页品牌感；保护已认可设计，不更改V4信息架构、不新增步骤/文案、不触碰事务和渲染契约。复验每日贴纸居中、亮暗背景、窄屏、安全区和跨场景连续性。提供真实前后截图、定向回归及准确SHA，更新交接，交S5。
### S5
你是Moments最终独立集成验收负责人。读取总纲、AGENTS.md、Runbook与S1–S4交接，锁定准确候选；不信任自评。按黄金用户旅程、宠物宣传Demo及原R/A/M/E门禁检查实际操作、崩溃日志、截图录屏和性能；集中安排唯一写者修P0/P1，非阻塞延期。冻结最终SHA，按原门禁全量原生CI及安全验证，交付本地验收 SHA 并核真机结果。仅明确要求内测时由唯一协调者发布最新内部 TestFlight 并核 Apple 可安装状态。不得虚报、降断言或未经授权对外发布。更新最终证据及GO/NO-GO。
