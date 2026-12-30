# Moments 下一轮完整交付与验收主台账（1–6）

**唯一进度入口 / 必须随开发维护。** 建立日期 2026-12-03；范围锁定基线 `7f0145e8744fa0181a54a8281dd6d0aa0717639d`（用户已初步真机体验，仍未最终验收）。本表合并 [原功能 5.1–8.4](../editor-v2/SECTION-5-8.md)、[体验设计](EXPERIENCE.md)、[全局动效](MOTION.md)、[技术调研](RESEARCH.md)、[工程验收](ENGINEERING.md)。原文继续作为详细规格；本表不替代原文细节、不删减需求。冲突先记录并解决，不能静默缩减。保持产品方向：本地优先、一日一页、原色照片、留白、高级克制、全局+，无新必经模式/无固定煽情文案。重大视觉或交互变更先对比原型，不擅自推翻已认可版本。

## 如何使用（每轮强制）
1. 开始前读取主台账、当前 HEAD、最新 CI 和原规格；按未关闭 ID 选择工作，先更新设计/技术方案再实现；不另起无关联清单。每个提交/PR描述列关联 ID。
2. 行状态：N=未完整实现，P=部分实现或部分验证，I=已实现待验证，PASS=本行全部软件验证通过，FAIL=有失败，BLOCKED=工具/环境限制（写明阻塞和恢复条件），D=仅剩真机专属验证（需软件证据全部完成）。任何行不是 PASS 或 D 都不得宣布软件交付完成。D 不是最终 PASS。不得因一个子项通过而关闭整行。
3. 验证类型：S=存储/数据/几何单元测试，C=控制器/手势状态测试，U=原生模拟器真实入口 UI 测试，V=视觉截图/录屏/对照审查，P=性能与技术 spike 测量，D=实体 iPhone 独有。表内状态 P 与验证类型 P 含义不同；用状态列区分。验证项需明确输入、步骤、预期、实际、证据、结果。截图不能证明动画流畅，模拟器不能证明物理震感。
4. 每次实现/测试后在对应行更新状态、补充证据引用。失败保持 FAIL 并记录根因、修复提交与复测；环境阻塞不得冒充完成。新 CI 完成必须核对准确 SHA、测试名和日志；待运行/取消不算通过。每次影响相邻功能的修改重跑相关回归并最终跑全套；过期 PASS 重新标记 I。未实施的设计与建议指标不得标成 PASS。
5. 每阶段结束逐项核对，不能因为任务大而跳过；无新增需求或重大取舍时自主推进，只有实际设备/用户审美取舍交给用户。最终必须有 A07 审计。若一轮工作未完成，报告本次新增/通过/失败/剩余 ID；不承诺后台运行。
6. 统一证据记录格式见文末。保持该台账随代码原子提交；验收证据提交允许 [skip ci]，但代码改动必须走 CI。

## P0 优先级与交付纪律（2026-12-04）

用户要求不再以小提交作为交付节点。首先关闭 C02–C09/C11/F11/F13 的正常路径、同源返回、手势和无限画板，并修复全部回归；先软件验证，再把真实设备专属项集中交给用户。然后依次完成 F/V/M 的纸面视觉、封面展开和全局动效，以及 Q 的性能实测、A 的端到端验证。保留全部 73 项；没有必要的用户决策或实际环境阻塞时，不逐小任务要求确认。CI 必须针对累计 SHA 留有可读取的日志与证据，不连续推送使正在执行的验证被取消。

## Capture First — 当前开发范围（2026-12-09）

用户批准按 [统一产品规格](CAPTURE-FIRST-PRODUCT.md) 实施；该规格是 CF 的唯一目标规则。旧 F18/M06 中「一日一页/全局+进入纸面」仅保留为旧 Diary 与明确编辑入口兼容，不再是默认记录流程；其他旧功能和回归保持。当前为开发集成候选，不是发布版本，使用已合并且无未集成提交的 integration/ios-v1 承载本轮代码；主线最终合并前必须完整通过。CI 不等于视觉或设备验收。
| ID | 范围 | 状态 | 当前证据 / 剩余 |
|---|---|---|---|
| CF-01 | 月历/书封/本内浏览 | P | 日期、Banner、代表贴纸与两列实体书封、原纵向拖拽目标；共享几何和真机待完成 |
| CF-02 | 每日集合 | P | 原生横向分页、周历、普通排列、复用真实滑动扫选/移除/分类/分享及生成入口；细节和真机待验证 |
| CF-03 | 元数据/标签 | P | EXIF/PHAsset/相机来源与单语标签、独立开关、地名编辑与清除坐标；隐私导出和全面验证未完成 |
| CF-04 | 单张取贴与记录 | P | 全局相机/相册→原图→真实 Vision→每日记录；真实主体蒙版边界和目标几何飞入实现、降级及设备证据待验证 |
| CF-05 | 批量取贴 | P | 复用原提取与原子 store、同日去重跨日记录；新增部分成功后仅失败/无主体来源重试、原目标日锁定，全部读取失败仍可重试；取消/前后台、动效及全面验收待完成 |
| CF-06 | 可选智能构图 | P | 默认普通列表，可选按实际素材比例与 SwiftUI 实测标签高度、2:3 多候选评分、无法容纳/辅助字号时回退，0–100 项几何回归；alpha 边界精确测量与原生视觉验证尚未完成 |
| CF-07 | 收藏外观/分享 | P | 原位艺术、Original、共享描边、独立分享构图持久化、历史实例隔离已提交；新增移出收藏后的日引用外观保留/显式恢复、默认批量当前外观及像素元数据清理；完整原生与设备证据待验证 |
| CF-08 | 编辑器/生成/Layout | P | 普通 inspector 固定高度、固定比例字段与几何/导出、每日生成自适应候选、指定本内独立页原子生成（失败不创建空页，保留 Diary）、比例切换、溢出后明确选择自由页、四主入口及 Layout 四分区、Content 抽屉，旧快捷操作已迁至新入口并调整真实 UI 路径；全面验证待完成 |
| CF-09 | 整页 Style/统一选择 | P | 整页分类与非空选择范围、同一草稿/预览/原子 Apply/Undo、混合多选及锁定保护；首屏 Style 统一入口、分类属性/原五种边框/照片滤镜、Art 预览与其它样式同一事务及一次撤销；原生验收尚未完成 |
| CF-10 | 全局动效 | P | 稳定 inspector/预览几何断言、每日取贴真实蒙版飞入与共享几何；原生连续 20 次、逐帧、翻页与真机仍未验收 |
| CF-11 | 数据兼容 | P | 可选日引用/移出收藏后的外观引用、原图/派生媒体保留、固定纸面与 v4 备份；跨版本/撤销/导入清理运行验证待完成 |
| CF-12 | 完整验证及发布 | P | 805192e run 48215945810 Linux、模拟器构建、arm64 编译通过；原生单测180/181，优先UI 3/9，余量未运行。6个UI失败共同阻塞在日历入口被底栏遮挡，修复为独立导航布局/紧凑日历和完整触控区；1个PNG断言调整为保留全像素且移除隐私元数据，新增真实像素对比。下一候选合并指定本生成、失败来源重试，按 CI10 repair 完整复验；真机/签名未验证、未发布 |

## Capture First 集中开发与独立验收统计（2026-12-09）

用户确认：先需求差距核对，再集中完成业务代码、静态自测和文档核对；阶段内检查点使用 `[skip ci]`，不逐条等待 CI。集成修复使用 `[ci:repair]` + 精确测试名，最终 `[ci:full]`；不可降低回归标准或提前合并发布。与旧逐提交门禁冲突处以此阶段策略为准，最终门禁不变。

统计单位为独立可复现、可判定的功能项，而非 CF 大类或半分。实现、实际验证、产品符合分别独立二值计数；未知、待验证、失败、阻塞均不进入相应通过分子，但保留在范围分母。需求变动时显式增删编号并记录；旧 SHA 的证据只能证明旧 SHA，影响路径须复验。产品符合需真实行为与规格、已批准视觉一致，静态审查不能替代原生动效。下表为此次已实际走查的增量，不是整个产品的分母。

| 子项 | 对应 | 可验收行为 | 实现 | 自测通过 | 产品符合 | 证据 |
|---|---|---|---|---|---|---|
| CF-05-P01 | CF-04/05 | 多图预览优先当前照片，仅保留当前及左右邻居，快速翻页/取消/重试不写入旧会话图片，原始导入链路不变 | I | 待 | 待 | 0d5cef3；新增 9221e78 边界/100项窗口单测尚未执行 |
| CF-08-P01 | CF-08/09 | Content 空态保留可用相机/相册入口，普通抽屉不重复暴露同一操作；关闭抽屉回到编辑器 | I | 待 | 待 | 5418e2d；原生测试待复验，未降低断言 |

| CF-06-P01 | CF-06 | 智能构图读取当前外观真实 alpha 边界、裁切透明留白用于展示，缓存按显示 digest，失败保留普通列表 | I | 待 | 待 | 复用 JournalStickerAlpha；异步串行测量，新增精准边界和原图不变单测；真实描边、构图视觉仍需验收 |
| CF-03-P01 | CF-03 | 同日同源多主体同步地点编辑，取消地点后的同日补取不恢复已删除的地点字段 | I | 待 | 待 | 新增同源编辑、补取及冷启动单测；不同记录日仍允许独立编辑 |
| CF-11-P01 | CF-11 | 新日记录或代表引用损坏时冷启动安全拒绝，禁止在读取失败时清理媒体 | I | 待 | 待 | 新增错误 manifest 保留及清理拒绝单测 |
| CF-03-P02 | CF-03/04 | 相机时间在相机回调时固定，不在 dismissal 后重新获取 | I | 待 | 待 | 源码修改，真机拍摄时刻与相机回调之间的系统延迟未测 |

| CF-07-P01 | CF-07/10 | 单贴 Art 预览固定，参数独立滚动，原图选择高亮互斥，渲染/错误状态不改变预览几何 | I | 待 | 待 | 修改真实 Art sheet；新增原生视口坐标断言，20次逐帧及真机待验 |
| CF-01-P01 | CF-01/10 | 本内原生翻页相邻作品不隐藏、完整长页缩略图、预取邻页媒体，不按当前页ID触发再入场 | I | 待 | 待 | 复用 JournalCoverPreview 和现有 bounded thumbnail loader；完整翻页/密度/逐帧待验 |
| CF-09-P01 | CF-09 | 批量 Style 的滑杆/颜色混合值明确标记、独立文字强调可取消、锁定和范围保护 | I | 待 | 待 | 新增混合值范围测试，中英 Mixed 文案；UI 逐属性待验 |

| CF-02-P01 | CF-02 | 多选时锁定外层原生水平分页、保留内层纵向扫选/自动滚动；日期作用域切换清除旧选择 | I | 待 | 待 | UIKit 外层 pan 独立锁定、日作用域校验及 44pt 周切换；真机手势待验证 |
| CF-04-P01 | CF-04 | 单图原图预览后异步真实 Vision 预识别，复用磁盘结果进行原子导入；取消清理临时文件 | I | 待 | 待 | 预览复用 extractAll；无主体重试保留；另见 CF-04-P02 |
| CF-01-P02 | CF-01/10 | 本内完整页预览与封面展开使用一致几何 | I | 待 | 待 | JournalCoverFlight 同 fullPage；视觉和逐帧待验证 |

| CF-04-P02 | CF-04 | 单图无可靠识别时可手动沿主体描画轮廓、重画、取消、透明 PNG 原子入库；拒绝整图或退化轮廓 | I | 待 | 待 | 同源坐标/原始字节保留/透明像素单测；手绘入口为本轮实现选择，需视觉/真机验收 |

| CF-05-P02 | CF-04/05 | 每日单/批自动取贴过滤实际 mask 像素级小碎片、全过滤后走无主体恢复；原编辑器/分类取贴语义不变 | I | 待 | 待 | 初始噪声阈值 max(4px, 0.05% mask pixels)，真实照片和边缘小主体效果待原生验证 |

| CF-09-P02 | CF-08/09/10 | 整页 Style 固定分类/操作区，仅参数滚动；混合文字预设保留字号层级/原强调，越界提示 | I | 待 | 待 | 增加原生文字层级、锁定与几何测试；视觉/真实视口需 CI 与真机 |

| CF-10-P01 | CF-04/05/10 | 落贴只使用真实可见目标坐标快照；离屏贴纸直接展示，不飞出屏幕；换日、退出、后台清除动画且不撤销已提交记录 | I | 待 | 待 | 新增可见目标纯几何测试；真实动效逐帧待验 |
| CF-02-P02 | CF-02 | 集合右下角独立日期总数，空集合隐藏无意义的生成按钮，非空保留细边框与明确操作 | I | 待 | 待 | 源码与规格核对，空态/窄屏原生待验证 |

| CF-04-P03 | CF-04/05/11 | 预识别在后台取消并在前台恢复，手描准备任务取消时保留轮廓但禁止过期保存；入口再次校验会话与前台状态 | I | 待 | 待 | 复用原任务取消与 session token；真实前后台/快速重复需原生回归 |

| CF-02-P03 | CF-02/10 | 历史日向前/向后原生分页双向刷新有界日期窗口、今天为上限，当前日期 ID 不重建 | I | 待 | 待 | 新增固定日期双边窗口与跨日测试；真实滑动锚点需复验 |
| CF-02-P04 | CF-02/10 | 系统左边缘返回优先于水平换日与扫选，取消短手势不换日，回到原日期 Banner | I | 待 | 待 | 复用原生 edge pan 与已有返回阈值；新增空态、过去周、边缘返回、重启零写入 UI 测试；连续交互动效仍需真机 |

| CF-03-P03 | CF-03/04/11 | 相机拍摄回调固定真实时刻及拍摄时已知时区/当地钟面时间，重试保留；严格验证日历日期与合法 offset | I | 待 | 待 | 新增明确 UTC+8/-8、闰日、非法时间/offset、编码及标签测试；原生相机/导入真机待验 |

增量统计（21 项）：已提交实现 21/21（非完整功能宣称）；完整项运行自测与产品运行符合待逐项闭环。另行记录已审查和独立逻辑实测，不能等同整项 UI/视觉验收。

### 独立自测与需求静态核对（2026-12-09）
- 当前累计代码 `1f59c8e`（前一几何/窗口源码 `262d6ae` 未改动）。独立 Linux Swift 编译运行从仓库源代码摘录的纯 Swift 方法，测试 harness 以 en_US_POSIX 代替 app locale 依赖；不是整工程原生测试。5 组逻辑通过：DailyPreviewWindow 5252/5252、DailyPageWindow 18/18（含跨午夜/双向）、DailyFlightGeometry 3/3、JournalManualContour 6/6、DailyBoardPlanner 69004/69004（0–100 项，280/320/390/430/700pt，模拟测量标签，检查数量/边界/重叠/比例/回退）。共 74283/74283 断言。
- 新增相机当地时区与日期校验的纯 Swift 方法在 Linux 编译并运行 230/230 断言（东/西时区、闰日、非法日期、offset、105 个 15 分钟间隔时区的编码回读）。两批合计 74513/74513，失败 0。仅证明六项的可移植逻辑层（CF-05-P01、CF-02-P03、CF-10-P01、CF-04-P02、CF-06-P01、CF-03-P03），其他调用链/媒体/交互/视觉验证未覆盖，不把断言数等同测试方法数。
- 需求代码核对：检查 DailyRecordViews / PersonalRoot / PersonalStore / StickerArtSheet / PageStylePanel / StickerPreviewDrawer / JournalPaperPreview 及测试。明确匹配项：缓存窗口、Content 入口去重、同日同源地点/清除、读取失败保护、相机时间与时区、Art 固定预览、相邻本页预取与完整预览、Style 混合滑杆/颜色与文字层级、单图预识别/透明手动轮廓、mask 噪声过滤、前后台会话、日集合空态/计数/双向日期窗口。待补或不能静态证明：真实 alpha/描边阴影外扩与构图质量及 ID seed、原生扫选与边缘返回连续手感、可见落点跨过渡的稳定性、分享及 Art 20 次工具切换、翻页/网格锚点、旧库全量运行兼容。产品文档核对本身不依赖 CI；未证实的运行行为保持待验。全范围分母尚未冻结。仅源码走查，不代表全产品实现率。全范围分母待逐项审计 CF-01–12 及全部保留旧项后冻结，不从 P 状态推算百分比。

