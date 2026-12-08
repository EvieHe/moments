# 贴纸收藏与批量操作专项（2026-12-07）
基线 949a0ae3；checkpoint 47758600211 两 SDK、全部 native unit、4 项相关 UI 通过；此前 full 47755684640 仅一项失败，本次修复 checkpoint 已覆盖。不是全量 release 证据。独立分支 feat/sticker-library-batch，不改主线及 CI workflow。关联 F01/F02/F03/F07/F16/F18/C03–C08/C11/M04/V07/IX01–05。
## SL01 分类和排序 P0
All 聚合全部；Default 虚拟未分类（collectionID nil），不新增持久模型，不能删/改；自定义 CRUD 复用 store。删除分类将成员还原 Default，绝不移除素材/手帐引用。批移可移 Default、其它分类，All 非移动目标。按创建时间新→旧/旧→新，时间相同用 ID 稳定排序；Recent 已使用筛选保留。筛选变化清理不可见选择，分类切换重置选择、scroll anchor。名称/已有权限不回退。
## SL02 独立取贴 P0
首页全局 + 提供 Stickers 路径（不改原今天写手帐默认动作）；进入收藏后各分类网格首格半透明 +（包含空分类），复用首页视觉，All 导入默认归 Default，新素材写目标分类，自定义分类显式归入；重复素材保留原归类除非显式选择目标分类，保留已有源、命名和 framing。普通相册 picker 多选→复用 JournalSubjectLiftService.extractAll→共享批量 staging/immutable hash/原子 manifest；library-only 无 journal、layer、lastUsed、history 副作用；保留原图，失败/取消零可见写入，清理临时文件；删除目标分类时拒绝提交。现有手帐导入与连续取贴不变。复用现有分类添加已有素材入口。搜索/多选/held 导航不激活 +；+ 无选择 ID。
## SL03 滑动选择 P0
显式选择模式；点击选择/取消；单指从 tile 横扫启动，按起点初态固定 add/remove，允许纵向/横向跨行，扫过的 tile ID 去重；逐帧线段采样防跳格；回扫不重复 toggle。普通纵滚仍可用（显式多选模式从贴纸起手任意方向滑选，空白间隙起手滚动；未多选时原生滚动）；边缘自动滚动仅在已拥有滑选会话时启动，依据真实滚动坐标和可见 frame 更新，退出/后台/第二指/离开停止；全选当前可见筛选集合，不包括 +；复用控制器于收藏、分类管理、editor tray，禁止跨界写入；未确认选择不写入。普通 tap/VoiceOver 保持。
## SL04 手势 P0
复用 IX01 touch gate：第二指取消当前未提交滑选，保留历史选择；pinch/两指 pan 归 viewport/density；正常滚动不会触发 tap/long press，滑选完成后同一序列不再激活 tile。held capture 有独立优先权，不将取贴触摸变成滑选；托盘 selection 禁止捕获。+ 排除 density 投影的真实素材 ID，保证锚点映射含首格。手帐列表保持已认可密度/翻页，验证 pinch/scroll/tap/long press 无误开；修复有证据的缺陷。
## 验收矩阵（P：已有部分验证，未完成验收）
| ID | 验证 | 状态 |
|---|---|---|
| SL01a | All/Default/空/自定义、创建/重命名/删除、排序同时间稳定、搜索 | P |
| SL01b | 批移/删除分类冷启及旧手帐引用、备份 | P |
| SL02a | 全局+→Stickers→分类首格+→多照片→收藏不创建手帐 | P |
| SL02b | 多图多主体、重复、无主体、取消、故障、来源及旧命名保留 | P |
| SL03a | 横扫/纵扫/跨行/回扫/取消/全选，算法状态与真实 XCUI | P |
| SL03b | 长列表边缘滚动、分类管理和 tray 同语义、无误选 | P |
| SL04a | 双指插入中断、pinch 后不打开/选中、正常滚动/点按恢复 | P |
| SL04b | 原始同指取贴、跨日/跨本/收藏、返回源、托盘拖放、手帐列表密度 | P |
| SL05 | Linux、native unit、双 SDK、全量 native UI、截图审查；真实 iPhone 多指及性能另记 D | P |
不降低任何旧测试。涉及持久化、全局路由/共享手势最终 [ci:full]。保留每次实际 SHA、run、测试数、日志。未验证不宣称完成。

