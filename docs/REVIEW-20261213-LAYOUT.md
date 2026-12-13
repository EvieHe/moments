# 墨漫 Moments · 自动排版与纸面编辑独立 Review
- 日期：2026-12-13；状态：独立静态审查意见，待接续 Agent 复核，不是已确认缺陷台账或新增产品规格。
- 原始批准需求：[MF-20261213-LAYOUT.md](./MF-20261213-LAYOUT.md)（L01–L07、A01–A28）；工程约定：[moments-agent-runbook.md](./moments-agent-runbook.md)。
- 产品分支：integration/ios-v1，PR #9。审查起点 f83bdf5245ea146777d76fb9e9a0b1d9be4bdde3；审查期间核对新增组拖动回调拆分，产品代码冻结点 [e112be4](https://github.com/EvieHe/moments/commit/e112be445b9ef753a614f834508e088c4597ef2e)，当时最后核对 HEAD ed07a8b47f05f388aa9f5af616f80036aa472e30（发布请求，不是额外产品修改）。接手必须重新读取实时 HEAD，不要直接以旧 SHA 修复。
- 当时 CI 49060067522 cancelled；新候选 [49060788462](https://github.com/EvieHe/moments/actions/runs/49060788462) in_progress；不是当前状态保证。
- 范围：实际阅读需求正文、主要实现相关函数、关键单元/UI 测试和新增差异；未逐行审遍全仓、未完整审计导出渲染链、未执行 iOS 原生测试或真机/性能验证。源码机制与实机缺陷区分；不以其他 Agent 的完成结论代替证据。

## 1. 给接续研发 Agent 的说明
本文件是独立 reviewer 的参考意见，不是必须逐条照做的修复清单。你有独立判断权：先读原需求及最新代码，沿真实用户路径自行评估每条发现是否成立、严重程度是否合理、是否已被并行提交解决、建议是否有副作用；也主动发现本文件遗漏的缺陷。原需求及用户最新明确决定优先于 reviewer 的方案。不要为满足 review 数量做无意义改动或重构；不要把风险假设当作复现事实。
对确认属于已批准需求的缺陷，结合现有工程约定自主选择最小充分修复或更合理方案，实际开发、提交与验证；对于不成立、已修、需实测、涉及新增产品决策或暂缓的项，给出代码/测试/产品证据与理由。无需机械采用本文优先级、实现建议或验收设计。保持并行去重、单产品分支及既有交付流程。本文不授权扩大功能范围、绕过 CI 或合并 PR。
建议用稳定编号在本文末尾复核记录回写，不覆盖原始发现；如有既有故障台账，复用其索引，不另造重复的执行流程。

## 2. 六维总体判断
| 维度 | 静态审查结论 |
|---|---|
| 功能完整性 | 七模块已有主要实现，但导入直达、混合缩放、异常恢复及旧作品兼容有待复核 |
| 代码质量 | 部分错误静默吞掉；根视图膨胀；测试需要覆盖真实组合路径 |
| 架构合理性 | 独立 layer 为事实来源、逻辑组不合成图、原子持久化及版本保护方向正确；选择与预览状态未完全收敛 |
| 实现合理性 | 候选/提交输入不一致；变换约束、形状恢复、间距语义存在疑点 |
| 产品设计 | 导入即成品、普通布局与模板分离正确；不应让用户学习多套操作语义 |
| 用户交互 | 手势竞争、慢速拖动、小屏、辅助功能、流畅度尚待实机验证 |

共 19 条候选发现（高 7、中 9、低/长期 3），不是 19 个已复现 bug。无已确认 P0 数据丢失或崩溃结论；也不能据此排除 P0。以下源码路径均相对 moments-personal/，行号为冻结点附近定位，最新版本以函数名为准。

## 3. 高优先级候选 P1
### P1-01 混合贴纸组可能无法缩小（L01/L03/L05）
- 类型：源码机制明确，具体素材复现待验；关联 A02/A09/A27。
- 依据：[JournalFixedLayout.swift:640–645](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/App/JournalFixedLayout.swift#L640-L645) placed 对密集贴纸缩小 templateStickerBaseEdge 并将 scale 固定 0.25；[PaperBoardGeometry.swift:231–255](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/App/PaperBoardGeometry.swift#L231-L255) 与 JournalFixedLayout.transformGroup 以 0.25/displayScale 为下限。当一成员已达 0.25 时，共同最小因子为 1。
- 影响：自动布局可成功，但整个组可能无法再缩小，滑杆/双指/角点受阻。
- 建议：核实真实可见尺寸约束与内部 scale 表达，避免单一成员的内部表示不必要地冻结整体。勿简单移除安全下限。
- 复验：密集布局含透明贴纸，尝试整体缩小、平移、撤销，核对可见几何与资源身份。

### P1-02 可见候选与真实排版可行性不一致（L02/L03）
- 类型：源码确认输入不一致，具体失败待测；A05/A06/A10。
- 依据：[JournalFixedLayout.swift:582–592](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/App/JournalFixedLayout.swift#L582-L592)、[695–739](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/App/JournalFixedLayout.swift#L695-L739)、[754–790](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/App/JournalFixedLayout.swift#L754-L790)。candidates/缩略图使用默认纸幅留白及间距，reflow 使用实际组大小、margin/gap 和素材约束。
- 影响：缩小组或调大间距后，候选仍可点但提交可能失败，缩略图也不能准确表达实际效果。
- 建议：候选、缩略图、提交复用同一实际输入与可行性结果（例如轻量 LayoutPlan；不要求新增类）；不可行项过滤或解释。
- 复验：5/9图缩小组并提高间距、连续切10个比例/候选，实际槽数/边界与预览一致。

### P1-03 大小滑杆、双指、角点约束不一致（L03/L05）
- 类型：源码确认两套约束；A09/A10。
- 依据：[JournalFixedLayout.swift:836–864](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/App/JournalFixedLayout.swift#L836-L864)、[PaperBoardGeometry.swift:226–267](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/App/PaperBoardGeometry.swift#L226-L267)、[PersonalRoot.swift:4115–4116](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/App/PersonalRoot.swift#L4115-L4116)。前者额外限制单次因子 0.25–2.5；后者按成员 scale 推导；滑杆的 fraction 以留白后预算衡量，而手势约束实际纸边。
- 影响：不同入口可能达不到相同大小，滑杆回显可能截断手势结果。
- 建议：共享几何约束及尺度映射；区分允许位置与尺寸预算，避免双重缩放。
- 复验：三种入口交替调整至相同合法尺寸，比较所有成员坐标、间距及历史。

### P1-04 默认相册导入仍可能需要额外决策（L01）
- 类型：源码确认默认分支；产品意图需复核；A01/A02/A27。
- 依据：[PersonalRoot.swift:9301–9336](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/App/PersonalRoot.swift#L9301-L9336)、[1322–1335](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/App/PersonalRoot.swift#L1322-L1335)。多图默认 !keepRaw 路径进入 JournalPhotoBatchChooser，单图默认进入 openPhoto。显式 originals/keepRaw 路径应独立核对，不能推断所有入口都存在该问题。
- 影响：普通导入可能不能选完即见排版，单图、多图默认流程不同。
- 建议：评估默认照片直达与显式取贴入口是否能同时满足原需求；保护墨漫核心照片取贴体验，不擅自删除。
- 复验：相册、相机、收藏各自的普通导入和取贴意图，1/5图、取消零写入。

### P1-05 重新选择布局缺少手工几何覆盖提醒（L02/L03）
- 类型：源码确认当前动作重置角度与外框；A06/A24。
- 依据：[JournalFixedLayout.swift:622–655](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/App/JournalFixedLayout.swift#L622-L655)、[PersonalRoot.swift:4078–4095](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/App/PersonalRoot.swift#L4078-L4095)。placed 清零角度并重建框；候选选择未见检测/提示明显手工几何覆盖。重排行为本身符合需求，缺口在提示及可预期性。
- 影响：用户独立微调后尝试另一版式，会突然失去此前构图。
- 建议：适当检测显著覆盖，轻量提示且可撤销，不重新引入普通 Apply/强制确认。
- 复验：手工旋转/移动后切版式，明确行为，Undo 恢复准确构图及身份。

### P1-06 慢速整体拖动与长按换位可能混淆（L02/L05）
- 类型：手势风险，真机待验；A07/A08/A18。
- 依据：[PersonalRoot.swift:6956 起](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/App/PersonalRoot.swift#L6956) directGroupDrag/updateDirectGroupDrag/endDirectGroupDrag 通过首次达到5pt时已过去0.35s判断换位，不是独立长按成立状态。
- 影响：缓慢拖组可能误成换位；长按没有在成立时明确反馈。
- 建议：实际验证后再决定是否以互斥长按/移动状态或既有识别器解决，不引入新手势竞争。
- 复验：正常、慢速、轻微抖动、停顿、长按再拖、取消、第二指迟到。

### P1-07 真实跨图双指集成验证缺口（L05）
- 类型：测试覆盖发现，不是已证实手势 bug；A15/A16/A18。
- 依据：[PersonalNavigationTests.swift:1962–1985](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/UITests/PersonalNavigationTests.swift#L1962-L1985) 旧测试名保留、实际改为同图双指变换对象；注释称跨图视口由 router 单测覆盖。[MomentTemplateTests.swift:327–354](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/Tests/MomentTemplateTests.swift#L327-L354) 为逻辑几何/所有权测试。需确认全量其他测试是否已补等价物理覆盖。
- 影响：单测不能证明实际 UIKit/SwiftUI 触点坐标和竞争正确。
- 建议：保留同图新语义，补真实跨图/空白、第二指迟到、一指先抬、三指、取消；自动化无法精确合成触点时记录真机方法与证据，不伪造测试通过。

## 4. 中优先级候选 P2
| ID/需求 | 依据与影响 | 建议及复验 |
|---|---|---|
| P2-01 L03/A11 | [JournalFixedLayout.swift:823–825](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/App/JournalFixedLayout.swift#L823-L825) members 排除 locked；PersonalRoot:4081–4083 重排阻止有锁成员，整体变换却仅作用于未锁项。可能让用户误以为整组共同移动。锁定保护本身正确。 | 复核产品期望，明确整组锁定语义/影响范围；两组+单个锁定，锁定层不动且反馈明确。 |
| P2-02 L03/A10 | [JournalFixedLayout.swift:880–903](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/App/JournalFixedLayout.swift#L880-L903) 方/圆把框宽高改为相同值，切原形未显式恢复比例。原形是否指原始照片比例需核实。 | 分离遮罩与外框或保留可恢复几何；原形→方→圆→原形，核对原图、裁剪和框。 |
| P2-03 L03/A10 | [PersonalRoot.swift:4216–4229](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/App/PersonalRoot.swift#L4216-L4229) styled 使用 try?，非法间距/留白无反馈，用户不知为何滑不动。 | 合法范围/边界反馈；保留最后合法结果，避免每帧弹提示。 |
| P2-04 L02/A05 | [JournalFixedLayout.swift:594–611](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/App/JournalFixedLayout.swift#L594-L611)、754–758：首选按裁切成本评分，候选库按枚举顺序展示。 | 评估推荐是否需要按当前素材排序，极宽/高图比较推荐质量与稳定性。 |
| P2-05 L02/A07 | [JournalFixedLayout.swift:659–671](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/App/JournalFixedLayout.swift#L659-L671) swapped 使用两个当前 occupied 矩形而非原槽位；旋转/缩放/透明贴纸会改变交换后尺寸。 | 复核槽交换与独立覆盖契约，明确应保留的身份、局部样式和目标槽几何；混合贴纸、旋转图互换。 |
| P2-06 L01/A04 | [PersonalRoot.swift:8066–8084](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/App/PersonalRoot.swift#L8066-L8084) 纸面批量取贴结束主要提示成功/跳过数量，普通照片路径有索引重试。需查上游 recovery 是否已覆盖。 | 区分无主体与读取/处理失败，失败可按原索引重试，避免重复；不干扰日常收藏链路。 |
| P2-07 L03/A09/A10 | [JournalFixedLayout.swift:907–933](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/App/JournalFixedLayout.swift#L907-L933) 整体缩放改变可见间距，存储 gap 不变；后续结构调整复用旧 gap。可能是逻辑间距设计，也可能造成跳变。 | 明确 gap 是逻辑参数还是当前绝对纸距，验证缩放后调 margin/layout 的视觉连续性；不盲目修改符合原需求的逻辑参数。 |
| P2-08 L06/A22/A26 | [PersonalStore.swift:5048–5058](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/App/PersonalStore.swift#L5048-L5058) editableTemplateMemberIDs 依赖槽位/实例元数据；老模板可能识别不全。 | 无损可识别时兼容，否则显式选择且不强迫重套或猜测迁移；旧备份原样打开。 |
| P2-09 L04/A14/A28 | [PersonalRoot.swift:4240–4262](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/App/PersonalRoot.swift#L4240-L4262) 六个固定58pt按钮加更多、取消；若外层不滚动可能超出窄屏。未确认父容器与实际显示，属于风险。 | 先查外层滚动布局并实测小屏、大字、VoiceOver；必要时复用横滑工具栏，确保首屏常用项和全部可达。 |

## 5. 低优先级与长期治理候选 P3
- **P3-01 根视图持续增长。** PersonalRoot.swift 审查起点约9763行，本轮相对原始需求基线新增1082/删除305行（拆分后有小幅变化）。:183–212 的 DirectLayoutSelection 仍从 selection、paperMultiSelection、editorInspector、directLayoutGroupSelection、templateGroupSelected 等推导；:3568 起多个 preview 按优先级叠加。风险是状态清理顺序和互斥性。建议以真实串状态缺陷为驱动收敛 EditorSession/手势事务，不要求本轮重构全部编辑器。测试状态切换、取消、切页、待保存时操作。
- **P3-02 同组配方重复。** PersonalStore.swift:4997–5043 normalizeDirectLayoutGroups 处理单成员、非法元数据及 order，但组内 choice/gap/margin 一致性需审查；JournalFixedLayout 多处取 first。建议根据实际不变量决定校验或规范化，不为形式整洁迁移全部数据。测试部分分组、复制、撤销、重开。
- **P3-03 主线程同步保存性能风险。** [PersonalStore.swift:1498–1515](https://github.com/EvieHe/moments/blob/e112be4/moments-personal/App/PersonalStore.swift#L1498-L1515) 先 persist(next) 再更新历史/notebook/revision，是正确的原子性基础；大量作品时全 manifest 写入耗时未测。先实测持久化耗时及帧间隔，再决定是否局部存储或串行异步，不牺牲恢复一致性。

## 6. 功能覆盖与产品取舍
| 模块 | 当前静态覆盖 | 独立复核重点 |
|---|---|---|
| L01 | 主要实现 | 默认/显式导入、单图、混合媒体、失败顺序 |
| L02 | 主要实现 | 候选/实际几何、评分、重排提醒 |
| L03 | 主要实现 | 缩放、锁定、局部几何、间距 |
| L04 | 主要实现 | 反选、切换、工具可达性 |
| L05 | 主要实现 | 真实触点所有权、取消及中断 |
| L06 | 主要实现 | 旧模板、换月、格线及复杂媒体 |
| L07 | 主要实现 | 失败恢复、flush、版本、历史、备份与导出 |

保留当前合理基础：独立 layer 为作品事实、逻辑组非合成图、模板实例元数据、原子落盘后发布历史、版本保护。核心路径为普通导入→自动成品→可选整体/独立微调→可选装饰模板→自动保存→阅读回顾。优先减少用户必须理解的概念，而非新增编辑能力。建议先修实际影响核心路径的问题，按真机结果决定其他优化；非新增批准范围不要自行扩大。

## 7. 推荐复验（与原需求 A01–A28 并存，不代替原门禁）
1. 普通相册选5图确认直达完整排版；1图、取消及显式取贴分别验证。
2. 照片+透明贴纸+动态媒体，整体缩小至50%并左移。
3. 缩小组后调整间距，再连续切换10个布局。
4. 滑杆、双指、角点交替，比较同一合法尺寸及坐标。
5. 独立旋转/移动后换版式、提示、Undo 恢复原几何。
6. 慢速拖组与长按换位互不误触。
7. 无预选同图双指、跨图双指，分别验证作品和视口。
8. 第二指迟到、一指先抬、第三指、后台取消，无半事务。
9. 锁定一张图后进行整体操作，保护锁定层、反馈明确。
10. 原形→圆形→原形，核对框、裁剪、原资源。
11. 模板换月、删格线、4→1→4容量、备份恢复、动态导出。
12. 保存故障注入、重试/放弃/撤销、版本冲突及最后一步导出。
13. 小屏、中英文、VoiceOver、Reduce Motion。
14. 大手帐、5/9张混合动态媒体、连续20次操作，记录真实设备帧耗时。
运行证据应标注设备/系统/SHA、测试名称和结果；静态几何不等于原生编译/实机通过。以上项目可按复核结果调整与去重。

## 8. 接续复核记录（由执行 Agent 回写）
建议状态：确认待修 / 已修待验证 / 已验证 / 不成立 / 已被其他提交修复 / 待实测 / 暂缓或需产品决策。状态必须有实际依据；目前所有编号均待接手复核。
| 编号 | 最新 SHA 与复核结论 | 依据/复现或反证 | 实际修复或不修理由 | 验证结果/Run/剩余风险 |
|---|---|---|---|---|
| 待填写 | | | | |

本文件作者仅做独立审查；本次整理只写协调文档，不改产品代码、不发 PR review、不主动触发 CI/TestFlight。接续执行遵循仓库最新工程约定。


### 接续 Agent 独立复核及实施（2026-12-13）
复核基线 55464b42fe367ea63e54ca9736de4b3cfdc36ed7。实际重新读了原需求、本文、runbook、PersonalRoot、JournalFixedLayout、PaperBoardGeometry、PersonalStore、MomentTemplateTests、PersonalNavigationTests 的相关完整函数，及 49060788462 的失败日志；非全仓逐行审计。原意见19条分别判断如下，不能按修复数推断真机通过。

| ID | 独立结论及依据 | 实际处理 / 提交 | 验证与剩余 |
|---|---|---|---|
| P1-01 | 成立，逻辑缩放下限冻结已经到0.25的密集贴纸。实际尺寸还包含 baseEdge，且存储变换白名单必须同步。 | a4c6e7c / b4e6a89 / e9cea9f：在合法0.5–108.8 edge、0.25–2.5 scale范围内编码真实尺寸，并允许事务中仅此类贴纸的合法edge变更；不修改原媒体。 | Foundation 等价公式2000场景12000断言0失败；新原生混合回归待CI/真机。 |
| P1-02 | 成立，预览默认预算与提交实际预算不一致。 | 6ac8143 / 5fa4567：候选通过真实 reflow 可行性过滤，缩略图使用实际提案占用几何；同一选择路径重新计算提案、版本保护；不建新渲染事实。 | 待原生及9图缩小+大间距真机，测候选计算耗时。 |
| P1-03 | 成立。固定纸幅两套变换下限与大小分数不一致。 | 6ac8143 / d22797f：固定纸幅统一 PaperPairGeometry，大小百分比基于物理纸幅，滑杆实际回显钳制结果，留白仍属结构参数。旧无固定纸幅作品保留原移动边界，避免强行迁移。 | 新原生等效入口断言待跑；真机角点、双指、滑杆交替待验，旧自由纸幅仍需专门验证。 |
| P1-04 | 部分成立：基线默认多图实际已经 keepRaw=true，原判断不能泛化；普通单图仍有取贴跳转。 | d22797f：普通纸面相册单/多图直达原图导入，显式 extract 及相机原有取贴保留，不改首页拍照。 | 各入口真机确认；1图、5图、取消与取贴。 |
| P1-05 | 成立，换版可重置局部几何但原入口无提醒。 | d22797f：候选面板常驻轻量可撤销提示，不增加 Apply 或弹窗，避免复杂的手工覆盖判定。 | 真机可见性/Undo 待验。 |
| P1-06 | 源码机制风险成立，未声称原版已实机复现。 | d22797f：同一个 DragGesture，350ms 定时锁存仅未开始移动且同token/版本/触点，3pt移动优先；长按成立时反馈，不按超过位移阈值瞬间的时间猜测。 | 慢拖/抖动/迟到第二指/取消及释放边界必须真机复验。 |
| P1-07 | 成立，逻辑路由测试不是物理触点覆盖。 | d9c90d6：增加空白纸面真实 pinch 改视口且无历史的 UI 测试；保留同图双指测试、不同对象路由单测。 | 尚未执行新 UI；XCUITest不能保证任意两独立触点起落坐标，跨图、三指及迟到/取消仍为实机门禁。 |
| P2-01 | 部分成立，锁定层不动符合需求，但需明确受影响成员；锁定时结构重排确实可能只处理子集。 | d22797f / 496b531：锁定说明，结构调整仅允许完整组成员，非结构移动仍允许未锁定成员；原组删除与换版保护保留。 | 锁定回归测试已加，原生待验。 |
| P2-02 | 成立，原形恢复没有明确原比例。 | 496b531：方/圆回原形时按原图比例在当前框预算内恢复、保留crop及中心，极端比例在最小合法尺寸约束下不强写。 | 新形状恢复用例待验，边框样式和极端宽高实测。 |
| P2-03 | 成立，非法参数静默。 | d22797f：保留最后合法值并显示边界文案，不每帧弹toast。 | 无障碍、拖动到边界与回退待实测。 |
| P2-04 | 成立但原排序不构成数据缺陷。 | 6ac8143 / 5fa4567：候选按原始裁剪比例评分；首选失败时尝试其他可行候选（新增发现：原 initial 仅尝试最高分构图，其他合法构图被忽略）。 | 真实审美和排序稳定性待验。 |
| P2-05 | 成立，旋转对象AABB不等于槽框。 | 496b531：交换当前目标本地框及角度，媒体ID、局部样式/裁剪仍属于原对象；透明贴纸contain；未引入永久槽几何副本。 | 旋转框回归已添加，混合贴纸交换待真机。 |
| P2-06 | 部分成立：纸面取贴异常在写入前整批退出，不存在先写成功部分再乱序的既有路径；真正遗漏是异步hash期间旧会话可能写入。 | 86cb612 / 8bc5140：传入预期manifestRevision，worker前后检查；离页/结束取消任务；普通纸面整批失败安全重试，不重复写入。无主体继续按原逻辑跳过，不新增并行导入系统。 | 逐失败索引恢复不是此次已实现项；整批重试、切页、异步取消和无主体提示待实机。 |
| P2-07 | 暂不改，原需求明确逻辑Gap与整体物理缩放区分，主动结构调整可重算；P1-02真实预览和P1-05提示已降低惊讶。 | 保留逻辑Gap，不把物理间距写成新的逻辑参数，不增加重复状态。 | 真机若有明显跳变再按实际案例修。 |
| P2-08 | 部分成立但自动猜测老模板成员存在数据风险。 | 保持显式可识别成员规则、原样打开和现有手动选择；不强制迁移，不主动重套模板。 | 老备份/已移动槽位、显式选择路径需实测；无可靠元数据不承诺整组选中。 |
| P2-09 | “无横向容器导致不可达”不成立：paperDockContent 位于 editor-scroll-dock 的 horizontal ScrollView。 | 不另造小屏工具栏。 | VoiceOver/大字/小屏真实触达仍需验证。 |
| P3-01 | 风险成立且后来出现具体 P0：52.1 已上传，其他Agent依据两份真机报告确认整体排版工具栏 Menu.init 构建栈溢出。不是已证明所有启动均崩溃。 | 并行 13e0bf0 拆独立 DirectGroupDockSurface，ace20fa 增加打开/关闭/重新进入及菜单回归；实读diff，保留，不覆盖。避免全根视图无目的重构。 | 原始真机报告由并行负责人持有，本轮只读实际提交说明与diff；最新P0复验待完成。 |
| P3-02 | 成立，组元数据重复且旧归一化未保证一致。 | 86cb612：按顺序首个合法成员规范化choice/gap/margin，仅元数据不动几何，保留幂等。 | 新原生幂等/锁定测试待跑。 |
| P3-03 | 风险成立但缺性能实测，不应先破坏原子持久化。 | 不改同步落盘机制，优先真实大手帐及手势结束耗时；没有新性能结论。 | 真机帧耗时及manifest写入需测。 |

额外发现：原 initial 单一推荐失败即可能错误溢出（已补候选回退）；纸面批量提取异步hash后缺版本检查（已补）；P0 52.1排版工具栏崩溃由并行修复并纳入同源候选。旧CI 49060788462 原生与arm64成功，UI-1/UI-2通过、UI-0/UI-3失败；实际失败为媒体角点、两项旧工具入口、全页亮度最终值；基线 55464b4 已包含工具定位/重选测试修订，不宣称这4项已经复验。亮度和其余旧门禁仍需CI复核，未修改无关断言。

验证：本轮实际执行 Swift Foundation-only 缩放编码等价实现与最小模型桩，8种baseEdge×5种贴纸scale×5种照片scale×10种factor=2000场景、12000断言0失败（合法scale/baseEdge、真实尺寸和逆变换），不是完整iOS源码编译。新增3项 MomentTemplateTests 和1项物理空白纸面 UI 回归；尚无此候选原生测试结果。Review代码提交到 d9c90d6f6d8334fe1044ccced956fba18e84b678；集成P0修复候选 ace20fa0fd1d10c80e7db605f499fa7711eda57e，CI 49065022708；之前本轮CI 49064982208 被新P0候选取代，不重复触发。实际核对上一 TestFlight 49060831992 的 Archive/Upload success，build52.1；不建议继续使用已知触发崩溃的52.1。最新内部发布元数据 d0921179ac8fd8649aa7362168dfa4c83d8d9eac 已由并行Agent提交，冻结源ace20fa（包含本轮优化），Moments TestFlight 49065053494 in_progress；复用其请求，不另发。未通过全量验收、未确认新版本可安装、不合并PR。


### 52.1 真机闪退专项横向排查（2026-12-13）
- 锁定已发布52.1及 #53 冻结源 ace20fa，核对历史27/31/32/33.1 启动栈溢出故障、52.1两份同栈真机诊断（私有保留）。52.1明确是 directGroupDock/Menu.init 主线程栈耗尽，不是素材导入/存储失败。#53含原始修复及Review修复。
- 扫描 PersonalRoot 9857行的 View 构建函数及菜单、弹窗、容器和已有类型边界；重点阅读 paperFooter/Toolbar/Dock/Inspector、photoMoreMenu、paperMultiToolbar、layoutSourceMenu、paperHeader、placementMenu、studioPanel 及根部既有启动隔离。photoMoreMenu（内部还嵌套 editorDirectActions）、multiToolbar 两个菜单、layoutSourceMenu 属相似结构风险，无对应真机崩溃证据；a5ec5fe 将这四个菜单改为轻量独立 View + 命令值及延迟动作，保留入口和行为。其余旧入口（收藏、设置、分享、模板、纸面角点）尚未在真机逐个执行，不判定安全，也不为了静态复杂度大改稳定路径。
- 扫描 JournalFixedLayout、PaperBoardGeometry、PersonalStore、JournalTemplateComposition 的强制转换/字典键/范围；已有媒体身份及存储校验仍保留；ce16f54 防护非有限、极端几何与shape输入的 Int 转换，9b1167c 新增异常输入测试。仅风险预防，不宣称正常用户曾触发。未完成大批量媒体峰值内存/设备帧率实测。
- 777cbc3 将原有 Release 三次冷启动检查扩展到实际编辑UI：整组工具栏/菜单重进、多选排版后单图/贴纸编辑、照片更多和精确样式。精确 CI 49065658080 在途，尚无新原生编译或真机通过证据；模拟器 Release 与 iPhone 仍不等价。使用 [replace-queued-beta] 请求 e6cbe37 替换 #53，候选 777cbc335e136bb4f973895b8a27faf56c4a471b。新发布 Run 49065683892 pending。不重复触发其他 TestFlight；实际确认旧任务取消及新任务归档状态后回写。
