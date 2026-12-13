# MF-20261214-TEMPLATE-TECH · 模板基础能力与日历适配技术调研（r3）
- 配套产品：[MF-20261214-TEMPLATE.md](MF-20261214-TEMPLATE.md)。日期2026-12-14；设计/源码静态调研，不是代码实施、CI或真机验收。
- 审查基线：integration/ios-v1 @ [1e1364881e7685a8014a87a44659105aada715d9](https://github.com/EvieHe/moments/commit/1e1364881e7685a8014a87a44659105aada715d9)。多次回读均为该SHA；实现前再核 HEAD/并行改动，以下行号以基线为准。main 仅维护文档。
- 实读：PersonalRoot、PersonalStore 的模板/日历、选择/手势、补槽、换期和存储调用链；MomentTemplate、StudioControls、JournalCalendarRecipe、CalendarLayoutPanel、JournalFixedLayout、PageLayoutPanel、DirectLayoutCatalog、JournalTemplateComposition、MomentTemplateTests、MF20261211CalendarTests、DirectLayoutCatalogTests；LAYOUT、CREATION、M04、MF-20261211-03、MF-20261212-01、REPAIR-HANDOFF及runbook相关规范；另查矢量/组合模板历史文档。未逐行审查全仓、实际渲染器/所有导入回调、CI日志或运行原生测试；以下静态结论及待验证假设分列。

## 1. 现有结构与排版能力对照
| 链路 | 最新普通排版 | 普通 Studio 模板 | 日历 Calendar |
|---|---|---|---|
| 定义 | JournalFixedLayout.swift 中 JournalDirectLayout + DirectLayoutCatalog；几何与候选 | MomentTemplate.swift 61–163，kind/slots/capacity/arranged | JournalCalendarRecipe.swift 5–179，kind/period/slots/labelCenter/draftTransform |
| 入口 | PersonalRoot 的直接排版组、JournalDirectLayoutLibrary（JournalFixedLayout 905+），PageLayoutPanel仍有兼容路径 | PersonalRoot.studioPanel 6364+ → StudioPicker（StudioControls 80+）→ stageStudio | studioPanel → CalendarLayoutPanel → calendarDraft，独立Start/Discard/Apply |
| 应用 | JournalDirectLayout.arranged/setting/transformGroup；store直接组事务 | studioProposal→MomentTemplate.apply→studioArranged→applyStudio | calendarProposal→calendarMedia→applyCalendarRecipe |
| 整体 | activeDirectGroup、directGroupCanvas、directSelection、位置及参数交互 | activeTemplateIDs → .multi → directGroupCanvas；templateGroupDock 6936+ | 草稿 arrangementBounds/handle；应用后与Studio共用activeTemplateIDs |
| 单体 | selectDirectObject，统一手势/对象工具；显式槽浏览才取景/换位 | 同一对象编辑器，绑定studioSlotIndex | 同一对象编辑器，calendarSlotDate及标签元数据 |
| 补充 | 直接组扩容/重新排版（N来自素材） | studioVacantSlots→beginStudioFill→fillStudioFromStage；本页素材另有fillStudioFromOffPaper | 草稿slot menu→calendarSlotImportTarget；已应用emptyPhotoFrame→通用Replace；无统一fill API |
| 保存 | applySelectionTransform、direct参数事务、保存失败preview/retry | studio独立预览/应用，填充有staged资源事务 | calendar独立草稿/应用，换期另走navigateCalendar |
| 自定义 | 旧布局recipe保存，不能混作主题 | StudioPicker AppStorage saved单值；MomentTemplate.capture + StudioPackage | JournalSavedCalendar列表及store保存/重命名/删除；定义只含recipe |

关键：布局组已有 outer bounds、配方、成员与参数语义；模板已能用 .multi 选择与同一变换函数，但缺少持久化结构变换和共同槽接口。不要把模板强制塞进 directLayoutGroup（普通组排版会改变成员结构、按N求解、可能覆盖模板装饰）；复用其纯几何、交互UI及事务，而非改写定义所有权。无槽矢量/组合模板保留自己的planner/CompositionPaper模型和现有可编辑层，不做全仓统一schema重构。

## 2. 可定位缺陷及风险（按证据强度）
| ID/优先级 | 静态证据与根因 | 复现/期望 |
|---|---|---|
| B01 P0 | 确认调用链缺口：PersonalRoot 6946–6963 adjustTemplateGroup → PaperPairGeometry.transformed → store.applySelectionTransform(4193–4236)，只写items的at/scale/angle；studioVacantSlots 3930+、fillStudioFromStage 3945+ → studioArranged 3736+ → MomentTemplate.arranged 115+ 仍从未变换recipe.slot布局，无实例transform。 | 留在夏天4槽填2→整体缩放/移动/旋转→补第3槽；目标必须随结构变换。空模板及单成员同验。 |
| B02 P0 | 确认静态分支：studioVacantSlots 3930–3940 对无studioSlotIndex且directLayoutGroup==nil的任何media，按默认frame包含中心猜占槽；studioAvailableSlots 3721+也按默认frame判断锁定障碍。 | 新模板自由导入一张覆盖空槽，仍应报告空槽；旧实例无元数据需兼容，但不能持续对新自由对象猜绑定。 |
| B03 P0 | 确认：MomentTemplate.apply 164 guard拒绝calendarSheet!=nil；Root 6415+在studio!=nil或compositionPaper!=nil禁用Calendar入口，已应用Calendar分支不展示普通Studio卡。calendarProposal 3464+以source.calendarSheet是否存在决定rebuilding。 | 普通↔日历互切，明确预览、取消零写入、确认原子替换；不能靠先解除/删除绕开。CompositionPaper等异构模板需专门适配或保护，不强制破坏旧数据。 |
| B04 P0 | 确认：PersonalStore 3616–3647 calendarProposal preservingEdits无条件恢复旧header/日期label整对象，只改文字/slot key，跨不同首日/行数会复用错误绝对坐标；日期透明度也可能恢复旧值。save 1960+虽然标记calendarGeometryEdited但分支仅用于media，且无法区分整体/局部。 | 月初星期不同、4/5/6行、填充/删除、换期后默认标签与新槽对齐；自定义文字样式/局部偏移保留，不把旧默认坐标当编辑。 |
| B05 P0 | 确认结构缺口：Studio灯下月历studioProposal 3792+的preserveLamplightGrid分支只保留既有元素位置、处理溢出、改格线rows；未按新起始星期对齐默认媒体，格线亦可能与原媒体错位。与Calendar使用不同引擎。 | 灯下月历跨月按新结构更新默认几何，保留局部覆盖及删除格线。原视觉不换资产。 |
| B06 P0 | 已见调用链差异：StudioPicker预览中media按钮仍回beginStudioFill，后者先prompt/commit并要求source.studio；Calendar草稿有完整slot menu，但已应用emptyPhotoFrame走Root 5642/6894的replace/capture。需实际复验先模板后填充、四类媒体、无模板目标及已应用空位。 | 所有状态共享fill intent，不要求先重复应用/重套，指定槽支持一致来源；无误提交。 |
| B07 P1 | 确认：selectTemplateGroup 6929要求editableTemplateMemberIDs>=2；模板group dock只缩小/放大/居中/取消，activeTemplateIDs为当前实际层；空槽不是统一结构成员。 | 空/单槽有明确结构选区，复用排版手柄和适用参数，无须虚假图片。 |
| B08 P1 | 确认：CalendarLayoutPanel 199+点击kind会初始化recipe；DatePicker统一具体日；JournalCalendarRecipe 43–48 圆形/周历周一、blue周日，与M04统一默认存在冲突。 | 按类型粒度选期；同样式换期不清参数；切样式使用目标默认构图并保留共同整体位置/适用参数，避免默默重置。旧周起始兼容。 |
| B09 P1 | 确认：MomentTemplate.capture 200+仅从已存在studioMedia生成slots且拒绝calendarSheet；普通自定义模板是单份AppStorage，Calendar另有列表；缺空槽容量/多份共同库。灯下月历capacity取days与自定义slots混合也需验证。 | 4槽填1→保存为模板→另一页仍4槽；多个模板独立；不嵌入私人素材、原始资源ID。 |
| B10 P1 | 待验证：StudioPicker caption/ornaments走metadata=true；applyStudio 3858+同期间主要更新page.studio，需核对真实layer/render是否改变（不能仅见recipe字段即判成功或失败）。另检查模板切换的旧主题ownership、局部删除状态及锁定。 | 改模板文字/装饰开关后实际纸面、导出和重开一致；不移除用户自编文字/装饰。 |
| B11 P0 | 待验证：calendarMedia 3347+从目标frame构造新层并迁移属性，需逐字段核对媒体ID、原crop、透明/动态源、艺术属性、样式继承；两条fill和swap路径易丢元数据。 | 静图/Live/静贴/动贴反复换槽/换模板/恢复；原资源、局部样式及有效crop不退化。 |
| B12 P1 | 待验证：空槽、日期文字在命中栈中可能拦截照片；Root directGroupHit 8181+按反向z与shape/alpha，日期位于媒体上层。实际小槽触控与格线独立命中需要设备证据。 | 点照片中心/日期/格线/空白时可预测；图层列表兜底；编辑空位不进入导出。 |
以上为静态源码缺口或风险，未声称设备已复现。B01–05优先做可执行最小复现；后续若最新源码已修，保留原验收并核实，不重复开发。

## 3. 最小架构方案（建议而非硬性实现名称）
以现有 MomentTemplate/Studio 模板主链为改造基座，形成一套通用模板实例与操作契约；JournalCalendarRecipe 仅作为期间驱动的模板结构生成器及历史解码来源，不再承担新作品独立编辑生命周期。保留 StudioPackage、旧Calendar JSON和原资产的兼容读取。可新增薄的 TemplateDefinitionAdapter/TemplateInstanceGeometry 值接口（名称非强制），但不可让两个adapter各自继续维护填充、预览、选择、保存链路。先用纯函数验证契约再接UI。
- Definition：kind/family/period、stable logical slot IDs、基准纸坐标、frame/angle/shape/contain、模板自有标签/格线/主题、支持的结构参数、capacity。普通固定槽可用ordinal；日历映射也按视觉ordinal而非真实媒体日期，日期key只是标签。无槽定义返回空集合。
- Instance：独立instanceID/definition reference或快照、整体相似变换 T（平移、等比缩放、旋转；明确anchor坐标）、结构参数、slot→layerID的唯一显式绑定、局部覆盖、删除tombstone、未上纸顺序。优先复用现有studioSlotIndex/calendarSlotDate/studioInstanceMember/calendarGeometryEdited/offPaperMedia；必要时加可选版本化元数据，不为抽象漂亮全量重写。使用当前实际paper逻辑坐标（340宽），不是屏幕坐标。
- Geometry：P_actual = T(P_base) + 局部覆盖（明确覆盖在模板局部坐标系或实际坐标，推荐局部；旋转/缩放不可重复）；slot frame通过同一T变换中心、角度与等比尺寸。结构重算先生成新基准，再应用T，再合成各对象的显式局部覆盖。对已有对象的单独移动写局部覆盖，整体移动只更新T和实际层一次；不要把整体变化误标每张独立编辑。实际渲染仍用已存层几何，避免为每帧重算整页。
- Selection：现有 activeTemplateIDs / directSelection / directGroupCanvas / PaperPairGeometry / object controls；结构外框来自全部有效逻辑槽（空槽也有坐标）与可编辑主题成员；无槽模板从可编辑成员得边界。整体操作要处理0/1实际成员，不能假造layer。背景和无关自由对象不动；锁定成员与结构约束冲突时限制明确，不偷偷修改。复用排版的参数控件与可用性判定，规则模板才给gap/margin；任意轮廓预设不强行套N图求解。
- Fill：TemplateFillIntent(pageRef, session/revision, instanceID, targetSlotIDs, purpose=fill/replace/swap, ordered media) → 当前通用选择与 StagedLayoutMedia → 验证目标尚有效 → 根据实例实际槽几何安排媒体 → 原子提交。已占槽/超容量给可理解恢复，补入不重排旧成员。统一直接从本页素材区恢复、相册/相机/收藏；保持原ID、源文件和适配crop。替换和交换不是普通导入；普通导入永远自由。空槽作为编辑overlay，不落伪媒体；历史emptyPhotoFrame允许读，逐步兼容。
- Occupancy：显式 binding 为唯一事实，独立移动保持绑定，解除/删除显式释放。锁定自由对象只是空间约束（如确有交叠风险提示），不是自动占槽。仅在明确旧版识别路径允许空间推断，并标记低置信；不能凭位置将新自由对象纳入模板。
- Period：同一适配器求新基准slot/label/weekday/grid，按视觉ordinal迁移，超容量进入offPaperMedia，恢复容量时只填可恢复空槽，不抢占手工填入的新项。日期标签样式与几何覆盖分别记录；默认内容更新、手改内容保留、删除tombstone保持，格线独立layer不重复生成。原日历算法可复用为配方生成器，统一输出通用模板结构；新作品统一应用、补槽、整体及单体编辑、期间更新事务。灯下月历保留原布局与装饰，不强行套成Blue hour。
- Ownership：新实例主题自有背景/文字/装饰需显式身份；换主题从不可变baseline建立proposal，仅替换旧主题所有内容及显式参与媒体；自由组/文字/锁定层不动。背景被用户替换后的归属明确。避免先写detach再apply造成半提交；普通↔Calendar在同一proposal中转换并清理旧元数据。
- 保存：复用 PersonalStore.write、Self.save、validateNotebook、withDurableLayoutFiles/withDurableMediaFiles、staged资源、pendingDirectSave/commitEditorProposal。所有失败均保留旧成功状态与可重试意图；滑杆/手势在内存preview，完成一次历史；读/导出flush有效提交；显式主题替换取消零写入。新建仍沿CREATION临时会话/目标归属，不提前落页。
- 自定义库：统一列表外观和基本CRUD，允许内部payload按family分支，优先复用savedCalendars/StudioPackage及AppStorage旧单值的兼容迁移；不迁移私人媒体。保存结构包含空槽与主题，不复制页面的媒体ID、私人资源或默认未经选择的用户文字。检查背景资产导入/导出合法性及现有包校验，不绕过。

## 4. 文件/函数实施地图（先核最新并行改动）
| 文件（App/） | 建议 |
|---|---|
| MomentTemplate.swift | 保留定义、arranged、资产；将基准slot与实际slot明确分离，capture保空槽和结构；灯下月历保留视觉。 |
| JournalCalendarRecipe.swift | 保留期间计算和四套原配方；适配统一槽接口，校正周起始/标签锚点；不读素材时间。 |
| PersonalStore.swift | 优先修B01/B02：统一fill、swap、occupancy与实际槽geometry；更新applySelectionTransform/save区分整体与局部；studioProposal/calendarProposal共享互切与换期契约；保留staged事务。尽量将纯逻辑提取出大文件。 |
| PersonalRoot.swift | 复用现有directSelection、group canvas、pair routing、object dock、selection/gesture/viewport；统一template preview/fill intent路由；控制大View/inline footprint，勿再堆嵌套state。 |
| StudioControls.swift | 统一模板卡片、分类、容量、期间、fill入口；当前StudioPicker作为复用基座，分离轻量子View。 |
| CalendarLayoutPanel.swift | 仅提取期间控件/日期配方相关能力；新作品删除独立Start/Assign菜单及独立草稿编辑入口，统一走模板主链；旧作品兼容读取直至无损转换得到验证。 |
| JournalFixedLayout.swift / PageLayoutPanel.swift | 复用最新JournalDirectLayout几何/库UI以及通用spacing/position控件；旧PageLayoutPanel仅取经过核实的共通部件，不恢复已淘汰的普通排版Apply。 |
| JournalTemplateComposition.swift / vector相关 | 保留原有无槽/多区段生成及导出，接统一发现及普通对象编辑；不做容量型重写。 |
| StudioPackage.swift / archive/export/render/schema | 实施前追完整调用链；新增元数据可选Codable，保留备份、复制、阅读/静态动态导出及资源清理；空槽overlay不渲染。 |

## 5. 兼容与迁移
- 老作品读取即保持原几何和原始媒体。若无实例T，默认实际层为权威；以有充分证据的多个绑定点推断共同变换仅作为兼容建议，不能把旧手工移动当成组变换。低置信保持当前画面，允许显式「调整模板布局」预览并建立新基准；不静默重排。新作品在首次使用时直接写显式绑定和实例变换。
- 已应用模板0/1实际成员的边界、历史空frame和已删除标签格线的缺失含义要区分。旧缺失所有权无法安全判明时保留不确定对象，禁止位置猜测删除。跨页复制重映射instance/layer IDs而不复制源大文件；资源可达性包含offPaperMedia。
- 与CREATION共享入库/临时page、TEXT共享选择/双指/样式、LAYOUT共享直接编辑参数、历史修复共享格线/锁定/备份。不改并行范围的产品合同；冲突按最新获批文档与实际代码核查，保留已有回归门禁。必要时仅在依赖点协调，不停止独立开发。

## 6. 测试策略及现有测试证据
已读到测试（存在≠运行成功）：
- MomentTemplateTests：testTemplateCapacityRoundTripPreservesAuthoredCropAndMediaIdentity、testOrdinaryImportOnTemplatedPageDoesNotConsumeSlots、testPortableRecipeDoesNotExportMedia、testDirectGroupTransformPreservesObjectsAndOppositeAnchor、testDirectGroupStructuralParametersAndSelection、testPhysicalPairOwnershipAndCombinedObjectTransform、testLamplightPeriodKeepsAuthoredPlacementAndDeletedGrid、testDirectEditAtomicFailureRetryHistoryAndBackup、testDirectOuterBoundsTracksWholeGroupScale等。
- MF20261211CalendarTests：testRealDateSlotsAndStableAnchorsAcrossTimeZones、testCalendarSaveReplaceUndoAndFrozenDateLabel、testCalendarDraftCustomShapeKeepsDateAnchorsAndIdentity、testNonemptyCalendarRebuildPreservesAuthoredLayersAndVisualMediaOrder、testCalendarAssignsAndPersistsRealDynamicStickerMedia、testCalendarAssignmentPersistsAndKeepsVisualSlotsWithoutDuplication、testCalendarRebuildSwapsOccupiedSlotMediaWithoutDeletingEitherItem、testPeriodNavigationRetainsEditedMediaAndDeletedHeader等。既有日代表测试只保留真实首页业务，不把视觉日历再绑定日期。
- DirectLayoutCatalogTests：参考库几何、留白/形状、贴纸缩放回归。保留原断言语义，迁移冲突的旧入口测试。

新增/扩充矩阵（名称建议，非已经提交）：
| 测试组 | 核心断言 | 产品验收 |
|---|---|---|
| G1 TemplateInstanceGeometry | 多纸幅×0/1/N已填×平移/缩放/旋转/边界；实际slot与渲染几何吻合；固定对角；自由/锁定隔离 | A12–20,A26 |
| G2 FillTransaction | 批量/指定、混合静/动资源、空/满/超容量、自由重叠、删除/换位/替换、撤销、迟到回调/磁盘失败；唯一绑定和ID、资源清理 | A07–18,A29–30 |
| G3 PeriodGeometry | Gregorian首日、28/29/30/31天、4–6行、跨年周/年、时区、标签默认/手改/删、格线删、T及局部覆盖、溢出恢复不抢槽 | A21–26 |
| G4 TemplateTransition | 普通→Calendar→普通、4→1→4、无槽/矢量、显式参与媒体、锁定/自编内容、取消零写入、旧作品保持 | A01–06,A20,A29 |
| G5 PortableDefinition | 0/1/N填充的固定容量、多个模板CRUD/复制、旧单值兼容、包安全与私人素材隔离 | A27–28 |
| G6 Native/UI | 从各入口完整操作A01–32；真实触摸/纸面、手势竞争、选中、填充/导出、错误重试、视觉/动效/可达性/小屏、≥5动态素材；Release冷启动及栈预算 | A01–32 |
- 几何可用本地纯Swift或原生单测快速验证；不以摘录/模拟代替完整模块。原生测试应直接调用实际实现；用实际照片/Live/贴纸和静/动态导出帧对比，不只检查accessibility ID。
- 交付严格遵循runbook最新门禁：不为文档触发CI；独立开发先完整、后同源集中回归；个人内测遵守实时安全门禁、最新候选及现有发布流程。记录具体SHA/Run/Job/设备，未执行不算通过。

## 7. 实现顺序和技术取舍
S1（普通模板基座，阻塞后续）：复现B01/B02/B07，建立instance几何/绑定契约，补槽与整体调整共用实际slot，含空/单槽及事务、兼容；完成G1/G2基础。
S2（通用模板体验）：统一入口与preview/fill/replace/swap、工具栏和结构参数、模板库，修B03/B06/B09/B10；先验证普通模板端到端，再适配日历。独立UI和测试可并行。
S3（日历特有逻辑）：B04/B05/B08、日期/格线独立与容量恢复；日历配方生成统一模板定义，复用S1/S2完整实例与操作链；四套r6+灯下月历逐一真实视觉核对。若现有资产/授权字体不完整明确缺口，不以替代样式冒充。
S4：集成与全链路验收A01–32、原生CI及个人内测；不删旧入口行为测试直至新路径等价。文档中发现的疑点由实施者独立评估合理性，已修/不成立记录证据。
- 明确不做：第三套日历引擎、重写通用编辑器、强行合并所有schema、全量历史数据迁移、将空槽伪造成媒体、普通导入自动填槽、绑定素材真实日期、擅改已确认视觉或全局手势。
- 尚需实施时调查：完整媒体属性保真/渲染导出调用链、StudioPackage/归档字段、最新CREATION并行提交、CI原始结果及原生设备复现。没有运行结果，当前实现/验收百分比不作虚构。

## r2 架构收敛决策
原始 M04 已有 MomentTemplate.kind.lamp，capacity=days，slot(i)按月份生成几何，lamplightGrid生成独立格线；placeFixed仅实例化已提供的fixed层。内置日期文字和部分主题装饰实际上由StudioArtwork.drawMarks绘制，不是独立对象；这证明动态槽位可以直接由模板结构表达，但不证明现有模板已支持可编辑日期。当前 MomentTemplate.kind 仅三种且 CalendarRecipe 四套单独存储/编辑，才需要此次通用模板改造。推荐实现为「模板定义（固定/期间驱动）→同一实例→同一预览/填充/编辑/保存」，而非「Studio 和 Calendar 两套并列运行时 + 公共UI」。日期计算代码无需重写；将其输出的基准槽、日期标签、标题/格线描述转为通用模板结构，期间变更统一在实例事务中重算。可使用带family/period的版本化可选payload或复用现有字段，实施者选最小安全方案；历史 calendarSheet 仅保留读取/无损转换兼容，不强行全量迁移、不删除原资源、不牺牲原有可编辑日期与动态媒体能力。验收需证明新建日历不再走 CalendarDraft/CalendarLayoutPanel 的独立编辑状态、普通与日历补槽调用同一事务。原文如有仅建议两套并列适配的表述，以本节为准。

## r3 追加源码交叉审查：直接模板化的实际障碍（同基线）
- B13 P0：MomentTemplate.swift 301–409 的 StudioArtwork.drawMarks 将灯下月历月份、星期、日期及Summer/Coast部分文案、线条直接画进Canvas；StudioArt.swift 35+ StudioMarks调用foreground=true且allowsHitTesting(false)，PersonalRoot.swift 5090+将其覆盖纸面。它们不是items里的可独立编辑元素，也不会随activeTemplateIDs整体变换。不能仅将四个Kind塞进MomentTemplate并照搬Canvas绘制。共通模板结构需区分不可编辑底图与可编辑前景；将需独立编辑/删除/整体变换的日期、标题、装饰实体化为带来源标识的PersonalLayer，避免旧Canvas重复绘制，旧作品仍保持原样直至显式安全转换。灯下格线已有真实layer，不能重建第二份。
- B14 P0：StudioPackage.swift 4–26 的studioFixed明确排除calendarHeaderRole/calendarLabelDate；extrasValid又以studioFixed清洗结果判定fixed合法性。MomentTemplate.capture也拒绝calendarSheet。这是日历保存为通用模板的真实阻碍。应以结构化日期角色/生成配方保存，不把页面真实ID或私人素材序列化进模板；新日期从模板实例生成，导入/导出兼容校验需同步修改。仅解除guard不够。
- B15 P0：PersonalStore.swift 3347–3440 calendarMedia以slot为基底并从source.effectivePhotoCrop算新replacementWindow后写crop，而MomentTemplate.arranged 115–163明确保留原始crop、由渲染适配。连续不同槽比例切换可能累积裁剪（静态风险，需回归证明）；统一fill用原始源空间裁剪契约，不以现有日历copy字段路径为真值。另4045+ swapLayoutSlots的两照片分支没有显式迁移媒体ID（calendarMedia返回slot基底），是否与新交互使用的函数一致须追实际调用并复验；不要把遗留API存在当活跃bug。
- B16 P0：PersonalPage.studioMediaCandidates（469+）包含retainedItems中所有未锁定照片/贴纸；studioProposal默认participating=nil时候选覆盖全部，stageStudio 8914+不传participating。而最新appendCreationMedia 2612+已有显式participating=新素材∪已有模板成员，并通过studioProposal传入；应优先复用这条改良路径，将「用户显式参与」传到统一入口，避免重新套模板误收自由媒体。appendCreationMedia的template参数当前是MomentTemplate?，直接扩展其定义能力比新增日历创建入口更符合现有创作管线。
- 最小决策：先完成MomentTemplate主链的动态定义/实例几何、稳定槽绑定和真实可编辑前景，再将JournalCalendarRecipe.slots/title/subtitle等输出映射为通用定义（保留周期算法）。日历新建直接复用appendCreationMedia/统一模板预览，后续补槽复用同一fill；兼容旧calendarSheet/Studio Canvas作品。不要复制整套CalendarProposal，也不直接丢弃日历已支持的可编辑文字和动态资源。以上新增4项计入原T01–12/A01–32，不另开专项。原生、导出渲染与设备证据仍未执行；源码读到的缺口和风险不等于已真机复现。