## 实施 checkpoint（待验证）
- `a2fb2b0` 共享批量 staging：library-only 原子写入，不产生 paper、layer、lastUsed 或历史；All 保留已归类重复素材，Default/指定分类显式移动。只搬入有引用的原图。
- `5252d2f` 实现虚拟 Default、稳定排序、首格 +、共用批量 extraction、真实 UIScrollView sweep + segment hit、边缘滚动、pinch 撤销本次选择；保留 DensityMorph 焦点，导入 tile 纳入 projection 但不纳入选择。全局 + 点击显示 Write today / Stickers（新增一步，原今日入口仍可达）；既有 UI 回归仅适配显式入口。根据用户明确要求的纵扫，显式多选时从 tile 起手任意方向滑选，间隙起手原生滚动（替代草案的横向起手限制）；未选模式保留原生滚动/拖取。
- 当前提交补齐分类管理弹窗与托盘共同选择、全选、第二指回滚；增加 5 条 native unit、4 条 XCUI 回归。全部新增断言未执行，P/I 不代表 PASS。真实相册多选、Vision 真实照片、边缘长列表、跨行连续手感仍需原生与真机验证；未假称覆盖。
- 现有 workflow 只监听两个旧分支；仅在本分支添加自身 push filter，所有 jobs/测试门禁不变，不改主线。最终 [ci:full] 运行全部。新增英文文案待中文文案评审。