最新真实基线 [CI 48217733233](https://github.com/EvieHe/moments/actions/runs/48217733233)，SHA `c6b2c7af078aa11ca6f5f8e1ce2b5b3beb678b3c`：Linux 和 unsigned arm64 成功；模拟器编译及原生 unit 182/182；优先 UI 8/9；余量未执行、最终门禁失败。唯一失败 `testThemePersistsAndCancelPhotoSourceKeepsEditorOpen`（PersonalNavigationTests.swift:882，Take photo 可命中断言）。已定位普通 Content dock 与空收藏 fallback 重复暴露同名操作的源代码问题并移除重复路径；是否为该失败的完整根因仍须原生复验。原有 PNG、日历导航和指定本生成用例在该基线通过。不把旧 SHA 成功计为新增代码验证。未合并、未签名、未发布。

## 当前基线证据
- [CI 47089604607](https://github.com/EvieHe/moments/actions/runs/47089604607)，SHA `7f0145e8744fa0181a54a8281dd6d0aa0717639d`，实际成功：30/30 unit（7 controller + 23 store），9/9 UI，合计39/39。之前文字、收藏复用、照片裁剪取消测试均已通过。不能推导未覆盖场景通过。
- 365天/1000摆放共享素材归档 fixture 已通过（不是1000张独立图）；独立大归档201,578,159 bytes/16张真实编码图通过，约12.37秒组合操作（CI模拟器，不是UI延迟或真机指标）。
- M09a 控制器测试已通过进入/停留/取消/重入/打开、有效落贴判定；实际触觉与视觉连续性未测。普通真实入口已有9条 UI 用例，不能替代整个矩阵。
- 用户对第一版初步评价“还算 OK”；无全量视觉验收、无完整性能分析和设备回归。本次先保守标记 P/N，任何整行没有完整证据不置 PASS。初始共 73 行，所有行待逐项闭环；不是 73 个全新功能。

## 1. 功能闭环（F）

| ID | 原规格 | 功能与预期效果（逐项验收） | 验证标准 | 类型 | 状态 | 证据 |
|---|---|---|---|---|---|---|
| F01 | 5.1a | 真实收藏托盘：四列、短日期、Recent/All、名称/日期搜索、中/大尺寸、空状态相机/相册 | 现有真实数据和点击路径；验证过滤、尺寸、空状态 | U/V | P | B0部分覆盖 |
| F02 | 5.1b | 点击素材直接落入当前纸面并选中；多选确定性排版、批量原子提交、取消零写入 | 真实入口单选/多选/取消→重启，核对实例数/位置 | U/S | P | B0部分覆盖 |
| F03 | 5.1c | 长按收藏素材连续拖出托盘，同一手指可落贴或跨日；取消返回原托盘和筛选滚动位置 | 控制器+正常入口；取消、快速重复、无额外模式 | C/U/D | P | E-20261203-05（待CI） |
| F04 | 5.2a,7a | 贴纸、照片、文字均可拖动/缩放/旋转，控制点可用，锁定后不变形；选中可撤销 | 三种对象逐一验证坐标、锁定、重启与撤销 | S/U/D | P | B0部分覆盖 |
| F05 | 5.2b | 五种真实 alpha 轮廓、宽度、阴影、独立实例样式，编辑实际纸面实时预览、取消精确还原 | 同素材两个实例对照；预览/应用/取消/重启；透明孔洞和边缘截图 | S/U/V | P | E-20261203-07（待CI） |
| F06 | 5.2c | 图层前移/后移/置顶/置底，复制、删除、撤销、锁定解锁、更多或双击打开原图 | 每种动作在真实入口执行，核对顺序/几何/媒体保留 | S/U | P | — |
| F07 | 5.3a | 相机与相册直接入口，单图预览可保存/长按取贴，多图导入自动排版；加载、拒绝授权、取消和错误可恢复 | 单/多图和取消路径；无重复保存；系统相册/相机权限另验 | U/S/D | P | — |
| F08 | 5.3b | 原始/白边/拍立得/圆角，非破坏裁剪，直接裁剪控制点及数值替代；替换保留位置/旋转/缩放；原图可读，删除照片不损害贴纸 | 图片尺寸比例/原始 digest、裁剪取消/应用、替换及重启；同源依赖保留 | S/U/V | P | E-20261203-04（待CI） |
| F09 | 5.4a | 首条文字点纸面即写，独立文字块双击原地编辑；字体、字号、颜色、粗细、对齐、宽度；侧边控制点调整宽度并换行；清空不留空对象 | 中英长文本、换行、键盘、四种宽度、样式和撤销；阅读/导出一致 | S/U/V | P | E-20261203-04（待CI） |
| F10 | 5.5 | 视觉纸材选择、实际纸面实时预览，取消/撤销可还原；默认纸材与全局主题独立 | 三纸材×三主题，切换/取消/重启，新旧页相互独立 | S/U/V | P | E-20261203-02（待CI） |
| F11 | 6a,6b | 真实 Vision 取贴、450ms 左右长按、跨边缘同指连续落贴；跨日悬停/第二指/月份选择，原图可反复返回，区分来源/入口/目标日期 | C02-C08逐项；真实图片、跨日重复、原图保留 | C/S/U/D | P | — |
| F12 | 6c | 无主体/离开/取消/后台/无效落点不写；稳定 pending ID、重试/丢弃、进程死亡恢复；不可写 sidecar 时明确仅会话恢复 | 注入写入失败、恢复重试两次、取消及重启，无重复记录 | S/C/U/D | P | E-20261203-04（待CI） |
| F13 | 7a,7b | 点/双击/长按菜单/拖动/双指变换/控制点、空白滚动与纸面缩放、阅读相邻页、键盘和无障碍替代；冲突有唯一所有者 | 核心交互 C09-C12；无误触、退出可逆、语音辅助 | C/U/D | P | E-20261203-03（待CI） |
| F14 | 8.1 | 日历/时间线记忆、月份滑动/箭头/年月跳转/Today、文本和日期搜索、代表贴纸、草稿标记、过去空白日期；返回原滚动位置 | 日历/时间线/搜索打开同日记录；空页不创建；切换和恢复位置 | S/U/V | P | E-20261204-11（待CI） |
| F15 | 8.2 | 封面浏览/吸附/定位/搜索、完整读写/相邻翻阅、PNG/PDF 导出、整页删除确认及恢复 | 正常入口打开、导出内容/分页/字体/布局、删除取消/恢复/重启 | S/U/V | P | E-20261204-11（待CI） |
| F16 | 8.3 | 四列收藏、Recent/All、命名/搜索、时间/来源/使用日期、今日快速放置、指定日期、批量选中/移除；旧摆放不受删除收藏影响 | 真实入口搜索/命名/复用、批量/来源/使用日期与冷重启 | S/U/V | P | B0部分覆盖 |
| F17 | 8.4 | 主题/默认纸材、设备认证与后台遮挡、存储计量、引用安全清理、可扩展备份导入导出、最近删除/永久删除 | 正确/损坏/取消备份；认证和文件分享系统界面；原图和撤销引用安全 | S/U/D | P | B0部分覆盖 |
| F18 | cross-cutting | 一日一页、本地优先、原始图片不改写、版本兼容、统一 read/edit/export 几何、原子命令、撤销重做、无生产假素材 | 旧/新 manifest migration、重启、断电模拟、删除/恢复、导出视觉核对 | S/U/V | P | B0部分覆盖 |

## 2. 核心交互（C）

| ID | 原规格 | 功能与预期效果（逐项验收） | 验证标准 | 类型 | 状态 | 证据 |
|---|---|---|---|---|---|---|
| C01 | E1 | 正常入口动作数：写记录3步（不含输入）；保留单图/首次取贴4步（系统 picker 子步骤另列）；同图再取2步；托盘复用2步；可见记录打开1步 | 记录真实入口和点击次数，不用测试专用捷径；列系统步骤及失败恢复 | U/V | P | — |
| C02 | E2,M08 | 原图立即可见，后台预识别；长按命中真实主体，轻轮廓亮起、物件从原主体位置自然浮起、一次软触感；未识别有非阻塞反馈 | 真实 fixture Vision、无主体/识别中；对照原图/浮起帧、手感真机 | C/V/D | P | — |
| C03 | E2,M09 | 单一 held overlay、固定手指所有权/抓取锚点、大小/阴影/坐标连续；跨过边缘原图缩到固定角落，纸面出现；反向拖动不中断 | 连续录屏和坐标断言；逆向、快速跨边界、旧 frame 不可落贴 | C/U/V/D | P | E-20261203-06（待CI） |
| C04 | M09a | 进入有效日期：主题色背景、细边框、进度条，一次轻 selection；同格移动不重复震动；快速跨格限频150ms；离开清零并取消；无效格无反馈 | 控制器事件计数、离开/重入/换格/未来日期；进度画面及实体触感 | C/V/D | P | B0部分覆盖 |
| C05 | M09a | 停留1s 自动展开与第二指点击均产生一次独立软 impact；手指不松开，贴纸位置连续；打开不是保存，静止松手不能误贴 | 悬停/第二指/月切换/静止松手，检查零写入；真实双指与动效 | C/U/V/D | P | B0部分覆盖 |
| C06 | E2,M09 | 纸面有效落点提示与实际判定相同，越界/工具栏/旧 viewport 不落；进入新目标后主动移动才能落；预览与最终位置≤2pt | 不同宽度/长页/滚动/键盘，坐标断言；观察边界切换无鬼影 | C/S/V/D | P | E-20261203-06（待CI） |
| C07 | E2,M13 | 松手后自然贴合纸面（微小缩放/阴影收敛），稳定选中，工具栏不盖手指；成功仅在持久化完成后；慢保存显 pending，错误可重试/丢弃 | 同一落点几何、事务、失败注入、动画重入，检查无双写 | C/S/U/V/D | P | E-20261203-05（待CI） |
| C08 | E2 | 角落原图保留并返回同一来源；连续20次取贴/回原图/跨日放置，分析可复用，不反复打开 picker；退出恢复上下文 | 20次循环、取消、进程重启后按来源恢复；记录重复/丢失次数=0 | C/U/V/D | P | E-20261203-04（待CI） |
| C09 | E3,M10 | 单指直接移动，双指以指间中心缩放/旋转，稳定对象 ID；一指先松/重新抓取/中断，最终只提交一次；锁定不可变形 | UIKit 与 SwiftUI17+ 技术 spike 对比；坐标/次数断言及真实多指 | C/S/U/D | P | — |
| C10 | E3,M11 | 靠近纸面中心/边缘/其他物件时轻量对齐线，初始吸附5pt、脱离9pt；只在进入吸附时反馈一次；可自由脱离 | 吸附阈值/迟滞/多候选/快速离开，无强制网格或反复振动 | C/V/D | P | E-20261203-02（待CI） |
| C11 | E3,7a | 空白单指滚动、空白双指纸面缩放，物件优先，取贴优先，边缘返回不冲突；锁定仍可选中 | 手势所有权矩阵，模拟器状态/真实双指；滚动与坐标一致 | C/U/D | P | E-20261203-03（待CI） |
| C12 | E3 | 选中/取消工具栏占位固定；8–10pt视觉控制点与合理44pt触摸区不重叠；小对象可用；文字宽度与缩放区别 | 最小对象、320pt、旋转、小手柄、键盘；所有已约定动作仍可达 | U/V/D | P | E-20261203-03（待CI） |
| C13 | E3 | 单图/多图/多贴纸自动找空白；按照片比例一列/两列，保留既有物件，必要时延长纸面并滚到新对象；不强制模板 | 1/2/12张不同纵横比、已有长文本/对象和长纸；确定性/无无意重叠 | S/U/V | P | E-20261203-02（待CI） |

## 3. 全局动效（M）

| ID | 原规格 | 功能与预期效果（逐项验收） | 验证标准 | 类型 | 状态 | 证据 |
|---|---|---|---|---|---|---|
| M01 | M01 | 按钮/普通长按立即可见反馈；适合的物理表面微缩放，不缩触摸区 | 快速点按、禁用、重复、Reduce Motion；无延迟 | U/V/D | P | — |
| M02 | M02 | Time/Journals/Stickers 切换稳定底栏、局部淡变/指示状态；各自滚动、月份、筛选恢复 | A→B→A反复20次；保持状态，无闪白/残留 | U/V | P | E-20261203-05（待CI） |
| M03 | M03 | 月份跟随横滑方向，释放吸附，取消还原；固定日历行高/头部；纵滚与点击不冲突 | 30–70%拖动反向取消，快速左右切换、六行月 | U/V/D | P | E-20261203-05（待CI） |
| M04 | M04 | 时间线与封面原生滚动/惯性/吸附，无重复弹跳，滑动不误点 | 快慢滑动、暂停、点击、返回位置 | U/V/D | P | — |
| M05 | M05 | 日历/封面→手帐从真实来源展开；返回同源，交互式边缘返回可取消；源不存在用合适 fallback；iOS17兼容 | 稳定ID、正常入口、取消30–70%、20次进退、精确位置恢复 | U/V/D | P | E-20261203-08（设计对照） |
| M06 | M06 | 全局+打开今天，纸面自然显现；Done仅收编辑工具，纸面/滚动不跳；Back恢复原Tab | 编辑/空白/键盘/待保存/快速返回，核对数据和位置 | U/V | P | E-20261203-05（待CI） |
| M07 | M07 | 原图打开/关闭/下拉退出，缩略图与大图同源；阅读预览独立无误编辑；重复返回不丢上下文 | 读写两路径、退出取消、来源缺失 fallback | U/V/D | P | E-20261203-04（待CI） |
| M08 | M08 | 主体识别与拿起局部动效；原色和轮廓保留；同指抓取 | C02图像/录屏/事件证据 | C/V/D | P | — |
| M09 | M09,M09a | 跨边缘、目标日历、悬停打开、进入纸面、返回原图均可中断可反向；单一持有对象不闪烁 | C03-C08、M09a事件与实体手感；录屏 | C/U/V/D | P | E-20261203-06（待CI） |
| M10 | M10 | 拖动/缩放/旋转无插值滞后，松手从当前速度自然收敛（必要时），不会惯性漂移 | C09-C11、预览与持久化坐标、连续录屏 | C/V/D | P | — |
| M11 | M11 | 选择边界/控制点局部出现，工具栏不变高；对齐反馈克制 | C10/C12，不触发全纸面布局或重复震动 | U/V/D | P | E-20261203-02（待CI） |
| M12 | M12 | 托盘、样式、纸材面板跟手展开/折叠/关闭；释放速度决定收敛，取消还原；拖素材与拖面板不冲突 | 面板从中到大、下拉关闭、反向取消；20次，托盘滚动恢复 | U/V/D | P | E-20261203-04（待CI） |
| M13 | M13 | 落贴/新增/复制/删除/撤销/重做局部动效，位置准确；不重排无关内容，不提前成功 | C07/F06/F18，操作后立即反向；事务次数与视觉 | S/U/V/D | P | E-20261203-05（待CI） |
| M14 | M14 | 阅读相邻日期跟手横向翻阅，未完成拖动可取消，无阅读/编辑/照片缩放冲突 | 首末日期、反向取消、长页纵滚 | U/V/D | P | E-20261203-05（待CI） |
| M15 | M15 | 键盘、系统 picker、警告框、备份/隐私遵循原生过渡，不额外叠动画；后台遮挡立即 | 键盘与选中、拒绝权限、取消备份、锁屏、错误恢复 | U/D | P | — |
| M16 | MOTION implementation | 统一 motion policy；80–120ms微反馈、120–180ms选择、180–260ms局部、250–350ms低弹跳候选；原生转场优先；Reduce Motion短淡变/即时，禁止根视图跟随手指全局动画 | 源码走查、相同操作跨页面对照、减少动态效果；参数为待调假设 | C/V/D | P | E-20261203-05（待CI） |

## 4. 专业 UI（V）

| ID | 原规格 | 功能与预期效果（逐项验收） | 验证标准 | 类型 | 状态 | 证据 |
|---|---|---|---|---|---|---|
| V01 | E4,E5 | 先做基线与候选高保真对照，正常入口可交互原型；确定颜色/字体/间距/图标/线条/阴影/纹理统一规范；重大变化待审，不推翻已认可体验 | 完整页面清单、基线/候选图、评审记录和原型；原生方案与设计匹配 | V | P | E-20261203-08（设计对照） |
| V02 | E3 | 手帐空白/有内容/阅读/未选中/选中/变换/键盘/长页：内容第一，编辑工具第二，纸材质感克制，无固定矫情文案 | 每种状态、三主题、四宽度对照截图，逐页视觉审查 | U/V | P | — |
| V03 | E3 | 工具栏文字/相机/照片/贴纸/纸材入口明确，选中上下文工具，固定源图位置；小屏次要工具可横滚；无必经新步骤 | 对照全部 F 项入口与旧版可达性，44pt主控目标 | U/V | P | — |
| V04 | E2,E3 | 原图/取贴/目标日期/纸面/失败恢复/素材托盘/样式面板视觉统一，原色保留，轮廓与阴影细腻 | 真实咖啡/食物/植物/透明孔洞等素材截图与录屏；无工具覆盖手指 | V/D | P | E-20261203-07（待CI） |
| V05 | E4 | 日历：一天最多一个纸面印记；时间轴：真实当日内容的1–3件组合，文字摘要，独立于素材；稳定六行月与空状态 | 有/无记录、草稿、照片/文字/多贴、未来日期、6行月、三主题 | S/U/V | P | E-20261204-11（待CI） |
| V06 | E4 | 手帐封面为用户内容生成的真实纸面预览，轻纸边、留白、标题来自记录，阅读无编辑干扰；封面展开和返回位置一致 | 同页封面/读/编/导出并排比较，长内容和空页；M05/M14 | U/V | P | E-20261204-11（待CI） |
| V07 | E4 | 收藏四列、短英文日期、真实图片、留白、搜索/Recent/All/多选/详情不喧宾夺主；空库和批量清晰 | 空/1/大量、不同素材比例、详情/批选/删除状态 | U/V | P | E-20261203-07（待CI） |
| V08 | E4,E5 | 设置/搜索/年月跳转/权限/备份/最近删除/错误/隐私锁：克制原生、可读、无不必要装饰；中文字体回退与对比度验证 | 逐页截图、系统状态、三主题对比度；无障碍阅读 | U/V/D | P | — |

## 5. 性能与质量（Q）

| ID | 原规格 | 功能与预期效果（逐项验收） | 验证标准 | 类型 | 状态 | 证据 |
|---|---|---|---|---|---|---|
| Q01 | ENGINEERING capture | 隔离高频手势与业务数据、稳定 overlay、generation-tagged geometry；保留 capture window ownership | 性能 spike、更新次数和 hitches 前后对照；C03/C06回归 | C/P/V | P | E-20261203-06（待CI） |
| Q02 | ENGINEERING transforms | 比较 UIKit pan/pinch/rotation 与 SwiftUI17+，独立手势会话、以 centroid 累积 affine transform、单次提交 | 记录技术选择、冲突矩阵、真实手势限制与C09/C11 | C/P/D | N | — |
| Q03 | ENGINEERING alpha | Core Image morphology 或同等预计算轮廓，与旧方案边缘/半透明/孔洞对照，按 digest/style/radius/resolution 缓存，不在拖动帧内滤镜 | 对照图片、内存/耗时/重复渲染、边缘不裁切 | S/P/V | P | E-20261203-07（待CI） |
| Q04 | ENGINEERING media | 160/512/1600预览分级、后台ImageIO、请求合并/取消、邻页预取、内存限制、原图不改写 | 冷/热加载、快速滚动、重复请求和内存峰值；原图digest | S/P/U | P | E-20261203-07（待CI） |
| Q05 | ENGINEERING persistence | 串行增量持久化/可靠草稿日志、非主线程媒体写入、可恢复 pending、历史有界；不中断已证实原子性 | 迁移/断电/失败/撤销/重复提交/高频输入；主线程工作测量 | S/P | P | E-20261203-04（待CI） |
| Q06 | ENGINEERING layout | 精确文字测量与统一 read/edit/export 布局、逻辑坐标稳定；四宽度320/375/390/430、键盘、安全区、长中英文、多对象、三主题、6行月 | 自动化几何+截图；不支持的320用合成宽度，明确区别 | S/U/V | P | E-20261204-11（待CI） |
| Q07 | ENGINEERING observability | Signpost：photo decode/analysis/hold/route stable/drop preview/commit/first frame/scroll；Instruments Time Profiler/SwiftUI/Hitches | 基线及候选的设备/OS/样本数/冷暖/p50/p95/内存/掉帧数据 | P | N | — |
| Q08 | M-E,E2 | 触摸反馈P95≤100ms，热开页P95≤300ms，热识别长按阈值后P95≤100ms；持久保存P95≤500ms或明确pending（>150ms提示）；帧预算60Hz16.7ms/120Hz8.3ms | 测量点及工具明确；模拟器不能冒充真机，未达标记录原因和修复 | P/D | N | — |
| Q09 | ENGINEERING stress | 365天/1000摆放与>180MB独立图片归档；另外1000张不同素材滚动/检索/备份，记录内存、耗时、取消与损坏恢复 | 已有两个规模fixture仅覆盖前两项；新增独立素材压力与异常，保留摘要 | S/P/U | P | B0部分覆盖 |
| Q10 | M-D | VoiceOver语义/替代入口、Reduce Motion、44pt主控、对比度、长文字与系统键盘 | 模拟器可测无障碍树/几何；实体 VoiceOver/触感另验 | U/V/D | P | — |
| Q11 | cross-cutting | 最低iOS17、无非授权SDK/云传输、不破坏已认可路径；真实原生构建、回归全部通过 | 最低版本兼容/代码检查；全套CI和产物，新增测试覆盖正常与异常 | S/C/U | P | E-20261208-INTEGRATED-GREEN: 9bd2910 exact full 160 unit + 57 UI passed; latest CI10 remaining and compatibility/privacy/device checks open |

## 6. 最终验收（A）

| ID | 原规格 | 功能与预期效果（逐项验收） | 验证标准 | 类型 | 状态 | 证据 |
|---|---|---|---|---|---|---|
| A01 | M-A | 20次进入/返回、面板打开关闭、Tab切换与快速反向；无闪白、卡死、错页、误写、吞输入 | 正常入口自动化循环，状态与录屏证据 | U/V/D | N | — |
| A02 | M-B | 20次取贴/回原图/落贴、跨日与无效释放；零丢失/双写/鬼影，预览落点误差≤2pt | 控制器+正常入口+实际连续手势；坐标与记录数 | C/U/V/D | P | B0部分覆盖 |
| A03 | M-C | 移动/缩放/旋转组合、一指松开/再抓/中断、锁定与撤销；单次提交、滚动无冲突 | C09/C11的验收组，手势矩阵证据 | C/U/D | N | — |
| A04 | M-D | 全页面宽度/主题/键盘/大内容/减少动效/无障碍可用 | Q06/Q10全部通过后签字；截图/检查报告 | U/V/D | N | — |
| A05 | M-E | 性能目标实测、低开销、无不可接受卡顿，现有和候选对照；未达目标不标通过 | Q07/Q08/Q09报告、模拟器和真机证据分开 | P/D | N | — |
| A06 | E1 | 从首次打开到写作、保留照片、取贴、复用、跨日、撤销、回看、删除恢复、备份恢复完整旅程；保留已认可体验 | 实际入口逐路径记录步数/错误/恢复，评审对照；不虚构用户满意度 | U/V/D | N | — |
| A07 | delivery | 最终交付清单：所有软件验证关闭、无未解决回归、提交SHA/CI/截图/录屏/性能/兼容/缺陷；仅剩设备专属事项列给用户 | 逐条审计本表，代码改动后重跑相关和全回归；无豁免则无遗留功能 | S/C/U/V/P | N | — |

## 证据与交付记录（追加，不覆盖历史）
### B0 — 初始基线
- SHA: `7f0145e8744fa0181a54a8281dd6d0aa0717639d`；[CI 47089604607](https://github.com/EvieHe/moments/actions/runs/47089604607)。
- 具体既有 UI 证据：testWriteTodayAndOpenSameEntryFromAllThreeRoutesAfterRestart；testUnfinishedWritingAppearsInJournalsAfterRestart；testNewNotebookHasCleanNavigationAndNoBlankJournalAfterDone；testThemePersistsAndCancelPhotoSourceKeepsEditorOpen；testReuseStickerRotateAndRemoveCollectionWithoutDeletingPlacement；testEditorCollectionTapPlacesAndSelectsWithoutDateSelection；testAddIndependentTextUndoRedoAndRestart；testCollectionSearchRenameAndReuseToday；testPhotoReaderPreviewAndStyleCancelPreserveOriginal。仅限相应场景。
- 核心控制器：testHoverFeedbackOnlyOnEntryAndOpenAndNeverOnCancel，其他现有单元用例见 CI。大归档与长期摆放见上方基线。
- 初始全行闭环：0/73。已有能力不是0；是按本轮严格验收要求尚未形成完整证据链。

### 新证据模板（每条验收均填写）
| 字段 | 内容 |
|---|---|
| 证据ID / 需求ID | E-YYYYMMDD-N / Fxx、Cxx… |
| 版本 / 设备环境 | 完整SHA、iOS/Xcode、模拟器/真机、屏幕、主题、数据规模 |
| 测试步骤 | Given / When / Then，普通入口、正常与异常、反向/取消/重复 |
| 预期 / 实际 | 具体可观测值或视觉行为；对照原规格 |
| 结果 | PASS / FAIL / BLOCKED / D；不得无证据 PASS |
| 可复查证据 | CI链接与测试名、截图/录屏路径、日志/性能指标 |
| 缺陷及修复 | 根因、修复SHA、复测结果；未解决则留在表中 |

## 交付门禁
- G1 功能 F01–F18 完成可软件验收部分；G2 C01–C13；G3 M01–M16；G4 V01–V08（对照视觉稿及实现）；G5 Q01–Q11；G6 A01–A07。可交叉实施，但最终全部逐行核对，不允许把一个阶段的通过替代其他阶段。
- 真机留项必须限定：物理多指/连续抓取手感、Vision真实相册/相机授权、系统认证/文件交互、触感强度、真实显示刷新与设备性能、用户主观审美。其他可以用测试、截图、录屏、模拟器验证的先自行完成。无法访问的具体工具/产物标 BLOCKED，而不是一律转给用户。
- 最终报告给出 `PASS / D / FAIL / BLOCKED / I / P / N` 分布、所有未关闭ID及原因、可复查证据，不使用无依据完成率。只有软件项全闭环且无未解决回归时才进入真机最终验收；真机验收后才能宣称全量完成。

### E-20261203-01 — single overlay / alignment / paper preview
- IDs F10/C03/C06/C10/M09/M11/Q01. Design: replace conditional pair of held images with one stable root overlay, project actual landing from same controller math, no implicit animation on overlay. Do not change durable command. Introduce screen-point edge/center matching (5pt acquisition/9pt release, one haptic on new guide); initially only translation, not pinch/rotation. Stable object owner until normal gesture end; reset on route/background. Actual paper preview uses transient state; Apply writes once, Cancel/dismiss clears; no data change during preview. Keep current toolbar and sheet style.
- Implementation plus new geometry and alignment tests; CI pending. Source reverse, fresh-layout generation, actual velocity/centroid/gesture cancellation, high-frequency isolation, visual screenshots, haptics and paper chooser UI tests remain open. No row closed. Alignment candidate computation still on main; profile and avoid decoding peer images in drag path next.

### E-20261203-02 — crop handles, photo rows, cached guides and paper UI regression
- IDs F08/F10/C10/C13/M11. Direct crop normalized against unmodified original: four corners and translation, clamp minimum and opposite edge, keep sliders. Style draft only persists on Apply. Multi-photo portrait/square pairs use deterministic equal-top two-column layout; landscape/single remains centered; existing objects untouched; atomic batch and dedup preserved. Alignment candidates frozen at gesture start and use rotated bounds (not per-frame image read); corrected peer test fixture to avoid nearer center candidate. Added crop geometry, multi-photo row/undo/restart, theme/paper/undo store tests and normal-entry paper choice preview/cancel/apply/undo/restart UI test. CI pending. Photo style actual-paper live preview, all aspect mixes/12 photos and direct touch/visual inspection not closed.

### E-20261203-03 — inline text, intrinsic width and paper zoom
- 前批实证：[47098247744](https://github.com/EvieHe/moments/actions/runs/47098247744)，26ca3f78，36/36 unit（2 alignment, 8 capture, 26 store）+10/10 UI=46/46；纸材取消/应用/撤销/重启、裁剪与多图数据、单overlay落点几何、吸附迟滞均通过对应测试。201,578,159-byte archive 16 images ~12.62s。整行视觉/实体触感仍未闭环。
- IDs F09/F13/C11/C12/Q06. Design: existing independent text double-tap or contextual accessible action opens inline field, with a local draft and explicit Done, main Done/Back or background flush. Commit once, blank removes, failure retains current editor; original primary durable input unchanged. Add intrinsic width handle preserving rotated leading corner; use transient proposal, not persistence during drag. Blank-only MagnifyGesture scales paper layout (1–2x) with two-axis scrolling; retain physical-gesture and zoom-anchor verification. Existing creation style dialog retained. New reflow math tests and actual UI edit/undo/relaunch test. CI pending. Local independent draft not yet durable per-character if process is killed before flush; exact typography, handle hit areas, zoom centroid, conflict/cancellation and visual/device tests open. No row closed.

### E-20261203-04 — reversible source, live styles, tray and durable inline edits
- IDs F05/F08/F09/F12/C03/C08/M07/M09/M12/Q05. Existing independent text now persists every accepted change using per-object history grouping, including clear/retype and stable insertion index. Explicit Done closes history; prior local-only draft risk addressed, but synchronous full-manifest write performance remains Q05. Added crash/reopen/undo store test. Real-paper style proposal is transient (sticker medium/large, photo large initially with medium option); cancel/dismiss clears, apply commits once. Existing creation sheet kept. Tray handle uses live gesture translation and predicted release to settle, no motion on sticker finger; Reduce Motion disables settle animation. Source thumbnail dwell 0.55s returns to original with same held object, enter photo interior before leaving again; moving away cancels; controller test checks single final commit. Initial dwell value is a tuning decision, not a measured preference. All pending native CI, visual and real touch evidence open; no whole row closed. Tray scroll retention, stale frame generation, same-anchor motion, actual preview visibility and broader page transitions still open.

### E-20261203-05 — scoped navigation motion and fresh layout gate
- Prior CI [47100362214](https://github.com/EvieHe/moments/actions/runs/47100362214) at 16b7a74: 39/39 unit (2 alignment, 9 capture, 28 store) + 11/11 UI = 50/50. Durable inline edits, reversible held source and actual inline UI passed; 201,578,159-byte archive 16 images ~13.01s. No real-device verification. Rows remain open for complete scope.
- IDs C06/C07/M02/M03/M05/M06/M13/M14/M16/F14/F03/Q01. Add epoch-tagged geometry in production, discard old route layout and require fresh paper+viewport before drop; controller fixture regression. Centralize restrained route/panel/local animations, honor Reduce Motion. Ordinary route enter/exit and Done use scoped animation; capture stays separate. Read-only edge gesture follows finger and commits only on threshold; adjacent direction transition, no full native shared-element/interactive source reveal yet. Fixed six-row calendar, limited drag preview and direction commit; target calendar remains independent and invalidates layout on month change. Collection/tray separate scroll anchors; remove artificial delay before opening picker. Post-commit local sticker settle, no persistence from animation. Added policy tests and normal repeated navigation UI regression. CI pending; source-anchored zoom, exact restoration, fully interactive month/adjacent transition, velocity continuity, true frame profiling and 20-cycle evidence remain open. No row closed.

### E-20261203-06 — isolated high-frequency held presentation
- IDs Q01/C03/C06/M09. Pointer samples no longer @Published on PersonalCapture; one lightweight CaptureHeldPresentation snapshot publishes only actual rect/readiness changes. Held overlay and paper boundary subscribe separately; root still observes route/held/target transitions. Removed repeated false publication on source-return cancellation. Unit test expects 30 moves to produce zero root controller publications and at least 25 presentation changes, same projection. This is an architectural test, not FPS evidence. CI pending; profile SwiftUI body/hitches and real display latency, mask/image decoding optimization and gesture ownership remain open. No row closed.

### E-20261203-07 — bounded thumbnail pipeline and contour cache
- IDs F05/Q03/Q04/V04/V07. Apple ImageIO thumbnail sizing/transform and Core Image morphologyMaximum APIs verified in official docs (https://developer.apple.com/documentation/imageio/kcgimagesourcethumbnailmaxpixelsize, https://developer.apple.com/documentation/coreimage/cimorphologymaximum). 160px list/calendar and 512px timeline art decoded on a serial background queue; duplicate URL+tier requests coalesce, cache 24MiB/180 entries, task cancellation prevents stale view assignment. Detail tier exists but existing 1600px synchronous paper/source/export path deliberately unchanged in this increment to preserve geometry and export correctness. Original immutable media bytes retained. Padded alpha maximum cached by retained UIImage identity, exact raster geometry/radius, 24MiB/128 entries; previous multi-ring Canvas fallback if filter fails. Color/art remains separate, card/original unchanged. First miss can still render synchronously; no claim of measured frame improvements. Added thumbnail coalescing/resolution/original-byte and pixel-level padded outline/internal hole tests. CI pending. Neighbour prefetch, cache invalidation on all cleanup paths, cold mask timing/visual parity, full detail decode and real-device profiling remain open. No row closed.

### E-20261203-08 — design comparison only
- V01/V06/M05: [VISUAL-REVIEW.md](VISUAL-REVIEW.md) and [interactive cover comparison](visual-review/cover-comparison.html). Source-based structural baseline A, same sample content in candidate B, source-oriented enter/return, edge cancel, theme and reduced-motion controls. Not a native screenshot, not a production UI replacement; browser/native validation and actual visual review remain open. The cover strategy and page-by-page review checklist explicitly preserve current paths and require native comparison. Prior 47109358197 cancelled when superseded; current cumulative code CI [47110101709](https://github.com/EvieHe/moments/actions/runs/47110101709) running at fd73af2. No row closed.

### E-20261203-09 — P0 device feedback / normal entry and source continuity
- User feedback: all normal journal entries editable; existing journal must allow photo→subject→same paper→source repeat; expandable free board with zoom out and fit placed objects. This supersedes reader-first default; Done still supports read-only. Retain all previous 73 tasks. IDs F13/F15/C03/C08/C11/Q06. This commit addresses normal entry and same-day source continuity: stable mounted paper during photo route, preserve zoom, remove forced scroll-to-top, no route offset animation during held gesture, source thumbnail remains beside scrollable tools, fallback from existing photos. No claim of physical validation. Board extension/fit in follow-up. Prior 47110101709: 46/46 unit, 10/12 UI, failures tray and reopened paper chooser. Removed normal open animation and tray open animation, stable material identifiers; updated regression tests for new entry semantics. CI pending; no rows closed.

### E-20261203-10 — expandable logical canvas / fit all
- IDs C11/F13/Q06/F18. Preserve 340-point logical coordinate system across expanded signed extents; map screen points through board geometry and actual basis region, not total workspace width. Four-direction growth on native pan reaching edges; reserve is view-only. Object transform can land outside previous bounds; fit visible occupied rotated bounds, zoom below 100%, plus/minus controls, no data rewrite on viewport change. Export includes expanded signed extents. Backup and pending validation accept signed coordinates, bounded at ±1000 logical pages for safety, not literally unlimited memory. Existing media immutable. Tests for coordinate roundtrip, fit geometry and drop basis. CI pending; native scrolling/fit anchor and actual gestures, collision-free extended automatic placement, text precise geometry and signed backup roundtrip still need verification. No row closed.

### E-20261203-11 — P0 regression evidence additions
- C06/C08/C11/F13/F18: store test signed pending placement → restart → undo/redo → backup/restore retains source bytes and prior items; controller test on expanded board checks held size based on 340-point basis and final logical center maps back to preview. UI test actual existing photo journal opens editable, zooms out, fits, returns to original twice and retains zoom; captures simulator attachment. Synthetic photo fixture; no claim of native Vision/real finger motion or viewport pixel parity. New cumulative CI pending.

### E-20261204-01 — P0 anchor/rebase, transform and capture safety
- Latest bf4560e CI 47140443925 reported failure; job 144374144520 cancelled, log endpoint BlobNotFound, no readable build/test proof. Do not infer compile failure. Configure no cancellation of active job on next push and upload raw xcodebuild log/summary even on failure. Native CI still required.
- C06/C09/C11/C13/F13/Q02/Q06: same logical anchor drives scroll rebase for pinch, zoom and extension; coalesce offset correction and clamp to current viewport; fit cancels queued rebases. MagnifyGesture start anchor compensates center during scale+rotation, retain last component on finger release and reset cancelled session, still requires native pinch/re-grab evidence (rotation-only remains center based). Bounded nearest-first free placement in signed canvas; no search proportional to board size. Capture release records final finger and requires movement after crossing photo boundary; source image gets scoped motion while destination frame remains stable. Tests for geometry, anchored rotation, signed placement and stationary release. No claim of real-device or full CI success. P0 first; visual, Q07/Q08 and A gates remain open.

### E-20261204-02 — remove media encode/write from drop critical path
- C07/F11/F12/Q05: new asynchronous staging API takes CGImage plus original bytes, performs PNG encode, hash and immutable media write on user-initiated worker. Serial transaction authority remains main actor, durable sidecar and idempotent manifest commit unchanged, cleanup/archive replacement blocked while staging. Pending translucent art at same logical position; delay status indicator by 150ms; disable additional input while saving and preserve retry/discard. Original bytes unchanged. New async store test pending-before-commit, same id retry, restart and original bytes. If process is killed before sidecar creation, only orphan immutable files can remain; that attempt is not acknowledged as saved. Main-thread whole-manifest encoding remains, to be measured before replacing with incremental journal. CI 47227798748 was still running at previous commit, no cancellation; cumulative CI pending. No whole row closed.

### E-20261204-03 — observable P0 performance and repeated controller regression
- Q07/C08/A02/Q08: local-only os_signpost spans PhotoPreviewDecode, VisionSubjectAnalysis, HoldThresholdToLift, RouteToLayout, StagePlacementMedia, DropToDurableCommit, ManifestPersist, ThumbnailDecode, plus ValidDropPreview event. Names contain no personal data, no telemetry. RouteToLayout measures layout availability, not display frame; hold metric starts at recognizer threshold, not touch down. Failed/cancelled spans not a success metric. Test reports nearest-rank p50/p95 from 20 cached controller lifts and 20 distinct synthetic 512px media writes; asserts same source across repeated/cross-date controller cycles, exactly once commit and persisted count. Not real Vision, real finger, large photo stress, first frame/hitches or device measurements. CI pending. Preserve prior full acceptance requirements. No row closed.

### E-20261204-04 — native real-paper cover and quiet browse surfaces
- V01/V05/V06/V07/F15/Q04/Q06. Based on the existing A/B design comparison and user instruction to complete remaining work without repeated decisions, implement B as the default native cover, retain 267x358 horizontal browsing/scroll anchor/accessibility date+title. No new controls or content. Shared JournalPaperHeader for edit/read/export/cover; JournalStaticCanvas uses the same PaperObjectArt and logical board mapping, cover loads only visible items at medium tier asynchronously, hides loading spinner; export uses the same static renderer at full extent. Quiet unselected date cells and collection tile tint, preserve meaningful target feedback and actual media colors. New visible-crop geometry test and normal cover screenshot attachment. Native screenshot not yet visually reviewed; no claim of pixel-identical layout, complete source-anchored transition, or final aesthetic approval. Previous visual comparison A remains documented. Full cumulative CI pending; no row closed.

### E-20261204-05 — first P0 CI result and hidden chrome regression fix
- [47227798748](https://github.com/EvieHe/moments/actions/runs/47227798748), SHA 18b57a6e: native build succeeded, 55/55 unit (2 media, 3 motion, 2 alignment, 6 board geometry, 13 capture, 29 store); 12/13 UI. Previous tray and paper chooser failures are resolved at this SHA. New existing-photo UI case failed at line 375: two Back buttons exposed after opening original (sparse tree log contains Back and chevron.left/Back). This is an accessibility/navigation defect, not a test to skip.
- C08/F13/M07/Q10: keep only paper content mounted while photo is foreground. Replace hidden navigation/toolbar with equal-height inert placeholders and noninteractive source anchor; explicitly exclude content from hit-testing/accessibility. Photo back gets distinct semantic label and ID. Updated UI asserts old Back, Done and Add photo absent while photo is visible, actual photo-back hittable, same zoom restored twice. Cumulative test pending; no whole row closed. Logs artifact successfully attached on failed run. 96c139b CI running; 2ee6fb native cover queued. New cumulative SHA must be verified before acceptance.

### E-20261204-06 — measured text geometry and rotated reflow
- F09/C11/Q06/V02/V06: replace character-count height estimate with UIKit glyph measurement using the same UIFont as SwiftUI text/input; bounded cache, explicit newline/Chinese/Latin font fallback. Primary and independent text reflow preserve rotated top anchor and signed bounds. Existing centers are not migrated or rewritten; old approximate text frame heights may change to match measured content. New test distinguishes equal character counts with different glyph widths, trailing newline and rotated top anchor. Native visual text parity/keyboard and long multilingual layout remain to verify. CI pending, no whole row closed.

### E-20261204-07 — source-anchored cover flight
- M05/M06/M14/V06: normal cover entry records actual fully visible source rectangle, switches real editor to final geometry immediately, overlays one inert animated real-paper preview from source to destination and fades into editor. Return restores selected cover anchor and reverses the sheet. Clipped/unavailable source, Reduce Motion, different destination or capture use safe fallback; no touch routing through animated view. Geometry tests exact endpoints and clipping; native interactive edge cancel and actual screenshot/frame inspection remain open. This is a scoped visual transition, not native interactive shared-element completion. Cumulative CI pending; no row closed.

### E-20261204-08 — held-edge pan and workspace extension
- C03/C06/C11/F11/F13: held pointer near viewport edges drives a bounded native scroll offset loop (dead zone, quadratic speed capped at 420pt/s, expansion throttle); extension reuses signed logical workspace. Top calendar and source thumbnail remain excluded from auto-pan; no pointer movement after release/cancel/route exit/background. Explicit navigation still owns its targets. No extra mode. Added pure edge/dead-zone/exclusion tests. This is source-level implementation; physical scrolling, exact drop during moving geometry and cancellation require native repeated evidence. CI pending; no row closed.

### E-20261204-09 — background paper art and bounded neighbour warming
- Q04/Q06/C09/C11: paper object views independently request 1600px detail decode off-main, reuse existing medium or detail cache; root and alignment peer scan no longer synchronously decode every page item. Original-thumbnail fallback loads small tier; 2 neighbouring pages warm at most 3 medium items each. Immediately committed sticker seeds existing bounded detail cache. New stickers persist optional actual media aspect from ImageIO metadata, used in board/fit/export/auto-placement geometry; legacy records retain conservative default unless real image available. Cleanup invalidates thumbnail and contour caches. Store test verifies actual 3:1 aspect, async detail, same persisted record and bytes. Native UI and memory/hitch proof pending. No whole row closed.
- CI [47228616230](https://github.com/EvieHe/moments/actions/runs/47228616230) SHA 96c139b: 58/58 unit, 12/13 UI; same previously diagnosed Back duplication (before 7004944). 20 controller cached fixture lifts p50 0.032ms/p95 0.0559ms; 20 synthetic 512px media commits p50 5.029ms/p95 7.466ms, all persisted. These are simulator fixture operations, not touch-to-display latency or full-sized real photo performance. New cumulative CI must confirm correction.

### E-20261204-10 — native visual evidence and 20-cycle navigation regression
- V01–V08/A01/Q10: existing XCUI fixture screenshot helper retains full screenshot attachments and emits compact, chunked JPEG previews in test logs (only isolated synthetic test notebook; no product telemetry). Added screenshots of blank calendar/editor/collection, Moss settings, material tray, sticker style, in addition to real-paper cover, reader, photo/style and existing journal return. New 20 normal cover open/back UI loop checks default editing, unchanged text, no duplicate journal and source location within 3pt. This is not interactive multi-touch or motion frame evidence. Latest cumulative run must succeed and actual emitted pixels must be reviewed before marking any visual row closed. Current environment cannot directly inspect xcresult binary; log image path is a review mechanism, not proof until execution.

### E-20261204-11 — browsing hierarchy after user device feedback
- Prior cumulative CI [47231598290](https://github.com/EvieHe/moments/actions/runs/47231598290), SHA ef80f6c: 63/63 unit + 14/14 UI, TEST SUCCEEDED. 20 cover returns passed. Existing-photo hidden chrome regression resolved at this SHA. 20 synthetic 512px commits p50 3.543ms/p95 4.398ms; cached controller lift p95 0.060ms; not device frame metrics. Inspected emitted native screenshots Actual-paper-cover, Cover-after-20-returns, Calendar-empty and Editor-photo-selected: real paper cover renders but single synthetic photo sample doesn't exercise multi-object journals; large whitespace and prior height crop are observable design issues. No whole row closed based on those four screenshots.
- F14/F15/V05/V06/Q06: user says browse surfaces confusingly look like individual stickers. [BROWSE-CONTENT.md](BROWSE-CONTENT.md) specifies calendar single paper mark, timeline 1–3 genuine distinct media on compact sheet with actual text caption, cover fits all authored objects in actual arrangement, independent collection unchanged. Photo/text-only/draft cases explicit. New pure selection and expanded-board fit tests. No schema/data write. Design tradeoff: extreme board zoomed down, timeline editorial selection not an authored layout; no invented duplicates. New cumulative CI and multi-content native visual review pending.

### E-20261204-12 — mixed-content native browse fixture
- Add actual normal-entry UI test for one journal containing a note, photo, two distinct cutouts; calendar, timeline and cover all open same editable composition with two stickers, one photo and unchanged note; collection has exactly two independent assets. Emit native screenshot of calendar/timeline/cover/editor/collection for visual comparison. Synthetic media, not user data. CI 47234262381 at f0135a9 failed before accessible job steps (3s run, log BlobNotFound), cannot classify as code/test failure; cumulative rerun pending. No rows closed.

### E-20261204-13 — approved Curved/Broken visual icon family
- V01/V03/V04/V05/V07/V08/Q10: replace app-specific chrome SF Symbols with bundled Iconly Curved/Broken, Bold selected nav and original matching specialty glyphs. Preserve labels/actions/layout and data. Source/license in ICON-SYSTEM.md; lightweight preview uses same SVG files. Brand candidate only; no chosen home-screen AppIcon. Prior browse CI failure not diagnosed (log endpoint timeout). Cumulative CI and native visual inspection pending; no row closed.

### E-20261204-14 — P0 launch incident / reversible runtime recovery
- User reports over-install of latest build immediately exits signal 11. Head 6003daf, CI 47240327112 failure, job 144729945737 logs return BlobNotFound. No device symbolicated crash report; SVG is not proven root cause. Last green simulator SHA ef80f6c (63 unit + 14 UI). Compare shows no storage/schema/capture/app-entry changes. Recovery 76cd00c restores PersonalRoot, JournalPaperPreview, PaperObjectEditor from ef80f6c and excludes MomentIcons.xcassets from XcodeGen active build; MomentIcon uses SF Symbols. Design assets, browsing component, documents, storage and history retained. Containment, not root-cause fix. Temporarily reverts browse composition and Iconly appearance, not editor/board or data. Original commits 3d8a8a2 and 6003daf preserve implementations for isolated reintroduction.
- Add three cold relaunches using existing persisted legacy photo notebook, no fixture reinjection; retain mixed content test. Icon tests now test fallback availability and naming contract, not disabled asset loading. CI and physical over-install launch remain required. Next: symbolicated device crash report, verify retained content, isolate browse and rasterized icons independently before re-enabling. No delete/reinstall, data reset or migration. Affected visual rows remain open.

### E-20261204-15 — user device feedback: frameless browsing and compact library controls
- User confirms local AppIcon/XcodeGen and deep generic SwiftUI stack overflow repairs, successful device launch. Remote HEAD at start remains 8e7c9b2; exact local changes unavailable. Add captureSurface and route type-erasure boundaries on remote without modifying project.yml or storage. Preserve local tested configuration during merge; no claim the remote build has passed device launch.
- V05/V07/F14/F16: weekly solid horizontal rules, no per-date tile or sticker frame; underline today, transient hover highlight/progress retained; real unframed timeline 1–3 media, no fake text graphic; no collection cell background. Single top-right menu on Stickers for search/filter/select/settings; conditional search and close/reset, same filter/search/select in tray toolbar. Update existing search/reuse UI test to exercise menu, filters, selection, and hidden search state. Retain four-column layout and data. Native CI/visual review pending.


### E-20261204-16 — maintenance handoff / P0 launch verification blocked
- Reviewed branch HEAD `4bd19852ffc6dbaa59b081f87b1bb005c531f2c7`, handoff, acceptance, verification, app entry, store startup, root routing and latest changes. Last successful cumulative simulator run remains [47231598290](https://github.com/EvieHe/moments/actions/runs/47231598290), SHA ef80f6c, 63 unit + 14 UI. It does not validate current code.
- [47245254898](https://github.com/EvieHe/moments/actions/runs/47245254898) attempt 1 job 144746787711 failed after ~1 second, steps empty; job log returned BlobNotFound. Re-ran failed job for identical SHA; attempt 2 job 144753547167 failed after ~2 seconds, steps empty and log again BlobNotFound. No checkout/XcodeGen/xcodebuild evidence. Root cause of CI failure unknown; do not classify as compilation or test failure. Q11 BLOCKED until a macOS runner executes and produces readable build/test evidence.
- P0 launch: remote already contains partial AnyView route boundaries, active vector icon assets excluded by project.yml, and persisted legacy photo notebook three-relaunch UI regression (not yet executed at this SHA). Local successful launch and local AppIcon/XcodeGen/type-depth changes are reported in E-15; exact local diff and symbolicated crash absent. Do not claim the remote launch issue is resolved. No runtime or storage changes made this turn; no row closed.
- Recovery gate: obtain local known-good diff or symbolicated .ips; preserve bundle identifier, application support directory and notebook/media; never delete app or reset data to hide failure. Compare local fixes against HEAD, isolate any necessary runtime change from visual changes, build/test current source and exercise clean launch plus over-install with existing notebook, three cold relaunches and normal navigation. Only reintroduce icon assets independently after P0 passes. Keep all existing acceptance IDs and design direction.

### E-20261204-17 — symbolicated device root cause and successful over-install
- Q11: obtained the iPhone crash report for baseline `6003daf`. On iPhone 15 Pro Max, iOS 27.2.1 (24B156), first SwiftUI layout failed with `EXC_BAD_ACCESS/SIGSEGV`; the main-thread stack recursively decoded generic metadata and ended at `PersonalRoot.captureSurface`. This confirms the deep result-builder concrete type as the launch crash path. The remote recovery now has stronger type-erasure boundaries than the locally verified branch-level wrappers, so retain the remote implementation during rebase. No storage or migration code is involved.
- Baseline also failed device asset compilation because the icon-only catalog had no `AppIcon` while XcodeGen emitted `ASSETCATALOG_COMPILER_APPICON_NAME=AppIcon`. Keep the vector catalog excluded and explicitly clear that setting until a home-screen icon is approved. With Xcode 26.6, signed Debug build succeeded, over-installed `com.eviehe.moments.personal` without uninstall/data reset, and launched against the existing notebook/media. Console-attached launch survived first layout; independent foreground launch remained running as PID 8564. Version `0.1.0 (1)`. The requested deployment pass did not run unit/UI suites; Q11 remains BLOCKED only for the separately documented CI runner evidence gap, and no whole row is closed.


### E-20261204-18 — approved visual refinement, responsive cover and balanced navigation
- IDs F01/F14–F16/V01–V08/M02/M05/Q06/Q10/Q11. [Visual system](VISUAL-SYSTEM.md) records user approval of nine scopes and larger cover/side plus. Default browsing drops card-style cutout frames without mutating authored items; stronger week rules and larger marks, flat time tabs, responsive frameless timeline with text-only/date-only handling; collection keeps the existing one-menu controls, larger transparent art and unframed detail. Responsive near-full viewport cover uses fit-all signed geometry, three equal destinations plus reserved independent trailing action; quiet toolbar, rounded native glyphs and original peeled-sticker drawing, lighter paper grain and functional placeholder. No asset catalog reactivation, bundle ID/storage/capture state changes. Unit geometry/card-style test and mixed-content UI sizing/nav assertions added; existing cover/cold-launch tests retained. Native CI, screenshots, full icon/AppIcon selection, detailed tool prioritization, and device regression remain pending. No row closed.


### E-20261204-19 — visual regression guard and CI evidence
- Preserve original 49pt cross-date capture cells, scaled marks and target hit region; use larger 61pt rows only for ordinary browsing. This prevents a visual density change from unnecessarily increasing the active target calendar's height. No change to gesture ownership or persistence. Prior visual SHA 8c62f7c [run 47250258260](https://github.com/EvieHe/moments/actions/runs/47250258260) failed before first job step (job 144763872644, ~1s, empty steps). No compilation/test outcome, Q11 remains BLOCKED. Current cumulative SHA requires CI and native review. No row closed.


### E-20261204-20 — approved brand and full icon assets
- V01/V03/V04/V07/V08/Q10/Q11: choose existing continuous m mark as desktop brand, opaque 1024px RGB PNG in AppIcon.appiconset and exact SVG source. Restore approved Curved/Broken and selected glyphs via small UIImage-based MomentIcon with SF fallback; cover custom product controls and keep native menu glyphs native. Configure actual AppIcon instead of an empty name, leave the fixed root type boundaries, bundle ID, local store and capture unchanged. Added catalog-name regression test. PNG encoding checked against decoded original pixels. User owns native installation/visual acceptance; no software or device PASS asserted from static generation. No whole row closed.


### E-20261204-21 — two destinations and restrained calendar
- Implemented approved English neutral calendar, actual monthly summary, unified two-tab dock and Library subsections. Updated navigation tests. No data or capture routing changes; device acceptance by user. [Design](TWO-DESTINATIONS.md).


### E-20261204-22 — centered creation action
- User prefers symmetric Time / + / Library. Remove enclosing capsule; equal flexible side destinations, fixed 54pt neutral central plus, shared icon style and minimal active underline. Preserve write-today route and both subsections. Update geometry assertions for centered action and symmetry. Device acceptance by user.

### Bottom navigation refinement — icon only
- Remove visible Time/Library labels; retain accessibility names, identifiers and original routes. Equal side widths and centered plus unchanged.


### Sticker drawer visual refinement
- Replaced old full-screen form with draggable preview sheet, composed from real saved sticker and source photo if available. Save to Photos and Share export the preview PNG. Existing actions moved into menu; adjusted corresponding UI test selectors. No persisted schema or editing/capture changes. Device acceptance pending user.


### E-20261204-23 — approved browse and drawer refinement
- Removed inset sticker preview background; smaller subject on continuous ivory. Unified segmented headers, icon-only dock without underline, editorial timeline, daily calendar banners, large rounded cover with bottom date and retained swipe/open/return. Added optional collection metadata and actual thumbnail tabs with create/rename/move/delete (deletion unfiles). Existing data and capture route unchanged. [Design](BROWSE-REFINEMENT-DEC04.md). Device acceptance by user.


### Calendar A contrast and readability
- Approved calendar-only palette, larger adaptive date thumbnails, left-aligned English month/year and stronger arrow glyphs, subtle contour shadow. Existing capture target layout and stored artwork unchanged. Device acceptance by user.


### Brand selection — final user-selected monochrome brand asset replacement (2026-12-04)
- V01/V08/Q10: latest baseline 99762ae. Trace the approved reference silhouette into a shared smooth vector path; preserve eyes and two lower-left dots, no upper-right circle. Full-bleed opaque 1024px AppIcon, transparent template and dark/light source variants, preview updated; existing privacy unlock brand uses fixed charcoal. Existing AppIcon catalog configuration unchanged. No functional icon, navigation, capture, persistence or bundle ID changes. Static raster encoding/pixel round-trip and landmark checks performed; user owns native visual acceptance. No whole row closed.


### Calendar A — lighter date cells
- Reduce browse tile opacity to 55%, soften ordinary date labels, remove visible browse month arrows while preserving swipe, month picker and accessibility month actions. Target calendar untouched. Update month-context regression to swipe. Device acceptance by user.


### UX-P0-08 — calendar swipe must not open a date
User-reported regression. Ordinary date cells use explicit tap-only primitive button style, separate from target placement buttons; drag state suppresses date activation, and visible-month/route checks reject stale date actions. Existing month threshold and visual layout unchanged. Added gesture-state and repeated swipe/short drag/normal tap regression cases. Source implementation complete; device acceptance pending user. No cooldown or change to persisted data.


### UX-P0-06 — collection reuse in editor
Reused existing horizontal collection tabs in the sticker tray, keeping independent category, query, recent filter, focus and scroll state. Tray tap, hold-to-drag, batch add and create flows unchanged. Main library keeps collection management. Clear filters is available on no-match states, and All/Recently used no longer silently resets the selected category. Added regression fixture for a named collection with independent home/tray recent states. Static source implementation; device acceptance by user.


### UX second batch — collection entry, original viewing, cross-date affordance
P1-16: empty named collection offers Add stickers, existing collection menu offers the same entry; multiselect moves only on explicit confirmation when already filed elsewhere. Existing media and journal placements untouched. P1-20: View original opens the existing reading-photo component inside the sticker drawer; explicit Extract more stickers retains the prior capture path. P0-03: existing held-only Other dates header gets a restrained capsule without changing top hit region, hover duration or drag state machine. P0-03 remains device acceptance pending. Added named collection entry regression. No schema change.


### UX-P1-19 / P1-20 — adaptive drawer artwork and direct source viewing
Keep continuous ivory background and generous whitespace. Subject fitting responds to wide/tall aspect ratio, with subtle alpha-contour contact shadow; preview and export share artwork geometry. Tapping actual source image opens the existing reading viewer; no extra visible control or export overlay. Regression fixture covers read-only source preview, returning to the same drawer, then back to library. Device acceptance pending.


### UX third batch — direct text and append feedback
P1-01: existing primary-note behavior remains; subsequent independent text is created directly on paper using the existing inline edit/auto-save/undo transaction. Empty provisional objects are not saved. Style editing remains separate. P1-03: single/multi photo append requests end-of-paper reveal and reports duplicate/no-op imports honestly. Existing import data/order unchanged. P1-04 partial: selected-state Deselect is pinned outside the scrollable tools; source thumbnail stays in its existing trailing slot; no actions removed or visual restyle. Regression cases updated for direct text/undo/restart and blank note. Device acceptance pending; precise reveal and keyboard scroll interaction still need checking.


### UX-P1-11 — calendar browse position
Remember vertical offset on ordinary calendar departure to a journal, Timeline or Library; restore on reappearance, clamped to the actual content size. Explicit month changes invalidate the remembered offset. No scroll gesture interception; target placement calendar untouched. Added banner round-trip position regression. Device validation pending; no claim of measured pixel accuracy.


### UX fourth batch — collection selection, cover crop, search return
P1-18: compact selection-only toolbar, explicit count/cancel/move/remove, selected keys restricted to visible filter results. Move out of collection distinct from removal from library. P1-14: long narrow cover uses a bounded first viewport at readable scale, preserving actual positions; wide freeform boards retain full composition fit, full journal and cover flight unchanged. P2-02: search results use actual date/text/media, keep query and selected result anchor when returning. Added long-cover and search-return regressions. No schema changes. Device acceptance pending.


### UX-P1-21 — sticker export choices
Default remains the existing source-photo composition (or card if no source). Optional PNG is the actual cutout pixels with alpha, without paper/shadow/text; Card uses existing single-subject dated artwork. Horizontal page swipe and compact capsule controls share one format state. Save and Share use the selected format; selection is captured before the asynchronous Photos authorization. No change to original data or default capture. Added UI regression for default, switching, source access and dismissal. Photos/share output and visual swipe pending device acceptance.


### UX fifth batch — transfer and journal export preview
P1-08: target date selection includes the actual journal cover or a blank page; same-day transfer disabled, existing transfer transaction unchanged. Successful copy/move offers existing editor history undo when available. P2-03: PNG/PDF preview uses frozen export renderer output, scrolls long content, shows PDF page boundaries; sharing generates the chosen file from that same raster, cancel makes no file. Existing share cleanup retained; failed writes clean temporary directory. Added render/file and preview cancellation regression coverage. Device acceptance pending.


### UX-P1-02 — continuous saved-photo extraction
Preserve batch import and original single-photo behavior. When a saved source belongs to a journal with multiple photos, preview exposes a compact source thumbnail strip. Switch uses stored original bytes, same capture state machine and current destination day; stale recognition results rejected by existing source-ID check. Source list belongs to the original browse journal even after a cross-date drop. No new placement or media write on switching, blocked during hold/tracking/pending save. Added two-photo fixture and no-duplicate-placement navigation regression. Device acceptance pending. The strip is intentionally not shown for a new unsaved single-photo source.


### UX-P1-07 / P2-01 — arrange and timeline
Arrange actions in the existing object menu use directional icons and a clear section; unavailable layer moves are disabled at actual stack boundaries. Existing transaction/history retained, no extra toolbar slots. Timeline uses month/year headings at date boundaries, stable date anchors, more room for text-only entries, adaptive single-photo heights and left-aligned single cutouts. Calendar and banners unchanged. Added month-boundary and editorial height unit cases. Device acceptance pending.


### UX-P1-06 — consistent style preview and transaction
Sticker and photo sheets use shared unframed PaperObjectArt preview, logical aspect and rotation fitting; text uses the actual selected font, ink, alignment and width in its existing editor. All use the neutral panel, same Apply/Cancel, live proposal to paper, and drag indicator. Text starts at medium detent, photo crop stays large. A failed style write no longer dismisses the sheet; proposed state remains available for retry or cancel. Existing crop handles, edge options, scale, rotation, typography and history retained. Existing cancel/apply regressions plus shared preview assertion; device acceptance pending.


### UX-P2-04 / P2-05 — theme and paper previews
Settings keeps existing theme/default-paper segmented controls; selected theme preview uses most recent actual journal text/media and chosen default paper (typographic swatch for an empty notebook). Paper chooser samples use the current journal's actual content with each existing finish; live proposal, Apply/Cancel and history unchanged. No persisted data or new theme assets. Device visual acceptance pending.


### UX-P2-06 / P2-07 — safe recovery and backup clarity
Restore conflicts offer an explicit alternate empty date; no overwrite, merge, or automatic date change. Atomic store write keeps the existing journal and moves the deleted composition intact only after validation. Delete closes edit history and states recovery location; permanent deletion explains scope. Backup export uses dated filename, scope and legacy compatibility disclosure, restore confirmation names file and replacement scope, cancellation feedback, failed export retry, successful restore resets stale browse filters/anchors. Original archive format/validation unchanged. Regression for conflicting restore and persisted alternate-date recovery. Device acceptance pending.


### UX-P1-13 / P1-15 / P1-17 — browse regression sweep
Cover activation uses explicit tap recognition, with accessibility activation; native horizontal scroll/snap untouched. Keep the tapped cover ID independently of optional flight animation, including Reduce Motion and missing geometry. Reject stale cover callbacks outside Library/Journals. Collection menu uses the same valid-category fallback as the grid, and restore clears stale search/focus. Added two-cover swipe/tap/return regression; existing twenty-cycle test retained. Device acceptance pending; these are source corrections, not measured gesture results.


### Consolidated user-path tracker
[UX-REPAIR-TRACKER.md](UX-REPAIR-TRACKER.md) tracks the original 37 tasks plus calendar swipe regression, distinguishing source changes, partial scope, device verification and product decision. No unsupported PASS claims.


### Approved sticker share card revision
Reference: user-approved warm beige sticker hero over a secondary photo, directly touching without white line/gap/interior corner. Width 84% of available screen (max 400pt, height constrained), hero height 0.78×width, photo height 9/16×width, outer radius 0.115×width. Solid #D6B38A, white contour and restrained shadow, dark material backdrop; no controls/text inside composite artwork. Compact three-dot pager; retain Save/Share, close and existing menu outside artwork. Drag/pinch original with aspect-fill and normalized clamped framing, one atomic save when all recognizers end. Single tap opens full original. Optional backwards-compatible sticker metadata included in existing backups; original photo bytes and journal placement untouched. Shared artwork view for preview and export; transparent PNG unchanged. Added geometry, persistence and gesture regression cases. Native visual acceptance remains open.


Follow-up verification: selected solid hero color #DFB17E is sampled to approximate the approved reference, separate action tint #D8B28F; outer card has one clip and a solid backing (no divider). Small screen height reserves action and feedback space. Reset framing is available in the existing overflow menu, not in the artwork. Added exact export-size/seam pixel regression and accessibility crop-value round-trip UI assertion. Executed the exact Git blob eb8342bef131495d67414195cf99f7bafb8e5b75 (StickerSourceFraming.swift) with Swift on the available host: 735 geometry/normalized-resolution/Codable/continuous transform checks passed. Native XCTest, rendering, and gesture acceptance remain unclaimed.


### Sticker modal and interactive paging (approved follow-up)
Root overlay replaces sticker-specific system sheet entirely; existing library remains mounted, blurred (12pt), darkened, inaccessible and noninteractive; global capture recognizer declines touches during detail. Independent backdrop opacity and 94%→100% card transition in 260ms; Reduce Motion uses opacity only. Tap outside or close invokes same framing/save guard. Other sheets (full original and system share) retain their explicit actions. A clipped, translating three-format track follows the hero drag and snaps to one adjacent page, with distance/velocity threshold and rubber-band ends. Composite photo keeps exclusive original pan/pinch/tap and commit behavior; no swipe gesture on the photo. Pager dots and action buttons remain fixed. Same artwork/geometry/colors/export/persisted framing, no schema change. Added paging decision and swipe/backdrop regression cases; native visual and gesture acceptance pending.

Pager hit region is explicitly bounded to the visible viewport so offscreen cards cannot capture outside-dismiss touches. Root blur only uses opaque compositing while the sticker modal is shown.


## Editor V3.1 用户反馈增量（2026-12-05）
[V31-01–08 设计及验收台账](../editor-v3/EXPERIENCE-V31.md)，关联 F04/F05/F08/F09/F18、C09–C12、V02–V04 与 V3 A01–A15。新增需求全部 N，不关闭任何原有行。文档优先、设计对照后实施。最新基线 CI 47464708761 failure。

### V3.1 基线确认与原生 CI 阻塞
2026-12-05 用户确认 V31-01–08；所有行仍 N。原生 CI 无成功证据：最后成功 run 47231598290，之后至 run 47464708761 的 55 次运行均未再成功。原因尚未确证，最新 job 无 steps，日志 404。原生验证 BLOCKED，不替换或降低门槛。详见 [CI 恢复记录](../editor-v3/CI-RECOVERY.md)。


### Implementation slice 1 — V31-03/04/06/08
F04/F09/C09/C12/V03: persisted primary text uses shared paper-object interaction when not typing; dashed text selection and input border; stable tap selection. Horizontal dock uses fixed-width tools, fixed Done/source, direct low-frequency actions replacing More in V3 dock; existing precision path preserved; UI test routes adapted. Optional device PostScript font field, common resolver and metrics, searchable device list with Chinese glyph check/recent; old fonts and archives preserved. Color picker still existing, decoration not yet added. Native tests and visual checks NOT executed; first-note typing/gesture, accessibility/keyboard, old UI tests, font fallback, scrolling behavior remain open. V31-01/02/05/07 not implemented in this slice. V31-08 partial selection change only.


### Implementation slice 2 — V31-01/02 (F08/A05/A06/A14)
Separate transient screen crop window and normalized source crop; eight handles (side handles suppressed when too small), fixed source surface, pan/pinch changes source not frame, grid during active crop, source-safe clamping; cancel/apply retain existing transaction. Added Vintage/Film/Tape styles with shared renderer and legacy frame values. Film/Polaroid rectangular compatibility, six main choices. Actual native visuals, small/extreme crop handle hit targets, pinch centroid, original source digest, export, old archive regression remain open. No native test execution in this slice.


### Implementation slice 3 — V31-05/07/08 (F04/F05/F18/A04/A09/A14)
Instance outline pattern/gap/color/width fields, Vision contour extraction from padded alpha dilation (no rectangle fallback), shared renderer and cache. Vector decoration type with five presets, independent width/height/stroke/pattern/color, corner/bend/stamp/fill/opacity controls, direct corner resizing, shared render/read/cover/export and no media references; calendar/timeline excludes decoration. Backups v3 accepted by new reader, old v1/v2 still read; old clients cannot read new object/frame enums and must not overwrite their unreadable manifest. Text transform preserves explicit moved coordinates. Added native storage/roundtrip and portable geometry assertions; not executed in this slice. Remaining: native compile, full UI/gesture/visual regression, actual contour quality/performance/hole tests, curve endpoint manipulation and small-handle ergonomics, true device color live preview, full viewport and existing-path parity. All rows P, not PASS.


### Implementation refinement and measured geometry evidence — V31-01–08
Text input draws dashed boundary at final shared logical frame and includes edge-only drag that commits current text before moving. Corner/width/crop gestures own scroll and have interruption cleanup. Custom color stages one proposal, native picker and exact HEX, Apply once/Cancel discards, shared recent palette. Curated device-confirmed Chinese font tiles plus complete searchable list. Old-style backups keep v2/MOMENTS3 if no V31-specific fields; new data uses v3/MOMENTS4 to reject unsupported import in older clients. Contour cache bounded. **Actual executed geometry test:** 9,117 assertions PASS, exact geometry blob 38bc23424ca4c02b4b35b538a24517611eabff50 and check script d18d9bc954fd9adf75dcb410557969c76dcb6c12 copied and Git hash verified, compiled via Swift CLI Linux. Source CI run 47468795171 failed before steps (job 145512055715 steps null); no native compilation or UI visual acceptance. All rows remain P. Remaining: native run and visual/device gates, crop tiny/extreme ergonomics, contour gap/hole/performance, full viewport and curve endpoint handling.


## Post-merge verification
Merged code commit 27093d9d18fe37c8bfeb13cb4ca0649771fed3d9 has both parents. Executed Swift 6.2.1 on Linux after the merge, verifying local source/test files with Git blob SHA against the merged snapshot: V31 geometry 9,247 assertions PASS (1edf3052d71b3d41aab75a328e089924b6700970 / 32b6be626844efd09184e58900b98fae1defb8b8); notebook density 20,683 assertions PASS (a1d54c463ddf59db1db5a85129d56958dd80501d / bc4d14d2346765ae5cf0a071bc046423294461ca). Total 29,930 assertions, no native UI claim. GitHub Actions run [47470411893](https://github.com/EvieHe/moments/actions/runs/47470411893) completed failure, job 145517352025 steps null and no log URL; log download returned 404 BlobNotFound, no evidence of Xcode invocation. The cover numeric and actor isolation source fix is present. Native compilation is blocked in this environment (Linux, no Xcode); on macOS run `bash moments-personal/scripts/verify-notebooks-native.sh --build-only`, then `--all` for full validation. All existing acceptance statuses remain unchanged.


## Source preview / batch lift V2.1 (2026-12-05)
[Source photo and batch lift proposal](../sticker-v2/SOURCE-PHOTO-V21.md) P01–P04; all N. User requests current page AND library for single/multi photo extraction, real blurred paper backdrop, unified visual controls. Both inspected branches still use opaque preview; prior B2 only documented. No business code changed; native CI remains separate.


### Source preview P01–P04 implementation
Baseline CI [47472595870](https://github.com/EvieHe/moments/actions/runs/47472595870): compiled, 98/98 units pass, 31 UI cases / 16 failed assertions, 26m03s; packaging skipped. P01–P03 source implementation plus store regression fixture, P04 pending; see SOURCE-PHOTO-V21.md. Native new build and real-device visual/gesture acceptance pending. No skipped tests.


## CI latency optimization
See [CI iteration latency](../editor-v3/CI-ITERATION.md). Baseline measured; split a single shared native build from complete unit + three disjoint UI test shards. Latest-only per branch cancellation. Preserve full test coverage and final verified simulator artifact. No product acceptance status changes; hosted validation pending.


## Unified notebooks handoff — 2026-12-05
Two-parent integration [c52853d](https://github.com/EvieHe/moments/commit/c52853d5d5375a564b7afcc8cbe464c433e9a167) merges notebooks head 43c15aeb into be9ffdef. Read the complete [notebooks design and acceptance ledger](../notebooks-v1/ACCEPTANCE.md); [integration evidence](../notebooks-v1/EDITOR-V31-INTEGRATION.md). Verified exact unchanged Git blob IDs for PersonalStore, PersonalArchive, PersonalCapture, EditorV3Inspector, JournalSubjectLiftService, JournalPhotoBatchChooser, StickerPreviewDrawer, NotebookIdentity, NotebookDensity and NotebookTargetGeometry. Both histories retained; no schema migration or destructive write added. Prior native evidence: 99/99 units passed on 86e3807, focused 47485034354 4/6 UI passed including sticker source drag/dismiss/reopen; notebooks focus 47485165493 3/4 passed, book jump remains failed. New integrated focus [47488066398](https://github.com/EvieHe/moments/actions/runs/47488066398) running. CI now uses same-runner build + selected UI on focus, with simulator startup overlapped and exact coverage; full gate retained. N01–N10 and P01–P04/V31 remain partially verified/open as applicable; no blanket PASS. Physical device test required for appearance, performance, cross-book continuous drag, real Vision batch extraction and real-data upgrade. No automated scheduled task.


## Fast feedback actual execution — 47489670822
Commit 056aa06410cbd4ce024f40b8dc93c4491b6a606a. Workflow started 06:34:56 UTC, completed SUCCESS 06:35:24 UTC (28 seconds total), Linux job 26s, validation step 18s, script 7.9s. Swift 6.4.3. Checked 54 source/script files; nine selection policy checks, capture geometry/framing 3944, notebook density 20683, editor geometry 9247 assertions passed (33874 portable assertions); discovery found all 99 unit and 32 UI tests, not native execution. Native build, UI tests and verified artifact gate intentionally skipped for fast-only mode. The 120s fast feedback goal is met for this run, not a guaranteed native or future queue-time SLA. Prior native 47488066398 still has one failing custom notebook reopen test at line 1037; no product acceptance status promoted. Use explicit [ci:build] / [ci:focus] / [ci:full] or manual native mode to validate affected native behavior. No change to app data or production Swift files. No scheduled tasks.


## Direct source review and preview build priority — 2026-12-05
N03/N04, P01–P03. Last native focus 47488066398 compiled and passed paper/mixed navigation; custom notebook creation and page jump reached the selected cover, then failed lookup after relaunch (line 1037). Root cause of the remaining restart failure is not yet proven; name delivery and whole-window swipe were ambiguous. Store source review confirms create/append/persist use atomic manifest and typed keys; added separate native regression for named book with blank second page, jump anchor and reload. UI now checks exact name delivery, book identity, full visibility and exact persisted name/page count after relaunch. Defer newly created page route until creation sheet dismissal; preserve footer and header creation, shared store/editor. P01–P03: source recognition failure distinct from zero subjects, allow batch retry on recognition error, expose multi-photo failure/cancel/no subjects inside actual chooser rather than obscured toast. No storage schema change, no destructive migration, no weakening of prior checks. Build preview independently using [ci:build] and fast portable gate; native test and physical acceptance remain open. No scheduled tasks.


## Device SDK compile blocker — 2026-12-05
User reported Xcode physical-device type-check timeout in PersonalRoot.swift at 2568 (editableLayer modifier chain), 2677 (transformHandles builder), 3035 (crop pan/pinch expression). Simulator builds succeeded but device SDK compile was not covered. Split editable rendering/transform/tap/observation/accessibility, corner and text-width handles, crop pan/grid/handles and explicitly typed CGFloat/Double math. Preserve existing geometry, gesture priority, controls and persistence. Added independent parallel unsigned iPhoneOS Debug arm64 build to native workflows; release gate and baseline eligibility require it. No signing credentials or signed installation claim. Native compilation and gesture regression pending; no test removed, no scheduled task. Local Xcode version unknown.


## Real-device feedback: batch rows, library density, detail backdrop — 2026-12-05
User reports batch import collapses into single centered objects after initial rows; fixed root cause (bounded single-object freePosition search) by planning the incoming set as balanced rows with fixed margins and 12pt spacing, top aligned; 3 sticker columns, 2 photo columns for all aspect combinations; one item retains existing single placement semantics. Existing page objects, asset digests, undo and atomic manifest unchanged. No migration/reflow of previously imported pages without explicit user intent. Library only (not tray) supports two-finger density 2–6, persisted preference, focal anchor, medium raster for large tiles, Grid size menu and accessible adjustable action. Detail uses actual mounted blurred library, subtle paper wash, light ink actions, no dark scrim or visible X; tap outside or accessibility escape; framing commit/discard guard retained. Removed stale hit-test-disabled root/empty overlay; regression assertions now dismiss by outside tap and require library re-open. Added portable long-batch/density and native row/resize tests; physical and native UI verification pending. No new scheduled tasks.


## R01–R08 (2026-12-06)
See [R01–R08 requirements and acceptance](R01-R08-EXPERIENCE.md) and [Chinese review ledger](R01-COPY-REVIEW.md). All eight pending implementation/verification; do not mark accepted until matching evidence; R01 requires user copy approval and R05 device performance.


## Implementation checkpoint (2026-12-06)
R01 draft language catalog/resources and selectable Chinese preview, default English; some runtime dynamic copy and visual coverage still require audit/user approval. R02 direct search in both tabs, shared MomentIcon header. R06 duplicate paper header removed; R07 saved content uses width projection and resets reading zoom; R08 horizontal content margins and actual frame-based initial focus. R03 deterministic template preview/apply using existing history and atomic manifest; locked objects kept; three modes, rejects stale proposal, no schema change. R04 direct share, existing PNG/PDF, save to Photos, raster long-image slices (not semantic page breaks). R05 high-frequency visual pinch isolated to local view, stable committed layout until release; NOT yet native UIScrollView replacement, no measured physical-device performance claim. Existing four UI failures remain until actual rerun. Tests added for template undo/restart and long-image slicing; no tests removed. Pending native builds, regression and user copy approval. Preserve existing signing and data.


## E-20261206-CI01 — required native planning recovery (Q11/A07)
Source `5712af4dd68d9c46a474cf23add2e9ae9adf143d`, [run 47633751471](https://github.com/EvieHe/moments/actions/runs/47633751471): Linux fast and unsigned iPhoneOS arm64 build succeeded; macOS job 146031987122 generated the project, then exited 2 with `Missing CI-Tests` because the commit supplied `[ci:focus]` without names. No simulator compile or native test execution. This is not the prior runner-startup blocker. Fix `2f10d2d0976331cbc4a071158308d9e69c5030d2`: absent/whitespace-only focus metadata on push selects full regression; explicit valid focus, conflicting-mode rejection, manual diagnostic behavior and device/coverage gates preserved. Local Bash isolated policy check: seven scenarios passed (missing, valid, whitespace, full, build, default, conflict); not native verification. Full CI pending; Q11 FAIL, A07 open; Q07 observability unchanged (commit message reference to Q07 was a typo). No Swift/product/storage changes, no tests removed, no scheduled task.


## E-20261206-CI02 — native regression repair (Q11/A07, F14/F15/F16, M05, N04, R02/R05/R08, P02–P04)
[Run 47634144893](https://github.com/EvieHe/moments/actions/runs/47634144893), code 2f10d2d0976331cbc4a071158308d9e69c5030d2: Linux, iPhoneOS arm64 and simulator build passed; native 103/103 units, 32/36 UI passed; remaining Diary return offset, month context, second cover return hit target and collection options menu. Custom notebook create/jump/relaunch passed. Repair hypothesis: settle restored scroll against stable viewport/content/insets, retain explicit cover focus across editor remount, make menu tap area and filter IDs explicit. Tests retain original assertions and wait for actual menu/cover geometry. Added native malformed/cancelled batch and distinct source reference/relaunch tests (not yet executed). Paper pinch visual samples now publish to narrow projection modifier; ownership guards/cancellation and local signpost, no UIScrollView replacement or measured device speed claim. All affected rows remain open; next full gate mandatory. Q11 FAIL, A07 open. Real-photo Vision, actual continuous touch/visual and performance measurements remain outstanding. No schema/signing changes, no scheduled task.


## CI iteration efficiency (Q11/A07; CI01–06)
[CI-ITERATION-OPTIMIZATION.md](CI-ITERATION-OPTIMIZATION.md) defines priority and acceptance. CI01–03 source implementation: normal iteration both SDK builds/all units/startup UI smoke, explicit feature checkpoint adds named UI, invalid scope fails wide, full release retains exact entire inventory and verified artifact; strict auto retains previous proven baseline rules. Four weighted UI shards based on 47634144893. New concurrency group namespace preserves in-flight legacy run 47648752075. Actual new CI verification pending; Q11/A07 not closed. CI04–06 deferred, no tests removed or data/signing changes.


## E-20261206-CI03 — iteration evidence and remaining UI repair
47649966388 (e393215): iteration green, 105/105 units + startup 1/1 UI, both SDK builds, Linux 14.2s, complete 36 UI plan verified, old run preserved. Total 13m16s, simulator build ~8m32s; 1–3m goal not achieved. 47648752075 (8999a0b): 34/36 UI, 105/105 units, both SDK; Diary return and second cover return passed, month exact date and collection menu remain failed. This change repairs ordinary calendar identity and reinitializes the library options anchor on detail dismissal, retains assertions, adds one-restart smoke while preserving three-restart and 20-cycle stress, pilots SDK-only module cache and build timing instrumentation. Explicit checkpoint includes two failed UI and neighboring regression paths. No real-device claim; Q11/A07 remain open until complete successful gate. See CI-ITERATION-OPTIMIZATION.md.


## E-20261206-CI04 — checkpoint failure and CI optimization
47651669468 (e04e70e): both SDK builds successful, Linux 10.1s; 105/105 units, 5/7 UI. Calendar selected month and exact day node survive but original day remains non-hittable after vertical swipes; collection menu still not appearing after rename/dismiss. Q11/A07 FAIL, both defects remain open. No product changes this iteration. CI04/05: larger explicit checkpoints now use separate bounded UI shards and unit job after one build; cache save after successful compile even if later tests fail; updated real UI weights. Full gate unchanged and selected checkpoint cannot publish verified release. Need native run evidence. CI06 pending.


## E-20261206-EMPTY — blank paper placeholder (F09/C11/V02, V31-03, N04)
User reported that the visible “Write here” on new notebook paper jumps while zooming. User-approved behavior: blank paper contains no writing prompt; preserve direct first-note editing, draft binding, input focus, accessibility name and paper geometry. Remove the visible primary input placeholder and the obsolete blank header prompt, keep date headers for existing nonblank export. Add placeholder assertions to empty editor and notebook create UI paths, retain existing typing/relaunch/no-empty-diary checks. Native simulator, iPhoneOS build, UI regression and device pinch visual verification pending; no assertion of zoom engine repair or final acceptance. No storage/signing changes.


## E-20261206-ICON — approved App Icon 01 (V01)
User selected the final organic M/ghost silhouette and dark charcoal/cream color option 01. Replace only iOS AppIcon.png: derived from the selected comparison tile, remove baked mockup surround, reconstruct/smooth tones and resize to opaque 1024×1024 sRGB RGB PNG. This is a resampled raster derived from the comparison artwork, not a native-resolution original or a pixel-identical copy. Retain the existing monochrome in-app brand glyph, navigation icons, asset catalog mapping and signing. PNG dimensions, color type, compression round-trip, and visual preview checked; native asset compilation, home-screen appearance and physical-device approval remain pending. No acceptance row promoted.


### Sharing V2 design checkpoint — 2026-12-06
- [Sharing V2 design / acceptance](../sharing-v2/DESIGN.md): SH01–04, SH10 (transparent corners, full-resolution export, independent gesture framing and shared alpha outline); SH05–07 (journal/batch/templates); SH09/11/12 (selective editable package, additive file import and authenticated foreground nearby exchange); SH08/13 (recap and optional UWB approach enhancement). Related F05/F15/F16/F18/Q03/Q04/Q06, V31-05, N06/N09. Design only, no product code or native acceptance; new SH rows remain unimplemented. Preserve source/photo data, existing approved composition, iOS 17 minimum and full native gate. Chinese wording and visual prototypes pending review. File exchange is not a substitute for in-app nearby sharing. No scheduled task.


### Sharing V2 implementation checkpoint A — SH01–04/SH10 (2026-12-06)
- Source slice: share-specific normalized sticker placement, independent existing UIKit touch recognizers for photo and hero, dedicated format swipe strip, compact size/outline/background tools. Retain default composite/white legacy art, raw PNG no style, per-format ephemeral appearance and placement, persisted source framing. Shared PersonalCutout + JournalStrokePattern; native color pickers (shared editor recent swatches and exact HEX still pending). PNG styled render padded and transparent; standalone raw PNG preserves native size (size editing is for card composition). Read immutable bytes rather than preview cache, 4096px bounded decode, default 2160px card, explicit nonopaque rounded mask. Preview/export reuse composition. New native RGBA corner/high-res and placement tests plus UI outline/size switching test. Portable placement geometry 32,400 assertions PASS on Linux Swift CLI, exact geometry blob 11edc52d4ad9a5a0cd8beec75058e858adf30af6; this is not native proof. Source and native render/UI remain pending. No whole row closed; SH01–04/SH10 partial, SH05–09/11–13 open. Long-export memory/performance, styled outline hole/padding pixel tests, gesture and small-screen visual acceptance, real share destinations, shared palette, async/cancel and adaptive export quality remain open. New UI reuses existing English keys; new Chinese strings not added pending review. No changes to persisted schema, original media, capture, signing or backup. No scheduled task.


### Sharing V2 implementation checkpoint B1 — SH09 package foundation
- Introduce separate transfer manifest and bounded streaming codec (MOMENTSWORK1) with only selected pages/stickers, independent outline metadata, content hashes, exact reference set, version/quotas, dimensions, duplicate/truncation/trailing byte checks, isolated staging with failure cleanup, existing notebook geometry validator on synthetic scratch only. Lossless PNG sanitization normalizes orientation and re-encodes pixels without copying metadata; oversized assets fail rather than silently resize. Strict PNG-only v1 candidate, no archive restore or store mutation. Three native tests for roundtrip/isolation, corrupt/unknown/duplicate/truncated rejection and page references/styles. File picker/UTType registration, manifest construction/remapping from real selected records, destination selection, transactional additive import/receipt, style persistence, encryption and in-app peer transport remain open. No production UI wired, no claim of SH09 or nearby exchange completion. Existing checkpoint A runs independently (47658460836); no cancellation. All native evidence for this source pending.

- Actual A validation snapshot: [47658460836](https://github.com/EvieHe/moments/actions/runs/47658460836) at `c62bdadd8e7e3d3df915119c813e87938a168847`: Native build (once)=success; Device SDK build (unsigned arm64)=success; Fast feedback (Linux; not iOS acceptance)=success; Test (unit)=in_progress; Test (ui-0)=in_progress; Test (ui-1)=in_progress. B1 [47658912863](https://github.com/EvieHe/moments/actions/runs/47658912863) at `44d247d1e9866f624c3b64c2faaa9b161c366434`: Device SDK build (unsigned arm64)=success; Fast feedback (Linux; not iOS acceptance)=success; Native build (once)=in_progress. Snapshot only, no acceptance closed; no signed install or physical device proof.

### Sharing V2 B2 source checkpoint — UI repairs and selective additive exchange
- Previous A run 47658460836: 107/107 native units including transparent corners/full-resolution/placement; 4/6 UI passed. Swipe second selection failed; outline tap dismissed drawer (actual log shows underlying library only). Increase dedicated swipe hit surface and stable accessibility element, fill explicit tool/chip/reset hit rectangles. Re-run original assertions; not accepted yet. B1 47658912863: 110/110 native units incl. 3 codec tests, both SDK builds and iteration smoke passed; no release claim.
- SH09/11: selected sticker/page snapshot strips unrelated source references by default, regenerates transmitted layer IDs, bounded sanitized asset remap/export; additive transaction with explicit destination, new page/layer IDs, no Diary overwrite, digest dedup without replacing existing sticker, persisted receipt UUID for retry, immutable media and rollback. New optional notebook receipt list and sticker receivedAppearance fields; existing V31 archive path retained, current reader can load older data, older builds may drop new optional fields if downgraded (do not downgrade). Imported new sticker default style applied on individual/batch reuse. Duplicate existing sticker kept with skipped count; independent style variants on existing digest, all library/preview style display paths and mixed asset reimport semantics remain open. No full-backup restore call. Guard import during active editor history/pending placement. Native storage regression tests added; no UI/transport wired in this slice. Full gate required because persistence changed. No whole SH row closed; no scheduled task.

### Sharing V2 B3 source checkpoint — explicit work-file UI
- SH09/11: single sticker gift tool forwards current outline parameters, multiple selected stickers and entire selected collection through library actions; journal read menu and image/PDF preview offer Send work. Separate explicit send sheet with source-photo opt-in, counts/preview, bounded background packaging, cancellation; share as file via system sheet. Receive entry on both home menus, explicit Files picker, staging/preview and collection/notebook selection, additive commit + truthful receipt. New strings English only pending localization approval. Incoming files selected manually; custom UTType registration/OS Open In, nearby transfer, UWB, richer journal preview, source toggle UI regression and full native validation pending. File exchange not a substitute for SH12. Data integrity full run B2 retained independently; B3 focused native UI will be required after compilation. No scheduled task.

### Sharing V2 SH12 transport spike — not a production feature
- Add isolated ephemeral X25519 commitment/reveal + role/session-bound transcript, separate HKDF key/SAS, six-digit explicit local confirmation and fail-closed state; never derive TLS key from short PIN or advertise it. Candidate TLS 1.2 PSK (Network.framework older NWConnection API; Apple TN3213 documents limits, no TLS 1.3 PSK) with high-entropy key, no trust-all or fixed secret; Bonjour discovery parameters/listener/browser and bounded control framing. Not connected to product UI, no listener started by App. Protocol/security review, one-attempt/timeout rate-limit, bootstrap wire orchestration, authenticated bilateral confirmations + offer/accept, streaming file + receipt + cancellation, local-network permissions, TLS wrong-key/negotiation native loopback and two-phone no-internet test remain mandatory. Candidate commitment/SAS construction is not claimed externally audited. No personal content sent before these gates. Alternative TLS certificate path remains under evaluation. See https://developer.apple.com/documentation/technotes/tn3213-moving-from-multipeer-connectivity-to-network-framework and https://developer.apple.com/documentation/technotes/tn3151-choosing-the-right-networking-api . Tests added for key/code agreement, wrong session/reveal, reflection, early/repeated confirm and frame bounds. No SH12 acceptance. B2 full/B3 focus CI are not cancelled by this ordinary iteration commit; final full release still required.

### Sharing V2 SH12 integration candidate — foreground Debug acceptance only
- Verified historical run 47662444028: both SDK builds + 115/115 native units, including 3 pairing and 2 additive store tests; iteration smoke passed. B2 full 47661876767: 112/112 unit, 34/36 UI (pre-existing calendar reachability + collection options); earlier share swipe and outline fixed and passed. B3 47662125979: both SDK and units passed; 5/6 focused UI passed, source photo return then outside dismissal intermittent. Retain failures, no test removed.
- Connect ephemeral Bonjour discovery to one-attempt bootstrap, two-side explicit code comparison, separate TLS-PSK listener and authenticated confirmation, offer counts/bytes and explicit accept, bounded 64 KiB file streaming with real progress, isolated codec staging, explicit destination/commit, receipt only after persisted store transaction; cancel/background/timeout closes endpoints and cleans temporary data, sender retry retains same package UUID while sheet open. No background advertising or content before confirmation. Debug-only Send/Receive nearby entrance; release remains file-only until actual TLS negotiation, wrong-key test, protocol security review, physical offline Wi-Fi and interruption acceptance. Generated Info.plist Bonjour/local network keys (verify built artifact). Added TLS loopback and offer boundary tests, not yet run. No UWB ranging; UI explicitly preview, no simulated distance. No claim of production nearby, no native evidence on this SHA yet. Full gate remains required, existing failures not waived. No scheduled task.

- Integration review follow-up: send explicit accept control before streaming, deduplicate discovery aliases across interfaces, receipt roundtrip acknowledgement before receiver closes, and expand encrypted loopback to offer/accept/body/receipt/ack. No native validation on updated SHA yet. The prior integration focus may be superseded by this new focus; full gate still required.

### Sharing V2 SH13 candidate — opt-in approach feedback
- Add foreground-only Nearby Interaction peer session, supported-device check, token exchange exclusively after mutually authenticated TLS, default off and bilateral opt-in, actual distance samples with 0.30m/0.45m hysteresis and three consecutive observations, stale/lost/permission-denied fallback; explicit user consent still required for all content. Brand glyph, rings that contract only when real near samples arrive and soft haptic; no fake proximity, no auto-send. NSNearbyInteractionUsageDescription in generated Info.plist. Approach filter, optional capability exchange and explicit single sticker send/privacy toggle UI tests added. Physical UWB permission and distance validation still required; same Debug-only nearby release gate applies. Apple source https://developer.apple.com/documentation/nearbyinteraction/initiating-and-maintaining-a-session . Previous focus run 47669374700 retains prior UI failures and native TLS loopback; new checkpoint selects all relevant known failed/share tests including new gift entry. No scheduled task; do not claim full acceptance before native and device evidence.

### Sharing V2 SH05/SH10 — HD page and shared palette source checkpoint
- Existing 26e11e8 focus 47669675821 simulator+iPhoneOS+Linux passed, native tests still running at source snapshot; do not supersede this in-flight checkpoint with another focus. Ordinary iteration below is separate. SH05: journal PNG/PDF preview now decodes immutable source bytes with bounded per-asset decode (max2160, count-adjusted), raster targets 2160px width where height and 24MP cap permit, reports actual pixel dimensions, same frozen raster for save/share/PDF. Original composition, paper, and existing long split untouched. Long-page true tiled HD and per-object adaptive budget remain open; no guarantee of native detail beyond stored asset. SH10: shared palette, four recent colors and strict HEX parsing extracted from editor; share color modal explicit Apply/Cancel for edge/background, no persistence of style on source. Native palette and budget tests added. New style labels remain English pending copy approval. SH06/07/08, device alpha/export, full release and peer/UWB remain open. No acceptance closed; no scheduled task.

### Historical UI blockers — calendar pan arbitration and library menu lifetime
- 26e11e8 focus 47669675821: actual 118/118 native units (including TLS encrypted loopback offer/accept/body/receipt/ack and proximity filter), both SDKs passed. 8/10 selected UI including original source return, source drag, format swipe, outline, send privacy and journal preview passed; calendar month context and collection rename/menu still fail. Log calendar failure this time is the initial horizontal swipe not changing the month, earlier reachability failure remains open. Menu failure is actual options button after rename/dismiss, not assertion removed. Replace nested calendar grid SwiftUI horizontal drag with directional UIKit recognizer attached to native scroll, restricting origin to grid and preserving vertical scroll/date activation; preserve authoritative offset on premature route departure. Unmount obscured native library menu while sticker detail owns presentation, retain layout slot, remount fresh. No other routing/data changes. Native + full gate required; do not claim fixed until regression passes. 62dca2e iteration completed both SDKs; retrieve native unit evidence separately. No scheduled task.

### Sharing V2 SH06/07 — batch flat export and social template candidate
- 62dca2e iteration 47670656465: both SDKs and 120/120 native units incl shared palette and 2160px budget test, startup smoke passed. b2fa5a7 focus remains independent.
- SH06 library multi-selection/collection flat share separate from editable work, raw or outlined PNG, selected bytes only, save/share ordered files, bounded 100/200MiB, per-item allocation, cancellation cleanup. SH07 original/PDF unchanged, square and 4:5 cards, optional brand default off, contiguous source rows, 24MP/48-card bound, frozen preview/output; native batch/row tests added. Candidate source only; native UI/physical output pending. Long-page tiled HD, SH08 recap and incoming style variants remain open. No scheduled task.

### SH09 — typed file opening and inbound privacy hardening
- Register .momentspage/.momentsstickers UTTypes/document types in generated plist; typed picker and OS Open In preview, defer inbound URL while privacy locked or editor active, explicit confirmation and destination only. Pending presentation while other sheets are open remains a device case. Codec pixel-only PNG chunk allowlist rejects text/EXIF/time/unknown chunks and trailing bytes; known free-space gate before staging. Native privacy regression added. Source candidate only; full gate and physical Files/WeChat opening remain pending. No scheduled task.

### SH06/07/09/12 integration gate
- Added actual unrelated TLS pairing key rejection test, nearby incoming disk space check before accept, social template and batch flat-share UI regressions. Final [ci:full] intentionally tests all native unit/UI paths on one exact SHA; earlier focus/iteration results are historical evidence, not verified release. Nearby remains Debug-only pending physical two-phone and security review. SH08 recap deferred; long-page tiled HD, source/outline device quality and Chinese copy review remain open. No new scheduled task; no assertion removed.

### 909236a full CI failure triage and repair candidate
- Run 47672945270: Linux + simulator/device builds passed, 118/124 native units passed. Six work codec/store tests failed at sanitize/descriptor after the new PNG ancillary allowlist (sender's own ImageIO PNG rejected). Actual wrong-key TLS rejection passed, as did batch image and social-card plan tests. UI 38/41 passed; calendar regression no longer reported failing; collection rename → options menu, social brand toggle, and independent-text app launch timeout remain. The latter is an observed runner/Xcode launch failure (no product assertion reached); rerun unchanged, not waived.
- Fix sender-side canonicalization of fresh ImageIO output: shared bounded chunk parser, strip nonessential ancillary encoder chunks, preserve pixel/color chunks and CRC bytes, reject unknown critical/trailing data; incoming strict allowlist still rejects noncanonical content. Added test demonstrating strict ingress and canonicalized egress. Exact triggering encoder chunk not identified from old logs. Home sticker options now app-owned compact anchored menu with same entry/identifiers/actions and grid submenu, removing stale native menu presentation state after detail rename; separate tray native menu retained. Brand switch exposes real switch hit target and tappable row label. No existing assertion removed; rerun full gate. Visual candidate needs device review; no scheduled task.

### Interaction quality专项 (2026-12-07)
User confirmed all earlier issues and expanded held navigation/no accidental grid open. Design and acceptance: [UNIFIED-INTERACTION](UNIFIED-INTERACTION.md). IX01–IX05 link existing F/C/M/V/N/Q IDs; supersedes ordinary-object two-finger transform rule only (explicit resize/rotation remain). Baseline 261f42f full 47730182199 attempt 2 successful after screenshot timeout rerun; 125/125 units and all UI gate passed, no device claim. New scope P: IX01 physical sequence ownership, IX02 continuous anchored layout, IX03 entrance/month transition, IX04 shared current held routes, IX05 library-only drop. No row closed. No scheduled task.

### IX01 implementation candidate — physical touch session arbitration
- Window-scoped non-preventing physical touch probe, latched blocked state through release until new single touch, sticker detail/long press and book page guards. Paper viewport owns combined centroid pan and distance zoom over objects/blank, rolls back uncommitted transform on second contact and restores prior selection; object gesture now one-finger translation and explicit handles/rotate remain. Projection isolated from persistent geometry; pan/zoom commit only viewport and no undo. Reading photo tap and handle/inline movement guards; crop retains its dedicated interaction. Two new state/projection unit tests; actual gesture recognition/centroid anchoring and corner/keyboard interruption need native/device evidence. IX02 continuous reflow and IX03/04/05 remain open. Source candidate only; no test claim. No scheduled task.

### IX04/IX05 implementation candidate — held routes and collection-only drop
- Replace old target-only dense calendar and text notebook rows with same 63pt current calendar tile geometry, month header, shared notebook banners and same overview cover art; target route with diary/custom book navigation, back, month and library actions, physical dwell + second-finger tap, real collection tabs/tiles, edge scroll and fresh frame epochs. Keep existing custom book hover controller API/tests. Named collection chosen explicitly; release in visible library surface after movement collects only immutable sticker/source in same atomic notebook manifest; duplicate reuses existing media; All never unfiles; original page/layers untouched. Actual library save failure shows retry, no journal placement. Added controller tests for continuous navigation and stationary release, store roundtrip test. This changes routing/persistence, full gate required. IX02/03 still pending; software/device checks pending; no scheduled task.

### IX02/IX03 candidate — anchored density projection and month/launch motion
- DensityMorphSession virtualizes nearby items by stable IDs, interpolates each tile rect between adjacent real layouts for continuous pinch across range, starts from actual focal frame and intra-item anchor. Native touch observer owns session, real grid remains mounted, scroll frozen, high-frequency samples invalidate projection only, snap/rebase via actual new measured row, single cover to overview retains key; bounded candidate window, cached thumbnails, no activation while pinch/settle. Explicit layout menus/accessibility preserved. At boundaries/settling horizontal grid alignment and virtualized label metrics may shift focus; physical drift/frame pacing not verified. Geometry tests added.
- Cold home entrance short 8–12pt opacity/offset, one time per root, reduce motion immediate. Normal calendar reveals adjacent real month/header with live displacement; projected velocity/distance decides commit/cancel, tokenized settle, noninteractive offscreen month. Held month switches remain immediate to avoid stale hit targets. Existing dates and scroll restore unchanged. Source only; compile, full regression, visual/device validation pending. IX01/04/05 previous candidates still under CI. No row closed, no scheduled task.

### IX01–IX05 native regression additions
- 6b2bb51 and e5c3c3a both native simulator + unsigned iPhoneOS builds passed; targeted/full suites in progress as of checkpoint. 4afeb2f Linux passed; native pending. Added real XCUI pinch on sticker/photo/book, requiring width/zoom/density change without detail/selection/editor/object undo, ordinary next tap still works. Added stationary hover no-repeat controller regression, source thumbnail dwell returns same original without releasing primary finger, explicit full-width destination hit regions, guarded notebook context menu during pinch. New tests are NOT accepted before execution; physical two-finger pan and held navigation performance/visuals remain device checks. Final full gate pending on combined source. No scheduled task.

### fd9ad1f full gate 47751418620 failure repair
- Both SDKs and Linux passed. 132/133 native units and 41/44 UI passed. Actual testPhysicalPaperPinchOnPhotoChangesViewportNotObject, testPhysicalBookPinchReflowsWithoutOpeningEditor and testPhysicalStickerPinchDoesNotOpenOrSelectTile passed. Failures: testCalendarDateSwipeDoesNotOpenJournalAndTapStillWorks, testCalendarMonthAndTabContextSurvivesRepeatedPaperNavigation (month never changes); testReuseStickerRotateAndRemoveCollectionWithoutDeletingPlacement (Back no longer returns to original library); testEncryptedLoopbackConfirmationAndBoundedFraming (PSK_IDENTITY_NOT_FOUND with correct pairing). No assertion removed.
- Restore proven native pan attachment to stationary grid (not combined moving header/pager), keep adjacent month projection display-only, commit logical month immediately on release, retain 65pt established threshold and short-drag rejection, allow next drag to interrupt settle. Preserve origin library tab when target chooser opens paper. TLS: raw SHA256 digest as identity may contain embedded NUL; use full printable hex encoding (same entropy/transcript, both endpoints; no change to PSK/SAS, no bypass). This is a plausible explanation of intermittent native mismatch, not proven until repeat real loopback. Add deterministic encoding and gesture threshold tests. Nearby remains Debug-only; physical verification pending. Combined full gate required. Collection enhancement work not started per user gate.

### fc5f069 repair feedback
Full 47755684640: both SDK + Linux green; unit 135/135 including correct-key TLS loopback and unrelated-key rejection; date swipe and UI-1 shard green. UI-3 10/11: reuse sticker fails before placed layer appears after explicit Place in center. Candidate treats explicit center as logical command: fresh visible paper preferred, geometry unavailable falls back to logical .center via same durable save; physical taps/drag remain strict. Added missing-frame exactly-once regression. UI-2 pending when inspected; no full pass claim. Focus checkpoint before next full; no test waived.


### VK01–VK08 矢量素材与模板专项
[设计及验收](VECTOR-TEMPLATE-KIT.md)；独立 feat/vector-template-kit-v1 基线 949a0ae3。资源包静态检查通过，SL 分支未合入；V1 schema 与纯规划器、合成 fixture 单测已提交待执行，不是 UI 或正式素材入库。现有编辑器/数据/日历未更改。全量交付门禁保持，所有 VK 行开放。

- VK01/VK04 资源 checkpoint：187 原 SVG、40 variants、候选 Xcode SVG imageset、bundle loader、局部避碰及真实配置 XCTest 已入独立分支；原 PDF、授权、原生与 UI/视觉证据尚缺。详见 VECTOR-TEMPLATE-KIT.md。不得视为交付。

- VK02 first source slice: run 47848567872 device SDK/Linux passed, simulator XCTest build type-check timeout; corrected fixture without dropping assertions. Independent asset decoration ID, shared renderer, classified browser and monochrome tint, store/backup checks and regression added; native compile and acceptance pending. VK02 P; no full gate claim.

- VK02/04/05 source checkpoint: supported 110 art/component IDs, existing tray Templates→Generate→shared actual renderer→atomic editable layers/undo. Native e-06/e-09; 67 components, 10 photo layouts, text alternatives/alpha and visual fidelity remain open. Added 21 store cases plus stale/backup/undo and 2 native UI screenshot tests. Full requested, no PASS/D; see VECTOR-TEMPLATE-KIT.md.

- VK04 real-config edge correction: exact COMPRESSION/12 rule frames and compact native folios (existing note metrics unchanged), explicit regression added; latest full must validate. No tests removed.

- VK04 actual Swift CLI planner: 2,205 cases / 20,188 placements, no planner geometry/order loss; detected 336 old editor scale-floor conflicts. Added per-instance template-only base edge to preserve exact geometry and unchanged global scale range, expanded tests. Native/full/visual pending.

- VK04 portable verification rerun, exact planner blob 61b42b8: 2,205 cases / 20,188 positions / zero failures / 336 exact small-base fixes, reproducible harness in vector-kit-validation. Source 4a1b6d8 full CI 47855590983 pending; prior f348a43 iPhoneOS compile and fast green only. No native/visual/full PASS.

- VK02 continuation child branch: 57/69 native component IDs (165/187 editor-supported); exact source geometry reconstructed, native editable label/date/number/palette and applicable independent color fields. Added per-ID native field/backup validation and UI label edit test; visual typography and native CI pending. 12 multi-field components and photo layouts remain open. Existing full gate branch unchanged.

- VK02 expanded to all 69 native component IDs and 108 static vector/lettering IDs; typed multi-field state and validation, native editable controls and shared renderer. Full manifest/field/roundtrip and tracker UI tests added. Source-level only, native/visual gates open; photo layouts remain 0/10.

- Parent full 47855590983 native build passed; unit 141 tests/1 failure traced to incorrect hardcoded COMPRESSION/12 title expectation. Child strengthens exact original configured text/order assertion; no template modifications. All 69 component ID/field mappings audited against actual manifest with zero mismatch, portable gate added; native rerun and full gate remain open.

- VK04/VK05 alpha source: exact original nonzero alpha bounds, placement-only normalized crop, background scan/cache, shared art + original crop before export resample, source-level persistence/export regression. Portable earlier 176228 assertions/11.5s and native build passed; existing full UI placement failure remains open. New full run required; not native/visual PASS.

- VK02 optional photo layouts 10/10 source implementations, 187/187 source IDs exposed via appropriate tool. Actual native photo layers/ordered picker and non-writing preview, independent crop and atomic apply. D06/D07 original duplicates preserved. All 10 slot and persistence tests added; native gate pending. Alpha portable gate 176233 assertions/17.5s passed, original UI cold-start second note + placement failures open.

- 142/142 native units passed f36f472 (including component field and corrected template assertions); 6a76dc9 fast passed 176273 assertions/16.8s. Visual child uses per-label source glyph bounds + native font; placement reveal and stale input safeguards; stronger exact two-note cold-reload and UI regression. Root causes of 2 historical UI failures remain pending focused reproduction. No release acceptance.

- Actual simulator evidence run 47859066842 UI-0 2/2 passed including template tray/preview/apply; inspected PNGs from artifact 16079678330 found real footer wrapping/rule overlap. New shared compact native CoreText renderer + explicit row geometry and multiscale test; corrected screenshot still required. Old UI failure checks pending. No visual PASS claimed.

- Native compile failure 6a76dc9/879166f traced to nil CGContext color space; f7f8559 uses explicit RGBA and extracts alpha in place, native rerun active. Added actual shared renderer matrix 21 cases with 30 original synthetic irregular rasters, XCTest PNG attachments for 12/30 and reopened export; real-photo final visual review still open. No test waived.

### SL01–SL05 — sticker library independent batch专项
- Design/acceptance: [STICKER-LIBRARY-BATCH](STICKER-LIBRARY-BATCH.md), independent `feat/sticker-library-batch`, base 949a0ae3 checkpoint 47758600211 passed both SDKs/unit/4 selected UI; not full release. Source candidate: virtual Default, category/time filters, library-only shared batch store, global Create → Stickers and first +, physical sweep add/remove plus edge scroll, shared home/tray/collection sheet selection and select all, IX01 second-touch rollback. Existing continuous held route and notebook density preserved; all regressions still open until exact native evidence. Workflow branch trigger only, existing tests retained (Write today setup now explicitly chooses it). New unit/UI tests added; [ci:full] required, no PASS/D yet. Device photos/pinch/edge scroll and visual copy approval pending. No scheduled task.

- SL source b5f4dfe full 47803243913 actual Linux/simulator+test bundles/unsigned iPhoneOS success, unit/UI pending. Exact sweep logic excerpt local Swift 6 14,659 portable assertions passed; not native touch evidence. Follow-up fixes creation stale filters and late import-tile tap; adds system picker cancel and edge-scroll UI plus actual tray/sheet sweep assertions and empty store/held default storage checks. Separate [ci:focus] keeps in-flight full intact; latest full required before release. See SL ledger. No PASS/D claimed.

- SL checkpoint 666fa92 run 47804781669: both SDKs/Linux and 141/141 native units passed; 9/10 actual UI including startup, core sticker reuse, global create, picker cancel, home sweep, edge scroll, both sticker pinch paths and notebook pinch. Collection sheet sweep passed within failing combined tray test; tray options was folded into native overflow. Inline filter menu and direct 44pt tray selection entry candidate; retain all selection counts and no-write checks. Prior full 47803243913 had cancelled UI shard and AutoLayout redo enablement failure still open; explicit center placement and create route now passed checkpoint. Rerun full on latest SHA before any acceptance.

- SL #183 full fb31ba9 / 47860189492 failed (Linux/simulator build/unit green; two UI shards failed, two UI and device build cancelled). Candidate fixes tile-originated reverse-sweep ownership and coalesced touch-up, explicit logical center commit, and ambiguous notebook confirmation accessibility ID. New native unit coverage and exact UI assertions retained; AX timeout needs clean rerun, not waiver. Full gate required; SL acceptance remains P. See specialist ledger.

- Exact source `9599421` / full run [47958624878](https://github.com/EvieHe/moments/actions/runs/47958624878): Linux fast, simulator build (app + test bundles), unsigned iPhoneOS arm64 all succeeded; unit and four UI suites queued at latest inspection. No test result inferred. Local Swift 6 portable excerpt from `StickerSweepSelection.swift`, blob `b85c56f539dc3232067b0c512662373a0fb28fec`, 3951 chars after `/// A UI-only scope` and before `struct StickerSweepFrames:`, FNV32 1292858004 verified: 9,000 assertions passed across 1,000 repeated sequences covering locked start identity through swapped frames, reverse deselection, revisit, cancellation/finish, tap suppression reset, disappeared starting tile. Foundation plus minimal PersonalSticker stub only; not UIKit, real finger, native unit or full gate evidence. SL05 copy draft remains unapproved; docs-only commits leave exact tested code unchanged. SL remains P.

### Object Atlas 增量（OA01–04）
关联 F02/F04/F05/A07 和 VK04/05/07/08。见 [VECTOR-TEMPLATE-KIT.md](VECTOR-TEMPLATE-KIT.md) 的 OA 子项。源码候选，不关闭任何原有行；原生、真实素材视觉和真机证据待补。

- OA alpha checkpoint: sampled silhouette/luminance, store/geometry/UI regression added; original full 47858440332 fast passed, native pending. New source evidence pending. Preserve all prior VK/F acceptance rows.

- OA local compile correction + exact Swift algorithm geometry: 19 cases / 196 placements, 78 AABB intersections pass sampled alpha check; see OA evidence in linked ledger. Native and visual acceptance open.

- OA05 composition refinement: 12 candidate constellations plus bounded local move/growth scoring, portable 19/19 cases, 196 placements and 79 sampled silhouette checks; no native/visual acceptance claimed. See OA ledger.

- OA06 candidate cycling and pair swaps: exact portable 23 cases / 244 placements / 125 sampled collision checks. Native preview/apply/undo and full integration/visual gates remain open. No existing acceptance row closed.


### Integration evidence (2026-12-08)
Pinned visual 3fea957, SL a965021 and Atlas a95f65b. Merge preserves SL semantic center command and visual select/reveal after durable commit, independent text input guard, original editorial trim, photo layouts and native component rendering. Atlas uses its existing full-bitmap mask/aspect convention (no per-instance trim) so footprint coordinates match its rendered sticker; shared async preview, cancellation, stale guard and apply transaction reused. Atlas test uses async API and shared creation helper. Existing exact template title assertion retained. Atlas localization candidate synchronized with resource; not user-approved. Both source specialist branches unchanged. No native acceptance yet. See CI-INTEGRATION.md.

## Integrated repair and merge (2026-12-08)
User explicitly approved consolidation. Prior full 47961528685 @ 6f45f0a: Linux and both SDKs passed; all 160 native units reported 0 failures (98.858s), but exact proof reported 159 because a single [Client] XPC stderr line interrupted "passed" for testPhotoBoundaryReleaseWithoutFurtherMoveDoesNotSave. Preserve exact verifier and normalize only the observed full token plus timestamped diagnostic and duration; negative tests reject failed/skipped/missing/truncated/duplicate results. No test waived. UI-1 testKitPhotoLayoutSeparateFromStickerTemplates failed on isHittable before horizontal reveal, UI-2 testVectorKitNativeLabelEditingAndUndo queried Close Style while actual AX label Close Decoration style. Fix geometry-first visibility and actual semantic close (also assert inspector closes). Keep all UI methods and assertions; no app behavior modified for these test errors.
- Merge parent sticker-library-batch 104d918 (business already included; pilot 47961028486 exact fe73851 dual SDKs, 143/143 unit, 6/6 UI, checkpoint gate successful). Use its validated co-located unit runner and weight planner, preserve integration branch trigger list and vector-kit portable contract. Integrated unit reserve 120s from actual 160-unit wall time. Four full runners instead of five; exact independent verification remains. CI10 repair-first from ci/moments-runner-efficiency 12ea18f not adopted yet: overlapping unverified strategy, evaluate separately after full green rather than duplicate policies.
- Merge parent release/v1.0-preparation 7c97016: include all release documentation, PrivacyInfo.xcprivacy candidate, isolated unsigned Release diagnostic; reconcile project.yml without losing nearby permission/UTI declarations, signing, Bundle ID, iOS17, Debug version, build number. Release only 1.0.0; device Debug build verifies bundled manifest semantic identity. REL01/02/12 and all real-device/App Store gates still open; no claims of compliance or release.
- Full gate rerun on exact integrated merge SHA, no new feature branches, no forced update, no source branch deletion. Do not merge PR #6 into iOS main until actual full native green and any required visual review. Android/miniprogram are separate. Prior sticker full 47958624878 143+50 passed; visual 47959373215 148 units passed but UI failures; neither substitutes for integrated gate.

## CI10/CI04/CI05/CI11 — hosted-only unified repair gate (2026-12-08)
User declined self-hosted Mac. Adopt CI10 design from 12ea18f via surgical port onto integrated 9bd2910; retain validated unit co-location, split-log fix, manifest check, vector portable contract and branch triggers. [ci:repair] 1–8 exact requested UI + smoke/all units on build runner; remainder disjoint exact complement on up to four lanes, never re-run units on remaining lane 0; full/repair verified gate requires all checks. Distinct repair concurrency group preserves full 47980233349; no new standalone feature branch. Invalid repair list falls back to full. Added inventory/complement and bad-scope assertions. Structured xcresult pilot via xcrun xcresulttool get test-results tests, exact IDs, failure/skip/duplicate/missing/extra negative fixtures and report artifacts; diagnostic only until actual macOS evidence confirms schema, existing strict verifier remains. Scope mapping for collection/sweep and vector-kit/photo-layout includes actual test inventory; shared/unknown/resource/project/CI still fail wide. Updated 10 longest integrated passing case weights from 47961528685 (138/114/112/94/92/91/84/74/72/68s); extra template/Atlas cases measured, failed cases conservative. Geometry-first visibility check for notebook create/reopen and editor dock avoids unnecessary offscreen isHittable, no removed assertions or reduced loops. No generalized full incremental binary cache (cold/warm source correctness risk; SDK module cache already present); app and tests built from exact SHA. Prior full still running; repair pilot requires actual full green before acceptance. CI04 deeper slow-case decomposition and wall-clock comparison pending; CI11 structured report must be compared with native exact results before switching authority. No product changes.

## E-20261208-INTEGRATED-GREEN — full native gate verified
- Exact integrated source 9bd291090b972432d9099a48954022e7204cae1b, [47980233349](https://github.com/EvieHe/moments/actions/runs/47980233349): actual workflow success; Linux, simulator + unsigned arm64 device SDK including bundled manifest semantic check, 160/160 native units and 57/57 UI (14/15/14/14; exact-once proof in each shard log), final verified simulator gate success. [Verified simulator artifact 16133456074](https://github.com/EvieHe/moments/actions/runs/47980233349/artifacts/16133456074), 18,530,040 bytes. Previous split-log verification and two template UI failures closed at this SHA. No signed archive, physical-device or overall visual acceptance claim. Q11 native regression sub-gate passed at this source; full Q11 compatibility/privacy and A07 visual/physical delivery checklist remain open.
- CI10/11 current exact source 9390c7fdb16e6f5f4f0de2800969d8dd69c55893, [47981492199](https://github.com/EvieHe/moments/actions/runs/47981492199): Linux, device SDK, native build and repair-first priority stage succeeded. Planner logs 5 priority UI + all 160 units, 52 disjoint remaining UI. Structured result exact_pass true, 165 expected/executed, no missing/unexpected/duplicate/non-pass; original verifier independently confirmed 5 UI and 160 units each passed once. Remaining four jobs Test (ui-3)=in_progress, Test (ui-0)=queued, Test (ui-1)=queued, Test (ui-2)=queued at inspection. No new run started. Do not promote to full success until remaining exact tests and final gate pass. Do not merge main until latest verified scope and required visual review. User declined personal Mac runner.

### CI10/Q11 — remaining UI regression 47981492199
Priority 160+5 and two remaining 13-case shards exact pass (structured and log). ui-1 failed testEditorCollectionTapPlacesAndSelectsWithoutDateSelection at Choose from stickers; actual AX tree still home, not editor. Logs show 26s AX gap while waiting for broad firstMatch create action and 2s hit-test after; create-journal tap followed by home. No proof yet whether XCTest stale action or product routing. Candidate narrows tapWriteToday to exact create-journal identifier, waits until hittable and explicitly requires journal-done before continuing. No retry that bypasses user action, no direct route injection, no removed assertions. Next repair must include this case, independent text, and global creation paths; if real editor postcondition fails, inspect app navigation/confirmationDialog rather than weakening test. Last ui-0 still active at inspection; preserve its result. Candidate on existing CI efficiency ref pending exact repair; integration source unchanged.

### E-20261208-CI10-REPAIR-RESULT / follow-up
Repair-first [47981492199](https://github.com/EvieHe/moments/actions/runs/47981492199) at 9390c7f completed failure (03:46:58–04:25:48 UTC, 38m50s). Priority 160/160 units + 5/5 UI exact pass; three remaining shards each 13/13 UI exact log AND structured evidence; last shard 12 passed + 1 failed. Total actual 160 unit / 56 of 57 UI passed; full verified gate skipped, no acceptance for latest CI revision. Single failure testEditorCollectionTapPlacesAndSelectsWithoutDateSelection (job 147199351970), after create-journal tap AX remained home. Prior 9bd2910 full green remains historical evidence only. Candidate 2f91d65 is a descendant of integration 26063f6 and includes original CI efficiency branch history, bounded optional cache fingerprint, structured failure diagnostics, exact create action ID and editor-ready postcondition. Diff reviewed: 8 changed files, no App/ or Tests/ changes, existing 57 UI inventory and 160 units retained. Promote via one repair run with explicit failed and adjacent create paths; no redundant full submission, do not merge main before latest gate. Do not diagnose failure as infrastructure or product root cause without reproduction; if editor-ready postcondition fails, investigate actual app navigation. Preserve exact failure status and diagnostics. No personal Mac.

### E-20261208-CI10-PRIORITY-REPAIR-2
47988083603 @ c363701 completed failure: Linux, simulator and unsigned device build passed; 165 exact structured outcomes = 160 unit pass + 2 UI pass + 3 UI fail, no missing/extra/duplicate. Three cases testAddIndependentTextUndoRedoAndRestart, testBlankSecondaryTextDoesNotCreateAStoredObject, testEditorCollectionTapPlacesAndSelectsWithoutDateSelection all failed at new shared tapWriteToday isHittable predicate before tapping the native confirmation action. This is a regression in the prior test-helper change, not evidence of failed editing business behavior in those three runs. Restore known-green ID/label firstMatch existence/tap contract from 9bd2910; remove redundant virtual-action isHittable predicate (not a user-visible acceptance requirement), retain explicit editor destination postcondition and capture AX hierarchy only on failure. No direct route injection, no retry/waiver, no production behavior changed, all original assertions and inventory retained. Original intermittent failure after actual tap in 47981492199 remains open until reproduced successfully; if destination assertion fails again, inspect app routing/presentation before any further helper changes. Global Create Stickers and startup smoke passed. Optional SDK probe xcrun path timed out after observed 16.49s and safely disabled cache; native builds succeeded. Structured failure report correctly enumerated exactly three failed methods, original XCTest exit remained nonzero. Remaining 52 UI intentionally not run. Next one repair run verifies three failed methods + global create + smoke before exact remaining complement.


### E-20261208-P0-PAPER-STICKER-MOVE — user-reported process termination
- F04/F13/C09/C10/C11/F18/M10: user reports selected paper sticker drag terminates the app. Physical device crash log and installed build SHA not available; exact crashing frame not established. Source review found the drag callback recomputes against a rebuilt layer/board, shared gesture reset can affect a subsequent session, and commit lacked route/instance freshness checks. Candidate freezes instance, board, peer geometry and session identity; consumes once, rejects stale/invalid/cancelled callbacks, leaves original media and undo path intact. No product redesign.
- Baseline personal HEAD 3ed1e4b: [48024368206](https://github.com/EvieHe/moments/actions/runs/48024368206) failed both native builds; device compiler reported StickerPreviewModal missing four share arguments. Restore the exact integration branch call-site wiring at 935aec6; do not change sharing behavior. Native UI did not run at baseline.
- Existing selected-library pinch, placement/rotate/remove and store transform tests do not exercise selected paper sticker single-finger movement. Added testSelectedPaperStickerDragUndoRedoAndColdRestart and testSelectedStickerMoveOnlyChangesOnePlacementAndPersistsEachUndo. Repair-first prioritizes actual drag, adjacent photo pinch and reuse; full complement and units remain required. Tests and physical device reproduction are pending; no PASS or claim of confirmed crash resolution. Proposed follow-up: measure mandatory short real drag smoke in routine iteration, without duplicating full-case execution; do not reduce existing coverage.


### E-20261208-GLOBAL-CAPTURE — approved camera-first entry and P0 follow-up
- User approved camera-first global +, lower-left photo library, today's Diary destination. Supersedes M06/C01 global + text-entry assumption and SL02a old route; pure text uses date, independent stickers use right tab/category +. Existing editor camera, PhotosPicker, importPhotos, openPhoto, PersonalCapture, store and all art/template rendering untouched except routing. No schema change. Camera controls reuse UIImagePickerController; physical camera permission/flip, real selection/capture and continuous lift require device evidence. Updated the real UI test entry helper, retained collection filter and import assertions, added actual simulator fallback picker cancellation/restart no-blank-page test. No PASS until native evidence.
- Prior 561a946 [48033824769](https://github.com/EvieHe/moments/actions/runs/48033824769): Linux, both SDKs passed; exact structured 165 outcomes, 161 units + 3 UI passed, selected paper drag UI failed relative-position assertion on first drag; app remained running. Full complement skipped. Previous P0 remains open. Candidate moves body drag priority onto artwork below independently interactive handle overlay, avoids changing native scroll recognizer during active body drag, commits the actual final gesture translation, keeps frozen object/geometry and stale checks. Adds explicit history and relative-coordinate diagnostics; no weakened assertions. True device crash stack unavailable. Repair-first required on the accumulated SHA before delivery.

- Global capture follow-up: system photo picker success UI test uses a deterministic PNG seeded by simctl addmedia only in the isolated CI lane that executes it; actual selection, source preview, Keep photo, existing two stickers and photo plus new photo, cold restart assertions. It is a synthetic routing fixture, not physical camera/subject-recognition quality evidence. Transparent camera overlay passes through non-control touches. Copy review synchronized (518 keys verified by direct English/Chinese/catalog comparison); first candidate d531c84 [48037660376](https://github.com/EvieHe/moments/actions/runs/48037660376) Linux failed on missing R01 catalog row, fixed at 942843d. Current accumulated native verification remains pending; no PASS.


### E-20261208-MOTION — M17/M18, M03/M04/M05/M14, IX02/IX03, V06/F15/F16/Q04
User requested paper-first staged artwork in month swipe, notebook open/page turn, actual editor entry, sticker-grid entry/scroll; stable pinch focus. Candidate: shared JournalContentReveal and native scrollTransition on artwork only; template/decorations/dates and controls stay stable, bypass held/drop and reduce motion. JournalStaticCanvas default immediate for exports; same reveal for normal cover/editor. Density centroid translation ignored, nonpublished frame cache, fixed raster/tier overlay, selection-only sweep geometry. No changes to store, artwork recipes, editor template data or art branch. Added unit bounds and density drift tests; existing physical pinch, month, cover/return and sweep tests retained. Parallel checkpoint distinct from pending camera/P0 repair run 48038240465 (Linux and both SDKs passed, priority native in progress at inspection). Native checkpoint and later accumulated full release/physical video/profile evidence pending; no PASS, no measured performance claim. Paper canvas two-finger pan intentionally preserved under IX01.


## Sticker Art 增量专项 SA01–06
见 [STICKER-ART.md](STICKER-ART.md)，关联 F02/F04/F05/F06/F07/F11/A07/A14/Q；初始 N，原验收行不关闭。

- SA01/02/06 原生详情入口和 CPU 渲染源码候选，九配方单测待 CI；派生关联/批量/实例/模板及真实素材视觉尚未闭环。SA03–05 N；详见 STICKER-ART.md，不关闭既有行。

- SA07（P0，用户补充确认）：模板预览及编辑器画板全选/多选艺术转换、原地预览、恢复原图、原子应用及一次撤销，布局/非目标对象不变；具体范围与完整验收见 STICKER-ART.md。状态 N，未实施；SA04/05 不关闭。

- SA07/04 快速编辑器验收候选：Art 全选/实例多选、实际画板预览、Original、原子提交和媒体引用保留；修复文案 catalog gate。模板及完整通用多选未完成，源码 P，原生/视觉未验。详见专项。

- 5b1b959: 47981926066 Linux/native/device compile success; UI-3 10/11, existing center placement regression failed; semantic center candidate + native Art UI coverage added. No release or final acceptance. See STICKER-ART.md.

- SA02/03/05：收藏批量 Art、可选持久派生关联、有限内存缓存及已有收藏变体复用、当前 Auto layout 预览的画板 Art 原子应用候选；新模板并行分支仍待接入；单测与全量 CI 待验证。

- SA07 原地贴纸多选：右上角/上下文 Select、画板点选和缩略条、全选、Art、取消恢复；源码候选，待 UI/真机。批量 Art 编译错误已修，仍需回归。详见专项。

- e333474 / 47988291276：141/141 unit passed; UI-1 duplicate Cancel AX query, UI-3 center placement still failed. Dedicated center controls and synchronous existing-media transaction + specific Art Cancel AX ID, retain assertions, collect diagnostic tree/screenshot on failure. Focus rerun then full; no acceptance claim.

- SA02/03/07 持久高清渲染缓存增量候选：独立可丢弃缓存目录，按源摘要/配方/版本/尺寸隔离，原子写入及校验回退、64 MiB/48 项上限，新增缓存单测；待全量 CI、真实批量性能与视觉验收，状态 P。

- SA02 c5872c4 / 47996467093 全量 CI success，142/142 unit（含持久缓存），四 UI 分片均通过。SA05/07 当前 Auto layout 临时 Art 配方/选区保持及最终原子提交候选；新增 native 单测/UI，尚待验证；vector/Atlas 未合入、真实素材及真机性能仍开放。

- SA05/07 ce22ba5 / 48000198437 full CI success (双 SDK、unit、四 UI 分片及 verified gate)。PR #6 已合入 bea2c61；在艺术分支合并双方变更，不覆盖主线，合并后的 CI/视觉仍待验证。

- SA05/07 主线 bea2c61 与艺术 ce22ba5 双亲集成候选：矢量模板、Object Atlas 复用 Art 临时配方、稳定实例 ID 与追加范围，最终模板/绘画一次原子保存、撤销及备份；新增 native 与 UI 回归，待合并后全量 CI，真实素材及设备性能仍开放。

- SA05/07 ac224b6 / 48014421375 dual SDK/Linux and UI-2 passed; UI-1 14/16, two failures (creation menu contract and AX timeout). Repair-first candidate uses real create menu and sheet-dismiss postcondition, retains assertions, adds render progress. SA06 native CC0 full-photo nine-recipe/actual source-resolution attachments and warm repeat timing test added; actual results and further visual/device evaluation pending.

- SA02/03/06/07 ebd6562 / 48018112587: 169/169 units + 5/5 priority UI, 3 complement UI shards green, 1 remaining failure CalendarMonthAndTabContext; real-photo preview 3.056–6.232s, warm repeat 30/2 originals 0.016s. Consolidated candidate: precomputed colors/maps, conservative stroke bounds (1600 local Swift cases exact accepted order, 51.08% scanned), verified background source reads, single detail/cache reuse, shared strict staging, progressive preview, native distinct crop/HD synthetic/cancel/corruption tests, contact sheet evidence; main 3ed1e4b compile fixes with verified sharing preserved. Final native and device acceptance open; one repair-first push only.

- SA06 actual Linux pre-push full paint kernel evidence: same Git Swift source, 67/67 exact pre/post raster comparisons (49 base + 18 flower/garment fabric), exact alpha; base 2.7102s -> 1.4729s (-45.65%), not iPhone end-to-end. Local 9-recipe full kernel, invalid/empty/cancel/HD sizing and 1600 randomized brush tests passed. Complicated seed expression fixed before push. Additional licensed native fixtures and test-only resources documented. Native CI and physical/aesthetic acceptance remain open.

- SA02/06 3836f6f / 48030551654 Linux pass, dual SDK blocked by identical operator whitespace error in PNG status guard. Corrected, locally compiled equivalent status guard; native repair-first pending. No acceptance weakening.


- SA01–07 0974856 / 48032944932: both SDKs, Linux, native units, all priority and complement UI and final verified simulator gate passed. Integrated candidate merges active main 6d54ff3 (four later commits), retains camera-first navigation, real picker seeding, selected-object drag session and history, shared Art/store/template implementation, all both-branch regression tests (obsolete global create menu replaced by approved sticker tab and camera-first tests). Explicitly guard stale drag callbacks during Art multi-selection. Main and Art evidence retained separately; combined SHA requires full gate. Real-device/aesthetic acceptance remains open.

- Active main also advanced to 95fd683 during integration. Preserved M17/M18 paper-first reveal, fixed density focal point and both added native tests; integrated candidate now includes all five later main commits. Native combined gate still pending.

- ec1f9c3 / 48043654560 dual SDK/Linux pass; priority 182/183, actual picker photo exists but not hittable before tap. Repair candidate waits for actual hittable tile and captures diagnostics; all downstream assertions retained. Combined full gate remains open.

- 5a18882 / 48053546934: dual SDK/Linux pass, 182/183 priority; remote Photos AX dump confirms seeded tile has valid frame but no hittable node. Candidate uses scoped individual image and visible center tap, enabled confirmation and unchanged downstream assertions. Full gate pending; no release.

### E-20261208-MOTION / GLOBAL-CAPTURE checkpoint and repair
- Exact motion checkpoint 90f3e2f [48043365500](https://github.com/EvieHe/moments/actions/runs/48043365500) success, 2026-12-08 10:47:53–11:07:48 UTC; Linux/both SDKs, 163/163 units and 9/9 selected UI (165,3,4 exact structured outcomes; zero missing/extra/duplicates). Includes month swipe, repeated date/cover return, 20 cover cycles, physical sticker/book pinch and selection/sweep. Full release gate intentionally skipped; physical recording/frame pacing pending.
- Prior 6d54ff3 [48038240465](https://github.com/EvieHe/moments/actions/runs/48038240465): Linux and both SDKs passed; 161/161 units and 8/9 UI, including real selected sticker drag + undo/redo/cold restart and global picker cancel. Exact structured 170 outcomes. Only testGlobalCapturePickerSelectionUsesExistingTodayJournal failed at line 87, first broad photo descendant exists but isHittable false; actual selection, import and persistence not executed. No evidence of a product import failure yet. Candidate resolves a physically visible photo tile via typed picker queries and bounded wait, logs full AX hierarchy/screenshot on failure; still taps actual system photo, requires shared preview, Keep photo, preserves both existing stickers and original photo, checks new photo and cold restart. No bypass, no weakened assertion, no app-side injection. Re-run repair-first at cumulative HEAD with actual picker case and selected paper drag, then full complement; no claim of green until evidence. Device crash stack and physical camera remain open.

### E-20261208-ART-MAIN integration follow-up (F04/SA07)
- Candidate merges main f79e3b9 into art 9ce8b0d. Main changes limited to Photos picker UI test and acceptance evidence. Retain the Art branch's scoped visible image frame interaction (real tap, enabled confirmation, all original import and persistence assertions), incorporate main checkpoint evidence above, preserve camera-first global + and all product code. Prior Art run 48063612588 still executing at inspection; this cumulative merge needs its own full gate. Physical crash report not resolved by CI alone.

### E-20261208-V1-STABILITY — F04/F13/C09/C10/C11/F18/M10/SA07
User reported termination on entering/editing a journal; release-blocking P0, exact device crash stack/installed SHA unavailable. Freeze feature expansion for V1 acceptance. Extend existing Canvas Art UI case after apply/undo/redo with three real calendar-to-editor return cycles, cold restart and exact persisted sticker count before restoring original; preserve every prior assertion. This synthetic fixture is not a device memory stress test or a confirmed crash fix. Main f79e3b9 run 48064355796 failed remote Photos AX resolution; integrated art predecessor 9ce8b0d passed native priority, remaining shards in flight at inspection. Merge d0d9689 changed only docs versus its first parent, excluded by push path filters; this actual regression change requests full cumulative gate. No release or device acceptance claim.

- Follow-up f79e3b9 [48064355796](https://github.com/EvieHe/moments/actions/runs/48064355796): Linux, simulator build and device build passed, 163/163 native units and 3/4 priority UI; exact 167 outcomes, sole failure actual picker selection at line 93: remote AX query interrupted by waiter after repeated image frame/hit-test requests; logs identify `PXGGridLayout-Info` virtual Image nodes. The preceding actual picker cancel and actual selected sticker drag/undo/restart passed. Replace nested predicate traversal with bounded exact image identifier + label query, one existence wait, actual visible rectangle coordinate tap, enabled confirmation and existing preview/Keep photo/two stickers/two photos/cold restart postconditions. Screenshots before selection and on failure. This exercises real system picker, not test injection or a waived business assertion. No app source change. Do not claim selection or import passed until native evidence. Re-run only priority picker + adjacent cancellation/drag and all units, then exact remaining complement on this SHA. Full delivery and true device acceptance remain open.


### REL12/REL13 — internal TestFlight first distribution
User confirms registered com.eviehe.moments.ios, new App Store Connect record and four Actions secrets. Add independent manual/push-request workflow using Xcode automatic signing/API authentication; ephemeral new bundle ID only, existing local ID and app data preserved. Archive checks manifest/identity/version/permissions and signed code, export with internal-only flag and upload; no public release or automated App Review. See [TESTFLIGHT.md](../release-v1/TESTFLIGHT.md). Current full repair run 48070287372 remains independent; no passing claim for signing, upload, device or full regression before evidence.


### E-20261208-V1 convergence — F04/SA07/M17/REL12/REL13
- Integrated main 14e8c97 into Art 60c6155. Retain Art's actual scoped photo tile selection: 48070392218 UI-1 confirmed testGlobalCapturePickerSelectionUsesExistingTodayJournal passed (53.413s), UI-2 confirmed custom notebook creation (66.182s), UI-3 confirmed testCanvasArtNormalEditorPreviewApplyUndoAndOriginal including repeated entry and restart (109.656s). Main's competing remote-picker implementation targets the same regression, not a second feature; preserve its evidence above, not replace the proven scoped implementation. Retain all TestFlight files verbatim. TestFlight 48074273194 archive failed because Apple team has no registered device/development provisioning profile; upload not performed. Full 48070392218 Linux/SDKs and all but one UI passed: calendar physical horizontal gesture did not change month; AX shows app remained on December, not a confirmed crash. Context test uses a full physical swipe from a visible enabled date; dedicated 100pt/30pt gesture threshold checks retained unchanged. This is a diagnostic correction, not proof of production root cause. Prior launch/background assertion failures and device crash report remain open pending full cumulative gate and physical acceptance. Do not ship final release.

### REL12/REL13 — external-test build request (2026-12-09)
Internal 1.0.0 (5.4) source 29dda11 [48107866612](https://github.com/EvieHe/moments/actions/runs/48107866612) attempt 4: Archive, upload and export succeeded. User reports phone installation unavailable; ASC processing/distribution and physical acceptance remain open. 174/174 native unit + 1/1 smoke at 29dda11; full UI gate remains open. Latest design-only commits preserved. Explicit user-authorized external-eligible upload request, internal default retained; no automatic Beta Review, group/public invitation or formal release. Native upload validation pending for new candidate. No product code/data changes. See TESTFLIGHT.md.

### CF-07/09 independent check and native regression triage
- 6f20243 source excerpts compiled with Linux swiftc: DailyBatchRecovery 20/20, TemplateStickerTrim/KitAlphaBounds 51/51, PageStyleDraft scope/mixed/reset 40/40 and text hierarchy 10816/10816 (latter two use explicitly minimal model doubles, not production store integration). Total 10927/10927; source-derived unit harness only. Earlier reported 74513 assertions lack a retained reproducible harness in this session; do not add these counts as verified cumulative results. Existing native XCTest remains authoritative for transactions and persistence.
- dffbca4 CI 48224462660: Linux, device SDK, simulator build and repair-first priority/unit stage pass. UI-2 14/15, failing testCanvasArtNormalEditorPreviewApplyUndoAndOriginal at stale page Style hit after sticker selection (AX final tree shows editor-sticker-art); fix helper to prefer/wait for local Art entry and explicitly wait for selection in the cold-reopen path. Existing Art apply/undo/redo/repeated entry/Original assertions preserved; root-cause hypothesis requires rerun. Other shards not yet fully verified. No TestFlight upload on integration.

### Reproduced portable checks and actual native evidence (2026-12-09)
- Linux swiftc recompiled source excerpts for DailyPreviewWindow (5252/5252), DailyPageWindow (25/25; fixed UTC calendar and POSIX locale), DailyFlightGeometry (3/3), JournalManualContour (7/7), camera wall-clock/offset/JSON validation (324/324), and daily mask pixel threshold (96/96). Combined with earlier verified recovery/alpha/style checks in this session, total 16634/16634 assertions. No cumulative addition of the previous non-reproduced 74513 count. Temporary harness is not the iOS target; source copied from 6f20243/741a6d, no UIKit, actual Vision, real store or UI execution. Nine of 21 audited incremental rows have a tested independent logic component: CF-05-P01, CF-02-P03, CF-10-P01, CF-04-P02, CF-03-P03, CF-06-P01, CF-09-P01, CF-09-P02, CF-05-P02 (9/21 = 42.9% coverage, not full row acceptance). DailyBatchRecovery separately tested; alpha scan covered, full measured SwiftUI board not covered. Style uses minimal model doubles. Retain all native acceptance requirements.
- dffbca4 CI 48224462660 native build log: exactly 190/190 native unit and 5/5 prioritized UI passed. UI-2 14/15; other 3 shards still running at inspection. Latest code differs; current candidate requires cumulative native regression. TestFlight 48207414919 at main ecae63c confirms external-eligible 1.0.0 (6.1) upload succeeded, not Apple processing/group/installation evidence; does not contain Capture First integration. No newer TestFlight requested. Do not distribute as the new candidate.

### Independent checks and full UI failure triage (2026-12-09)
- Actual Linux swiftc execution in this turn: 1d04583 exact source method excerpts with minimal value/storage/thumbnail doubles, metadata editing/clearing/scope/invalid input 27 assertions, daily reference/representative/removal isolation 30, notebook neighbour prefetch order/dedup/48 cap 5; 62/62. Source-excerpt StickerSweepSession and StickerSweepController (Foundation, no doubles for selection logic): 217/217 covering add/remove, rapid jumps across 1–100 tiles, repeated visits, offscreen exclusion, scrolling frame refresh, cancellation and tap reset. Total new verified 279/279. The storage double's rollback is NOT evidence for production disk transactions or physical UI. Temporary local harness; no claim of whole-app line coverage. Prior 9/21 coverage reported in previous ledger; 3 additional independent logic components exercised (CF-03-P01 same-source location, CF-01-P01 prefetch, CF-02-P01 sweep), so 12/21 cumulative recorded component coverage subject to prior harness limitations; no complete row acceptance implied. Daily removal reference semantics separately tested as supporting CF-02/11.
- CI 48224462660 on dffbca4: UI-0 15/15; UI-2 14/15 (Art departing-dock race, previous fix 741a6d); UI-3 14/16 (testAddIndependentTextUndoRedoAndRestart screenshot timeout, preserve all evidence/assertions and rerun; testSelectedStickerFlatShareIsSeparateFromEditableGift failed at prior default PNG assertion, which conflicts with CF-07 current appearance default). Updated share regression to verify current appearance first, explicit PNG, Outlined, and return to current, retaining flat-share vs work package checks. UI-1 still running at inspection. Latest cumulative SHA not yet native-tested. No release or TestFlight yet.

- Final CI 48224462660 on dffbca4: 190/190 units, 5/5 priority UI, complement UI-0 15/15, UI-1 14/15, UI-2 14/15, UI-3 14/16; total UI 62/66. Four failures: Art stale dock, screenshot timeout, obsolete share default, paper style Apply. UI-1 paper choice final AX tree confirms the parent editor-inspector-Style identifier overwrote BOTH Apply and Cancel button identifiers (actual accessibility defect). Move panel identifier to actual title text, keep 165pt fixed geometry, stable page-style-apply/page-style-cancel and strengthen native hit/enable assertions, keep undo/redo/restart. Re-run all four exact tests plus new daily edge and prior photo/art viewport paths with CI10 repair. Independent Linux Swift execution: exact JournalMotion edge threshold excerpt 46/46 across five widths; threshold only, not UIKit recognition. This turn total 325/325 verified new assertions, additional four incremental component scopes exercised; cumulative recorded 13/21 = 61.9% (previous nine based on prior recorded harness, not whole-app coverage or full acceptance). Latest source changes not yet native-validated; TestFlight not uploaded.

## Combined integration checkpoint (TV301–07 / CF-03/08/09/11/12)
Frozen inputs: Capture First ce1c8b3, template 6ad742d (c7a7ed1 plus background/copy fix), Art Studio 1bb0aef. Main ecae63c unchanged. Template PR #8 not yet merged; stage exact non-overlapping geometry/assets first. Version policy compiled and executed on Linux Swift (MomentsSchema.swift SHA256 19a83b2a93ade222476675cdf5e115040fe426e716820ece87b4b3722b88e18d): 244/244 assertions. No actual archive migration or native integration yet. Policy: legacy JSON v1–3 and framed MOMENTS3/4, capture JSON v4/MOMENTS5, composition JSON v5/MOMENTS6; combined composition reader supports capture, old readers must reject newer features, exchange v2 for extended page geometry. No runtime import gate broadened before combined models are wired. Pending merged page/metadata models, real archive round trips, renderer and UI, Art Studio and complete gate. Template source fixes: parser/format keys 566 synchronized (30 additions), compiler repair not rerun independently. Preserve all approved visual presets and source tests. No release.

### 2026-12-09 AV01–05 / TV301–07 atomic integration staging
- Frozen HEADs: integration 69e5b4cc9fc6501da56781252a752ea74977a884, art da5b087cc1ace63e946b864c577542973bb104a8, template 6ad742d568ed27a244b73bb780814e190e66978f, main ecae63ce8677b419c7fb68e7ef9c7fc3145d8df9. Compared complete Git trees: art 16 non-overlapping paths, 14 shared paths; template 13 identical paths, 19 shared paths and one workflow path. Staged 15 exact art blobs (native kernel, renderer, recipe controls, tests, scripts and approved reference documentation/assets) and unioned both CI branch filters, retaining integration code. No merge parent yet: remaining shared UI/store/provenance/copy/test paths must be semantically merged before running CI. This intermediate checkpoint intentionally uses [skip ci]; no new app compilation, self-test, visual acceptance or TestFlight claim. Prior run 48232604734 passed all required jobs on earlier source; not a certificate for this SHA.
- Open Art shared files: `moments-personal/App/CanvasStickerArtReview.swift`, `moments-personal/App/JournalAutoLayout.swift`, `moments-personal/App/JournalTemplateComposition.swift`, `moments-personal/App/LibraryStickerArtSheet.swift`, `moments-personal/App/PersonalRoot.swift`, `moments-personal/App/PersonalStore.swift`, `moments-personal/App/StickerArtSheet.swift`, `moments-personal/App/WorkPackageCodec.swift`, `moments-personal/App/en.lproj/Localizable.strings`, `moments-personal/App/zh-Hans.lproj/Localizable.strings`, `moments-personal/Tests/PersonalStoreTests.swift`, `moments-personal/UITests/PersonalNavigationTests.swift`, `moments-personal/docs/experience-polish/MASTER-ACCEPTANCE.md`, `moments-personal/docs/experience-polish/R01-COPY-CANDIDATES.json`. Preserve daily-record metadata, schema compatibility, current appearance, selection, locks, source provenance and all tests; don't mark AV/TV/CF rows complete from blob staging.

### AV04 combined persistence checkpoint
- Candidate combines stable collection IDs/immutable placement snapshots with independent V6 color-only art provenance. Optional artColorBase / CollectionArtPresentation.input retained by GC and backup; private recovery fields stripped on Work export. Art-aware JSON v6 / MOMENTS7 framing added to prevent older readers silently discarding provenance; legacy v1–5 / MOMENTS3–6 preserved. Source replacement guards passed; UI wiring, schema/store regression tests, native compiler and visual gate remain open. [skip ci], not deliverable.

### AV04 shared controls integration checkpoint
- Detail, library batch and canvas Art now use the shared recipe controls including Color only and six independent adjustments; retained Capture First Original restore, stable preview, cancellation, save path and per-placement selection. Current page style/composition progress counts use actual render input. Exact-match source edit guards passed; localization merge, native compile, product visual review and full tests still open. [skip ci].

- AV04 candidate copy: merged 20 new Art keys into the existing English, Chinese and canonical catalog without changing any existing localized value. Exact parsed .strings key uniqueness and parity: 630/630. Chinese aesthetic copy approval and actual repository copy gate remain pending.

- AV04 regression inventory: retained both Art branch store tests (same-root distinct artwork inputs, neutral/reset/undo/GC/backup, batch reuse/pending/duplicate) and its UI color-only slider/reset/cancel case. Added Capture First stable-ID/in-place collection art + retained historical layer + v6 JSON backup round-trip test; expanded schema matrix to Art v6/MOMENTS7. Tests are code candidates, not executed native evidence. [skip ci].

### 2026-12-09 integration independent verification and copy correction
- Exact combined MomentsSchema.swift Git blob a785a209d056076d8b1902f1b917f3c97d86cf1f compiled and executed on Linux Swift: 354/354 schema version matrix assertions passed; no claim of native archive/restore execution. Strict copy verifier-equivalent JS check exposed an unsupported candidate comment in both localization files; removed comments only, then all 630 keys match the canonical Chinese and identity English catalog, placeholders and three permission keys pass. Actual CI Python gate remains pending. Template shared paths reviewed against 6ad742d; per-instance dailyPlacementEvent uses exact record/day/source and real EXIF, no fabricated collection creation time. Combined page extent/section export and legacy routes retained. Native compilation, real store/visual/physical performance remain open. No main merge or release.

### CI repair-first combined checkpoint — AV05 / TV307 / CF-12
- Actual Art da5b087 run 48233432340: device build succeeded; Linux passed copy 556, geometry and legacy 9 recipe checks, then timed out in verify-art-stroke-bounds.sh at shared 55s (orphan art-studio-check); simulator cancelled and native tests skipped. Split unchanged optimized V6 commands into own portable suite, 90s bounded timeout; keep legacy 55s and parallel workers, preserve all assertions and dependency coverage. Added selector contract cases. No assertion failure established for V6. Source and test checks pending actual hosted result. Submit one repair-first cumulative gate with 8 exact affected UI methods, all units, both SDKs and complement; do not treat started CI as green. Source branches and main unchanged; no TestFlight.

### CI repair 2026-12-09 — run 48243701909
- Native arm64 build and focused test build both failed at JournalCompositionReview.swift:145 because the trailing-closure background overload did not resolve for the supported SwiftUI deployment target. Replaced with the explicit View.background(ShapeStyle) overload, preserving exact paper color and safe-area fill.
- Linux fast feedback stopped at git diff --check due solely to one extra blank line at EOF in verify-art-stroke-bounds.sh; normalized EOF. Earlier artifact kernel timeout was not reproduced in this run because diff check stopped before tests. Copy 630/630 and 14 selector contract checks passed before diff gate.
- Both native failures shared the same source compile error; no XCTest executed. Retry all native gates after this fix; no test removal or weakened timeout.

### CI repair follow-up
- Run 48246569684: Linux portable suites passed (6/6, 37.7s); native arm64 compile found previous background fix still passed a View to ShapeStyle. Corrected to pass plain Color; SwiftUI ShapeStyle background extends through safe areas by default. New full validation required.

### CI repair follow-up 2 — SwiftUI optional shadowing
- Run 48247014195: both iOS device and simulator build reached JournalCompositionReview.swift:141 and failed because `if let error` shadows the @State error property; Retry then attempts to assign nil to the immutable String binding. Renamed the local optional binding to `message`, leaving Retry's `error=nil` bound to the state property. No UI behavior change. Portable checks pass; Xcode compiler still required for native confirmation.

### Final V1.0 experience review — 2026-12-09
- Added consolidated product/interaction/visual/data/performance acceptance and single end-to-end Demo journey in `FINAL-V1-EXPERIENCE-REVIEW.md`. It distinguishes source-code paths, simulator evidence and real-device-only evidence; no unsupported completion claims.
- Current candidate d4f8932: native build, unsigned device SDK, Linux fast feedback and UI shard 2 passed; other UI shards still running at review time. Global capture picker cancellation test passed; camera-internal gallery physical path remains unverified on simulator.

### Capture-first UI evidence refresh — run 48248035894 @ d4f8932
- Native build, unsigned iPhoneOS SDK build and Linux fast feedback passed. UI shard 2: 17/17; shard 3: 18/18; shard 1: 17/17; shard 0: 206 unit/UI assertions, zero failures (job later marked cancelled by runner although xcodebuild summary and target capture tests passed). `testGlobalCaptureDirectPhotoPickerCancelDoesNotCreateJournal` and `testGlobalCapturePickerSelectionUsesExistingTodayJournal` both passed. This proves simulator no-camera fallback, actual PhotosPicker selection, daily preview and cancel/history preservation; it does not prove the physical camera UI's internal album button. Full regression gate was skipped, so run `[ci:full]` on final candidate.

### Final V1 candidate preflight — full regression requested
- Consolidated requirements and delivery plan committed in FINAL-V1-EXPERIENCE-REVIEW.md. Before full gate: native build/device SDK/Linux passed on d4f8932; UI shards 1/2/3 passed 17/17, 17/17, 18/18; UI shard 0 produced 206 assertions with zero failures including picker selection test but job ended cancelled. This is not a complete full-run green. Full CI required on current candidate.

### Editor-entry crash hardening — dense media memory budget
- Main `feat/moments-personal` received a bounded-resolution editor path: while editing, non-selected media uses the existing 512px thumbnail tier; only the selected object upgrades to the 1600px detail tier. Reader mode and selected-object detail remain unchanged; exports continue to read immutable original media. `JournalPaperMedia` task identity includes media key and tier so selection changes cancel/restart the correct decode. Added a 12-distinct-1600×1200-photo editor-entry UI fixture/test. This is a defensive fix for a concrete memory-amplification risk (per-view strong references bypass NSCache's totalCostLimit), not a confirmed attribution of the user's device crash until crash log/device reproduction. Native CI and physical device validation required.


### 2026-12-09 physical-device regressions reported after integration install
- User re-tested `integration/ios-v1` and confirmed editor entry still crashes. Earlier 512px non-selected / 1600px selected media loading remains a defensive memory optimization only; it is NOT a confirmed crash fix. Exact root cause is open pending the device `.ips` crash report and matching build SHA. Do not close editor crash acceptance from simulator compile or source review.
- User also reproduced Art V5/V6 preview spinning without a result. Added cancellation-state recovery to single and batch Art preview and a five-style real-photo render timing test. Original AV02 algorithm parameters were preserved; no lower-resolution algorithm substitution is accepted. Await native results and device confirmation.
- User reported the camera's Photo Library action after global + did nothing. Code now defers PhotosPicker presentation until the UIKit camera full-screen dismissal has completed. Existing simulator PhotosPicker selection test covers the no-camera fallback, not the physical camera overlay handoff; this path remains device-only until verified.
- Current repair candidate begins at `29d8a58`; code fixes are on subsequent integration commits. Record exact final SHA, CI job/test evidence and physical-device confirmation before closing any P0. Requested user evidence: iPhone Analytics Data `.ips` crash report from the failure time; also clarify whether tapping Photo Library fails to open the picker or the picker opens but selecting a photo does not continue.

### P0 device regression closure — implementation batch
- Stable root PhotosPicker now handles both global capture and collection imports; explicit collection destination prevents accidental daily writes. Existing camera dismissal handoff remains separate from physical-device evidence.
- Editor header, viewport and footer constructed independently with type-erased boundaries to reduce giant SwiftUI generic stack frames; no layout or gesture changes intended. Exact device crash attribution remains open without matching .ips.
- Shared Art controls ignore unchanged recipes; single/batch previews use revision plus request identity and debounce slider input, with cancellation recovery. Canvas follows the same no-op rule. Debug app compiles optimized with Debug assertions retained; frozen V5/V6 analysis parameters, test assertions and Release settings unchanged. Verify native build, real photo timing, Color Only UI, full regression and true-device evidence before release.

- Dense editor regression: previous CI reached the editor but no seeded objects were visible. Replaced oversized launch-environment backup transport with a DEBUG-only isolated fixture using the real `keepPhotos` transaction; exactly 12 distinct 1600×1200 media are persisted, and UI traverses the viewport to assert all 12 identities and inspector entry. This is a test-fixture repair, not evidence of the physical-device crash being fixed.


### E-20261209-EMPTY-EDITOR — P0 physical empty-page report (CF-08/09, F13, Q11, A01/A07)
- User reports an untouched blank journal also crashes on entry. Media load is not a necessary trigger. Prior memory-tier mitigation is retained but is not root-cause evidence.
- Candidate change: bound SwiftUI generic construction at inspector, dock, canvas and primary-note boundaries; preserve layout, focus, IDs, gesture and persistence paths. This targets a plausible stack-pressure contributor, not a confirmed crash signature.
- Extend testNewNotebookHasCleanNavigationAndNoBlankJournalAfterDone with three additional real empty entry/exit cycles, foreground state, primary field and Layout action assertions, and unchanged no-blank-page assertion. Existing independent text undo/redo and dense-media regressions remain required.
- Status: implementation candidate; native build, regression and physical reproduction pending. No release or crash-resolution claim. No user data deletion required.

### CI12/Q11 — repair-only workflow checkpoint
Added integration-only exact UI diagnostic route and suppressed duplicated native runs for same-repo draft integration PRs; ready PR/full release gate retained. Previous ec9a694 push 48289416808 failed two UI methods: testDailyEmptyCollectionPagingAndEdgeBackDoNotCreateJournal and testGlobalCapturePickerSelectionUsesExistingTodayJournal. Pilot both exact methods; no assertion removed or product code modified. All software/device acceptance remains open where not evidenced. See CI-ITERATION-OPTIMIZATION.md for scope; do not count diagnostic as release evidence.

## MF-20261210-01 r4 — approved experience simplification

See [batch requirements and live acceptance ledger](MF-20261210-01.md). New product decision: default fixed portrait notebook pages, independent same-day Diary pages, recoverable page deletion; compact daily grid; direct Layout and Style; template assets reused without independent generation mode. Old journal migration not required for this iteration. Historical acceptance remains recorded, but superseded UI entry expectations must be replaced by tests for approved new behavior. Implementation candidates and unrun native/device verification are explicitly separate.


## Engineering Review Register — ongoing development review (2026-12-12)

**Review baseline (product code):** `integration/ios-v1@8a3bb7f98668605cfadf16360a04d1f892747398`  
**PR:** #9 (Draft). This is a continuing development review, not a release-readiness verdict. Findings distinguish confirmed implementation risks, missing verification, and approved-but-not-yet-productionized scope. A finding is closed only after a fix or explicit scope decision is committed and its stated verification is completed on the relevant SHA.

### Open findings

| ID | Priority / status | Area | Finding and evidence | Required next action / closure evidence |
|---|---|---|---|---|
| REV-001 | P2 / FIXED · VERIFY | Work import performance | Original finding: staged previews and up-to-200 MB package validation/copy ran synchronously on the UI actor. `WorkReceiveSheet` now loads bounded 160px previews on a cancellable worker; `PersonalStore.receiveWorkAsync` validates staged and existing content-addressed assets off-main, then performs the notebook transaction on MainActor and hard-links verified immutable media. Progress, cancellation and retry remain available. Added async additive-import/idempotency and tampered-stage tests, bounded/symlink preview tests, and receive-flow UI coverage. | Native unit/UI proof is pending on the current candidate; large-package responsiveness and main-thread stall measurements, plus a successful real Files-provider import on device, remain required before closure. |
| REV-002 | P2 / FIXED · VERIFY | Camera lifecycle | Original finding: start/stop and capture recovery lacked AVCapture interruption/runtime-error observers. Current `JournalCameraController` now observes `wasInterruptedNotification`, `interruptionEndedNotification` and `runtimeErrorNotification`, invalidates in-flight capture generations on interruption, and attempts session recovery when foregrounded/available. Portrait preview and output use rotation-angle APIs. | Injectable lifecycle/state-machine tests and physical-device checks for permission denial, interruption during capture, repeated presentation, camera switching and Live Photo recovery are still required. Do not close on simulator build alone. |
| REV-003 | P2 / FIXED · VERIFY | Nearby sharing | Original finding: encrypted nearby transport existed only behind DEBUG entry points. `WorkSendSheet` and `WorkReceiveSheet` now expose Send nearby / Receive nearby in production builds. The flow includes Bonjour discovery, pairing-code comparison, mutual confirmation, encrypted transport, receiver destination selection, progress, cancellation, durable import, receipt acknowledgement and retry/failure states. Nearby receive previews and import run off-main; UI tests assert both production entry points are present. | Two-physical-device acceptance remains open: discovery, matching/mismatched code, decline, transfer interruption, receipt acknowledgement and optional proximity feedback must be exercised before marking the capability closed. |
| REV-004 | P2 / FIXED · VERIFY | Calendar regression depth | Original finding: occupied-slot swap was checked only as an in-memory proposal. `testCalendarAssignmentPersistsAndMovesOutOfPeriodMediaWithoutDuplication` now uses real PNG media and covers apply, occupied-slot replacement, undo/redo, cross-period rebuild, cleanup and restart. `testCalendarAssignsAndPersistsRealDynamicStickerMedia` additionally persists two dynamic sequences, their frame bytes, still sources and movie files through calendar assignment and reopen. | Execute both tests on the current native candidate; verify exact assertions and retain the run/test evidence before closure. |
| REV-005 | P2 / FIXED · VERIFY | Receive-flow UI coverage | Original finding: sender UI had coverage but receiver flow did not. Added `testWorkReceiveFilePreviewDestinationAndDuplicateReceipt`: invalid-package recovery, staged preview, file-picker cancel/reselect, destination selection, receive confirmation, receipt display and idempotent duplicate receipt. Stable accessibility identifiers were added to the relevant controls. | Native UI execution is pending. The automated test uses a deterministic local fixture for successful import; successful selection of an actual exported file through the system Files provider remains a manual device check. |
| REV-006 | P2 / OPEN | CI evidence | The focused run `48907299720` was triggered on ancestor `bf96465315bab45c1ee672292ccd7ac09ff606d6`, not current HEAD `8a3bb7f98668605cfadf16360a04d1f892747398`. Its unsigned iPhoneOS arm64 build passed; simulator build/selected UI plus all unit tests were still running at this checkpoint. Later changes to media decoding, calendar tests and receive UI are not covered by that run. | Run current-HEAD native validation and final `[ci:full]`; retain exact run, job and test evidence. Do not inherit the ancestor's result. |
| REV-007 | P3 / OPEN | Architecture / maintainability | Two high-change files remain unusually broad: `PersonalRoot.swift` is 7,679 lines and `PersonalStore.swift` is 4,049 lines at this baseline. The store owns persistence, history, media, layout and exchange responsibilities; the root view contains many UI flows. This is a maintainability and change-risk concern, not by itself proof of a runtime defect. | Map ownership and dependencies before extracting focused services/views. Refactor incrementally with behavior-preserving tests; do not undertake a broad rewrite during active feature delivery. |
| REV-008 | P2 / FIXED · VERIFY | Live Photo import performance | Original finding: still/movie reads, validation and temporary movie writes could run on MainActor. `PaperBackgroundLoader` now bounds still/movie reads and ImageIO validation on a worker; `DynamicStickerSession` stages movie bytes, decodes candidate previews, reads selected full-resolution cutouts, encodes and composites animation frames off-main. Selection previews remain downsampled while the chosen output retains full resolution. Added bounded image, oversized-dimension, cutout-preview and frame-compositor tests. | Native tests, large Live Photo responsiveness profiling, cancellation/background/foreground cleanup and real-device playback/capture remain required before closure. |

### Additional audit evidence (2026-12-12)

- Localization static audit: English and Simplified Chinese each contain 630 unique keys; no missing keys, duplicate keys or format-placeholder mismatches. The two identical values are the numeric percent format token and the brand name `Moments`; this is not currently a parity defect.
- Calendar typography/assets: no font binaries are bundled in the iOS app tree. This matches the recipe specification: the selected title faces are explicitly marked unlicensed/unverified and not bundled; preview uses available local fonts and neutral paper. Do not replace them with substitutes. Keep native visual approval pending owner-selected real backgrounds and exact font licensing/availability.
- Privacy manifest: tracking is false and collected-data types are empty; UserDefaults and SystemBootTime accessed-API reasons are declared. The file itself labels this a release-preparation candidate requiring a full source/archive audit. This is not release compliance sign-off and remains a pre-release gate, not a current development defect.

### Implementation update (2026-12-12)

- Product source checkpoint: `integration/ios-v1@8a3bb7f98668605cfadf16360a04d1f892747398`. Findings REV-001/002/003/004/005/008 have implementation changes and remain FIXED / VERIFY, not CLOSED; REV-006 remains OPEN because the active focused run is on an ancestor SHA; REV-007 remains a deliberate incremental-maintenance concern.
- Current focused run 48907299720: unsigned iPhoneOS arm64 build passed. Simulator build plus selected Work receive/send UI and all unit tests were still running at this checkpoint. The focused run does not include subsequent source changes and is not a release gate.
- Added real-media calendar persistence/undo/redo/cleanup coverage, asynchronous receive validation and idempotency coverage, bounded image preview/security coverage, and off-main Live Photo cutout/frame processing. Production nearby entry points are no longer DEBUG-only. Two-device nearby acceptance, real Files-provider selection, camera lifecycle and media performance measurements remain device checks.


### Review notes and operating rules

- The findings above are the current active register, not a complete review sign-off. Continue reviewing the remaining changed Swift files, UI flows, geometry/gesture arbitration, rendering/performance, localization, privacy configuration and asset/font provenance.
- Status meanings: **OPEN** = evidence-backed issue or verification gap remains; **SCOPE-GAP** = requested capability is not yet in the production flow; **FIXED / VERIFY** = code change exists but required proof is pending; **CLOSED** = stated closure evidence is present on the relevant SHA.
- Do not classify an intentionally unfinished feature as a code defect. Do not classify a test gap as a reproduced runtime failure. Do not close an issue using an ancestor SHA's CI result.
- Each future review pass must re-read this register, re-check the current product HEAD and update existing IDs in place. Add a new ID only for a distinct finding; preserve the original evidence and closure history.
- Review baseline is historical. If the branch advances, re-check affected findings against the new HEAD before claiming they still reproduce. No product code was changed by this review-register update.

### Native compile repair verification (2026-12-12)

- Run 48807062707, job 150060189398: `PersonalRoot.swift:1623:14: error: type '()' cannot conform to 'VisualEffect'`. The failed source c125d86 omitted the explicit return in the multi-statement scrollTransition closure; current source at 2f729e3 already has `return content.scaleEffect(scale).opacity(opacity).offset(y:offset)`. Preserve the concurrent fix. Request focused native verification; status pending, not a full acceptance gate.

## 2026-12-16 真机录屏再反馈：浏览热路径与贴纸列表背景

基线 `a8f0f09a0a143c0ece3522e9c51571138f54d325`；源码候选 `3cd6c0641422ac3c0991f4871d3496a50ff6c0be`（含 `4cfe4d8`）。用户录屏显示手帐浏览翻页、贴纸分类/滚动仍卡，贴纸列表上下硬边界，重开相关 CF-01/CF-07/CF-10 与性能验收，不把历史通过算作本次通过。

| 子项 | 对应 | 可验收行为 | 实现 | 自测通过 | 产品符合 | 证据 |
|---|---|---|---|---|---|---|
| CF-07-PERF-01 | CF-07/10 | 列表共享首页全屏背景与滚动边缘渐隐、最后一行不被浮动 dock 遮挡，批量工具保留独立空间 | I | 待 | 待 | 4cfe4d8；滚动/短列表/选中/不同背景截图待验证 |
| CF-07-PERF-02 | CF-07/10 | 普通列表不做每格几何 preference、重复入场或整网格动画；分类缓存随内容变更失效，双指密度/定位/扫选保留 | I | 待 | 待 | 4cfe4d8、3cd6c06；新增 testUniformLibraryFramesMatchGridAndRemainBounded、testBrowseStickerCacheInvalidatesOnCanonicalMutations 尚未执行 |
| CF-01-PERF-01 | CF-01/10 | 隔离不变纸面与翻页位置；快速翻页不触发重复邻页预取，保持原生滚动、透视、媒体与阅读入口 | I | 待 | 待 | 4cfe4d8、3cd6c06；完整滑动/冷缓存/动态媒体回归待验证 |

累计增量：源码实现 3/3，执行通过 0/3，产品符合 0/3。全量 CI [49728192214](https://github.com/EvieHe/moments/actions/runs/49728192214) 针对源码候选已排队，非通过。Linux 环境无 Xcode/实体 iPhone；尚无 FPS、hitch、CPU/GPU 或原生截图证据。按同设备/数据/构建配置做基线和候选对照：冷启动后进入同一本、连续正反翻页、快速扫分类、连续上下滚动、2–6 列缩放和末行停靠，记录 Instruments Animation Hitches、SwiftUI Updates、Time Profiler、内存峰值；同时回归筛选、批量选择、搜索、详情和动态贴纸。若仍卡顿，按采样决定 UIKit/CALayer 承载与栅格缓存进一步重构，不能仅靠减动效或降低画质。此次不新增用户入口/文案/步骤，不改存储 schema 或纸面内容；普通列表不再逐格入场，改用稳定显示，分类指示反馈保留。未请求新 TestFlight，未发布。

### P0 notebook stability — owner recordings 2026-12-16
Diary shelf opening (8–11s) and kitty reader after repeated turns (7–22s) both leave foreground. Exact installed build and symbolicated .ips/JetsamEvent not supplied; root cause remains unconfirmed. Mitigation: size-aware and bounded reader decode, cache-only pressure eviction, release offscreen local images, explicit original-photo detail load, duplicate rank tolerance, type boundaries at read-only object, page, adjacent page and snapshot. Preserves the parallel rotation metadata fix (215b450) and native arrival/texture implementation; no editor schema, gesture or path changes. Unit coverage added; Release build, actual crash repro, device FPS/peak memory and product acceptance remain open. No stable release claim.


### Mainline P0 stability evidence retained at integration
RPReplay_Final1797403206: diary shelf opening around 8s; card visible 9–10s; app leaves foreground around 11s. RPReplay_Final1797403268: kitty opens around 7s; reader and repeated turns 10–21s; app leaves foreground around 22s. No symbolicated .ips/JetsamEvent or exact installed build number provided; cause not yet established. Source fixes address a concrete high-risk allocation path: every reader asset formerly requested 1600px independently. Now choose actual displayed pixel tier, cap detail on dense pages, avoid retaining high-res source for small assets, clear offscreen reader state and caches under pressure, and fetch explicit original-photo detail on demand. Isolate read-only asset, adjacent page and ImageRenderer generic boundaries; guard duplicate rank keys rather than trap. Editor data, controls, z-order, motion and user steps unchanged. Regression unit test added; Release compile, crash reproduction and device trace pending. Status: mitigation source 1/1; verified crash fix 0/1. Do not claim resolved or publish an unverified build as stable.
Follow-up: pressure eviction retains in-flight visible decoding; ported the independent rotated-artwork metadata boundary from feature commit 215b450 without merging experimental compositor or changing geometry. Both fixes require current-source device verification.


### 手帐翻页及打开性能专项（2026-12-16）

独立分支 `fix/notebook-turn-render-performance`；基线 `4f6421bf5f30a69624dbbbc9c234fd65cda5f413`。源码候选 `799cdf6949c9b6b8c757fc2632a5054ef087808c`。本轮不改变视觉参数、纸面画质、导航层级或存储格式。

| 验收项 | 实现 | 自测执行 | 产品符合 | 验证边界 |
|---|---|---|---|---|
| CF-01-PERF-02 非首页冷打开直接准备记忆页，避免先挂载第一页附近；原生滚动定位成功、手指接管或有限超时后以真实偏移为准 | I | 待 | 待 | testNotebookPagerPrimesRememberedPageAndClearsPendingFocus；真机验证第 1/中间/末页、不同纸张比例、返回重新进入 |
| CF-01-PERF-03 封面打开、内页放大及回退的冻结纸面内容与逐帧变换解耦，动态媒体环境与缓存版本仍生效 | I | 待 | 待 | NotebookFlightPaper；冷/热缓存、动态贴纸/Live Photo、反向接管与关闭的视觉连续性 |
| CF-01-PERF-04 页面移动与贴纸惯性使用独立发布信号，零惯性平移不通知每个贴纸；固定结构和 Reduce Motion 保持 | I | 待 | 待 | testNotebookInertiaSignalIgnoresPurePageTranslation；全屏和卡片连续快翻、急停后贴纸不继续跳动 |
| CF-01-PERF-05 转场期间优先可见资产解码，邻页推测性预取延至原生滚动与转场静止后，取消旧任务 | I | 待 | 待 | 冷缓存打开、快速正反翻页、长书、缓存压力与资产出现时机 |

实现 4/4；执行通过 0/4；产品符合 0/4（均待验证，不把源码提交等同通过）。现有回归测试未删除。实际可感知优化程度必须在同一 iPhone、相同数据与构建配置下对比基线：Animation Hitches、Time Profiler、SwiftUI Updates、峰值内存，60Hz 帧预算 16.7ms / 120Hz 帧预算 8.3ms。关注首触到动画开始、冷/热打开、连续正反翻页、全屏查看与上滑返回；若仍有卡顿，按采样热点推进合成层/原生承载优化，不先假定渲染架构已彻底修复。本次新增用户步骤、入口、文案 0；旧行为不做产品取舍；未发布、未合并主开发分支。


整合说明：以上历史候选已合入主开发线；浏览卡片保留潮汐分支的 CALayer driver、到达状态 admission 和全屏布局，独立惯性信号仅用于阅读层；新增记忆页初始定位时不提前触发到达动画。两边测试保留，整合后的 CI 与真机验收单独记录。