### b5f4dfe 验证与边界修复
- 全量 run [47803243913](https://github.com/EvieHe/moments/actions/runs/47803243913)：Linux fast、simulator app + 两套 test bundle、unsigned iPhoneOS arm64 实际成功；原生 unit 与四 UI 分片未全部结束，不记 PASS。保留该在途 full，不取消。
- 本地 Swift 6 Linux 运行 14,659 条 portable 断言通过：`StickerSweepSelection.swift` blob `cbc5db1ee034dccdc521dc59d9a7c10b88152144` 中纯 scope/session/controller 片段（3767 字符；FNV32 604417180）核对一致，用 Foundation + 最小 PersonalSticker 字段 stub；14,641 独立线段相交 oracle 与 18 分类、排序、跨行、反向、更新帧、取消断言。非 UIKit/SwiftUI 证据。
- 代码走查发现 Create→Stickers 保留筛选会让 + 不可用，pinch 结束后迟到的 + 点击需要物理 gate；本次修复，新增真实系统 picker 取消、长列表边缘滚动回归，强化弹窗/tray 实际横扫、空库成功导入及 held Default 单测，固定 pinch 测试初始密度。当前 checkpoint 只覆盖选定回归，最后精确源码仍需全量；真实照片多选/Vision结果与真机手感未验。无断言移除。

### 666fa92 actual validation and tray overflow correction
- [Full #168](https://github.com/EvieHe/moments/actions/runs/47803243913) b5f4dfe: Linux, both SDKs, units and UI-1 passed; UI-2 cancelled. UI-3 reported AutoLayout redo enablement, GlobalCreate route selector, and explicit sticker-center placement failures; UI-0 tray options missing. Do not count cancelled shard as passed.
- [Checkpoint #169](https://github.com/EvieHe/moments/actions/runs/47804781669) 666fa92: Linux/both SDKs, **141/141 native units**, 9/10 executed UI (including iteration cold launch); actual GlobalCreate, native picker cancel, horizontal/vertical sweep+select all, selected and ordinary sticker pinch, notebook pinch, edge autoscroll, and historical sticker reuse/rotate/remove all passed. Collection-management sweep/selection assertions passed within the remaining failed test; it failed before tray sweep because secondary toolbar Sticker options was folded into iOS `OverflowBarButtonItem` (actual accessibility hierarchy), not because of a failed selection algorithm assertion. Latest full still pending; auto-layout redo historical failure must run again.
- Fix: move tray filter menu from automatic toolbar overflow into inline category strip, give select/cancel a visible 44pt direct icon alongside it; remove duplicate tray cancel action, keep search/recent/time/menu and camera/photo creation. Same existing selection controller and held-capture guards. Update UI test to exercise new explicit accessible button and assert both actions hittable (no overflow). All old selection counts, cancel, no journal-write assertions retained. Run full gate on exact new SHA. Physical photo multiselect with actual Vision results, native screenshot and device feel remain open. No lowered coverage or release/merge.

### 真机验收清单（SL02 / SL03 / SL04；未执行）
当前完整回归目标源码为 `9599421`，run [47958624878](https://github.com/EvieHe/moments/actions/runs/47958624878)。以下场景不以模拟器编译或已有 store 单测替代。使用隔离测试数据或已备份的设备，不覆盖用户当前手帐。
| 场景 | 操作及判定 |
|---|---|
| SL02a 成功链路 | 新建空分类，从全局 + → Stickers → 该分类首格 +，选 2 张不同实拍照片（其中一张至少有 2 个可分离物件）。逐图 Vision 进度可取消；成功后新贴纸归该分类，All 中同时出现，Default 不出现；新贴纸原图可查看；日历和已有手帐无新页、新对象。 |
| SL02b 重复及失败 | 重复导入同一照片到 All，再显式导入 Default 或另一分类；对相同媒体 key 不复制，不覆盖原名/来源/已有手帐引用；显式目标分类可移动。选择无主体照片、处理时取消、选图取消，确认错误反馈且无可见半批；重启核对持久化。 |
| SL03a 选择与滚动 | 在收藏页、分类 Add 弹窗、编辑器托盘各做横扫→跨行→纵扫→回扫、从已选格开始反向取消；每个触碰过的 ID 本次只处理一次；全选/取消全选只涉及筛选范围；首格 + 不计入选择。 |
| SL03b 边缘 | 使用至少 80 张素材，停留底边、顶边触发自动滚动，方向正确、离开边缘/松手立即停止；普通空白起手滚动无选择，取消后不发生删除/移动/手帐写入。 |
| SL04a 两指 | 已有选择时开始新滑选，再加入第二指，回滚本次新增/取消而保留此前选择；缩放到 2/4/6 列，缩放后不误入详情或相册；松开全部手指后单击正常。托盘亦检查两指不放置贴纸。 |
| SL04b 连续取贴 | 长按照片主体、同指拖出、悬停跨日/跨本/收藏、松手放置、返回源图再次取贴；退出多选后正常拖取不触发选择。确认既有手帐引用保持，拖入 Default 只收藏不创建手帐。 |
| SL05 视觉 | 截图记录 All/空分类/多选/托盘初始和展开状态；首格 + 与首页视觉一致，托盘多选与筛选 44pt 可点击，不被系统 More 隐藏，狭窄屏幕及中文标签不截断关键操作。 |
每项记录设备型号、iOS、源码 SHA、测试数据、结果/视频；P 为未完成验收，不得仅以说明书更新为 PASS。测试失败必须记录复现步骤及日志；发布前需精确源码全量 CI 通过。 

### #183 full failure triage (2026-12-08)
Full source fb31ba9, run 47860189492: Linux/native simulator build/unit passed; device SDK and UI-0/UI-1 cancelled, UI-2 and UI-3 failed. UI-3 reverse selection expected Add (0), actual Add (2); historical center placement missing after explicit tap. UI-2 ambiguous Create accessibility label and one AX kAXErrorIPCTimeout (runner incident; no functional assertion evidence). Candidate pins sweep start ID at physical touch-down, prevents unrelated recognizer preemption only for tile-originating selection, preserves second-finger cancellation, handles coalesced final movement and delays tap delivery until sweep resolves. Explicit center now uses semantic logical .center instead of transient prompt geometry, selects committed object; notebook confirmation has dedicated ID. Added native unit tests for frame refresh/reverse and logical center; UI keeps every assertion, waits for exact deselection and reports hierarchy on failed placement. Re-run complete full gate, including accessibility-timeout test; no retries or suppressed failures added. Status P until native evidence.

### SL05 中文文案评审（待用户确认；未接入）
对照 `9599421` 的 PersonalRoot / CollectionAddSheet 与 en、zh-Hans 两套 Localizable.strings，确认下列 7 个新增 key 未注册。English 仍默认；既有译文继续复用，不修改持久化 collectionID、用户自定义名称或 accessibilityIdentifier。当前只记录文案提案，不改源码或资源，避免干扰在途回归。

| 原文 | 建议中文 | 使用场景 |
|---|---|---|
| Default | 未分类 | 虚拟分类，避免被理解为可编辑的默认收藏夹；也是移出自定义分类的目标 |
| Newest first | 最新优先 | 按创建时间排序，切换为新到旧 |
| Oldest first | 最早优先 | 按创建时间排序，切换为旧到新 |
| Select all | 全选 | 当前分类和搜索结果，不包含 + |
| Deselect all | 取消全选 | 当前筛选结果 |
| Import stickers from photos | 从照片提取贴纸 | 首格 + 的无障碍文案 |
| Saved %lld stickers · %lld new | 已收藏 %lld 张贴纸，新增 %lld 张 | 批量处理成功，区分复用与新增；保留两个整数占位符 |

复用已存在的中文：Create=创建、Write today=记录今天、Stickers=贴纸、All=全部、Select stickers=选择贴纸、Cancel selection=取消选择、Adding stickers…=正在添加贴纸…、No separate subjects found.=未识别到可独立提取的主体。、%lld without subjects=%lld 张未识别到主体、Add (%lld)=添加（%lld）、Add selected (%lld)=添加所选（%lld）、Place in center=放在中央。另建议在不更改现有英文 key 的前提下将 Stickers unfiled. 的现译“贴纸已取消分类。”调整为“已移至未分类。”，与虚拟分类统一；该调整也须审批。

接入验收：两套 strings 的 key 与 format 占位符保持一致；动态 Button/Label/无障碍文案走 MomentL10n，不能仅依赖系统 Locale；英文 UI 回归保持原断言，中文模式覆盖全局 +、分类标签、排序、全选/取消全选、首格 + 无障碍文案及批量成功反馈。不得未经确认切换默认语言。当前等待审阅，不影响本轮英文源码 CI。真实多图 Vision 仍需设备验收。

### 当前 CI 证据
`9599421` 全量 [47958624878](https://github.com/EvieHe/moments/actions/runs/47958624878) 已触发；本次查询 Linux fast 成功，native simulator 与 unsigned device SDK 在运行，尚无 unit/UI 结果。仅文档更新，未改变该轮测试的源码、资源或门禁。仍保持 P。

- Exact source `9599421` / full run [47958624878](https://github.com/EvieHe/moments/actions/runs/47958624878): Linux fast, simulator build (app + test bundles), unsigned iPhoneOS arm64 all succeeded; unit and four UI suites queued at latest inspection. No test result inferred. Local Swift 6 portable excerpt from `StickerSweepSelection.swift`, blob `b85c56f539dc3232067b0c512662373a0fb28fec`, 3951 chars after `/// A UI-only scope` and before `struct StickerSweepFrames:`, FNV32 1292858004 verified: 9,000 assertions passed across 1,000 repeated sequences covering locked start identity through swapped frames, reverse deselection, revisit, cancellation/finish, tap suppression reset, disappeared starting tile. Foundation plus minimal PersonalSticker stub only; not UIKit, real finger, native unit or full gate evidence. SL05 copy draft remains unapproved; docs-only commits leave exact tested code unchanged. SL remains P.

- 9599421 / 47958624878: Linux/both SDK builds and 143/143 native units passed. UI still executing at inspection. CI03/04 efficiency candidate: refresh 50 measured UI weights, co-locate full unit target with ui-0 in parallel runs, preserve exact independent execution checks and entire inventory; stop cascading failures within a failed UI case only. See CI-ITERATION-OPTIMIZATION.md. Pilot checkpoint only; current full remains running. No product source changes, no release claim.

### E-20261208-SL-FULL — 完整原生回归通过（限已验证源码）
源码 `959942181527bf2a0ddca023844212c7d72a5e9c`，全量 [47958624878](https://github.com/EvieHe/moments/actions/runs/47958624878) success，00:59:12–01:19:29 UTC，20m17s。Linux、unsigned iPhoneOS arm64、simulator app + test bundles，143/143 unit，50/50 UI（12/12/13/13，四份日志均有 exact-once 验证），完整发布门禁实际通过。verified simulator artifact [16124510390](https://github.com/EvieHe/moments/actions/runs/47958624878/artifacts/16124510390)，13,670,704 bytes；不是签名真机包。此前反向滑选、托盘/分类选择、居中放置、手帐创建等原生失败已复测通过。`fe73851` 与该 SHA 的 App/、Tests/、project.yml 共 136 个 blob 逐一比较一致；UI harness 与 CI scripts 有变更，不能把旧全量当作新 CI 拓扑的通过证据。SL01–05 仍需真实多照片 Vision、真机触摸/性能、视觉及中文文案确认，保留 P。Q11 的专项分支原生门禁已关闭，整体兼容/合规与新集成版本尚未验证，A07 未完成。

### 仓库级 CI 协同审计（2026-12-08）
已有集成 owner / [draft PR #6](https://github.com/EvieHe/moments/pull/6) / `integration/ios-v1` @ 6f45f0a，正式集成 [47961528685](https://github.com/EvieHe/moments/actions/runs/47961528685) Linux 已过，双 SDK 排队。集成输入已包含贴纸已验证业务源码、视觉模板 3fea957、Atlas a95f65b；独立 `ci/moments-runner-efficiency` @ 12ea18f 另有 repair-first 策略，避免重复维护两套 CI 优化或未验证即合并。
- Atlas 47863744363：Linux 中文资源与评审清单不一致；unit testVectorTemplatePreviewApplyUndoAndStaleGuard 失败；UI alternative 启动超时。旧 vector-template 47855590983 同 unit 断言失败，另有旧居中放置及独立文字重启失败。native-components 47861531762：JournalStickerAlpha.swift CGContext 色彩空间不能传 nil。集成候选已实际读到 RGB+RGBA alpha 实现、按原始 JSON 的文本断言、semantic center、托盘及手帐创建稳定 ID；integration 文档声明修复了 Atlas 中文 review 清单，Linux 实际成功。原生合并验证仍未完成，不宣称共性缺陷最终修复；不重跑旧 SHA。
- visual-polish 新 full 47959373215 与较早 checkpoint 47959011872 并行；sticker-library-batch pilot 47961028486 Linux（15.8s 校验程序，计划 50 UI+143 unit）、双 SDK 已成功，2 UI shard 排队；各旧分支结果不能代替集成。统一 owner 以 PR #6 最新 SHA 处理共同故障，专项分支 owner 保留；需要同步时先对照精确 patch 和 HEAD，再经协调同步，禁止 force push、无差别覆盖、取消其他 owner 在途交付、降低断言或自动发版。Android/小程序另属平台 gate，不并入原生 iOS。优先完成已有集成与 pilot，不新增并发运行。本轮仅更新本专项文档，未写入其他 live branch。


### Approved entry correction (2026-12-08)
The prior Global + → Stickers selection is superseded: global + launches the camera, while the existing right-side Stickers tab opens the collection and the category's first + imports library-only media. SL02a acceptance now begins at Stickers tab → category + → choose photos; no journal/placement/lastUsed/history side effects, unchanged. The existing collection selection, filtering, source retention, batch import, and real picker cancellation assertions remain. No mandatory selection dialog, no alternate import implementation. Historical CI references above describe the old route and are not evidence for the corrected entry.
