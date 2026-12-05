# Editor V3.1 — 纸面直接操作与创作体验
2026-12-05；走查基线 `6bf1ffadf428fdb6b1d020a5e016c2bc8dc0e241`。用户真机反馈驱动。状态：用户于 2026-12-05 确认上一轮 V3.1 方案，作为实施基线；尚未实现、尚未验收。保留 V3 已认可的 UI、全局 +、连续跟手取贴、原图回访、历史数据和本地优先。本文覆盖旧规格中冲突的 More、文字实线框约定；不删除旧能力或未关闭条目。重大视觉取舍先做可交互对照；已确认方向无需重复审批。参考 [Apple Photos](https://support.apple.com/en-ca/guide/iphone/iph0f3ebb1dd/ios)、[UIFont](https://developer.apple.com/documentation/uikit/uifont)、[Goodnotes Shape Tool](https://support.goodnotes.com/hc/en-us/articles/13682939148943-Improved-Shape-Tool)。

## V31-01 图片直接裁剪与变换（P0，F04/F08/C09/C12/A05/A06）
正常选中：四角等比缩放、拖主体移动、双指缩放/旋转。Crop：默认 Free，冻结原始图像到屏幕映射，显示整个可用原图（边界外低透明度）、裁剪框八个触点（四角/四边）、拖框自由改比例，对边/对角固定，三分网格仅拖动时出现。框内移动原图、双指以焦点缩放原图，裁剪框不随之跳动；裁剪与对象 transform 互斥；比例 presets 可横滑，非必经。非矩形形状按其固定或支持的外接矩形比例调整图像内容，明确区分。退出时保留对象视觉中心与旋转，原图无损，取消恢复精确状态；应用一个 undo 命令。核对 320/390/430pt、旋转和不同画布 zoom、极宽/极窄原图、拖四边/四角/越界/取消/重启/导出、同图取贴不变。现有四角仅在 Original 且随裁剪变化重新布局，不代表体验通过。

## V31-02 经典相框（P1，F08/A05/A14）
Shape 决定图片掩模，Corners 控制圆角，Frame 决定印刷/纸边风格，不再把 Rounded 当新相框风格。候选：None、Print（等宽薄白边）、Polaroid（宽底留白）、Vintage print（暖纸/细内框）、Film（深色底与克制的胶片孔）、Tape（半透明纸胶带，定位固定、不过度装饰）。用同一张真实照片做等视觉面积缩略图，避免文字卡片。边色/宽度按样式可用，胶片孔与邮票外轮廓有区别。先对照 6 款，剔除低辨识度版本。旧 Rounded 保持外观解码，其他旧值原样；非矩形不适用 Polaroid/Film 时提示可选替代，不静默改变原图。共用读/编/封面/导出 renderer；取消和撤销、透明边缘、横竖比例、旧档案一致。

## V31-03 统一文字对象（P0，F04/F09/C09/C12/A01/A02/A08）
单一对象 ID/逻辑尺寸/旋转/位置/选中框：单击选中、选中后拖框内或边框移动、双击/编辑工具进入原地输入；输入态保留同一个虚线框，隐藏冲突缩放手柄，文本内手势属于 caret，边框移动需先完成输入且不丢字。Done 返回选中态而非创建另一个框。边框只在编辑选中出现，轻墨色虚线，屏幕空间恒定；侧边调整宽度并重新换行，角缩放整个对象。首条 note 保留原空页点纸即写和草稿兼容，输入完成走相同对象交互；不要静默重定位旧内容。长按不作为必须移动的入口。验证首条和后续 note 的中英混排、换行、旋转、字体变换、键盘、空文本、移位、侧边拉宽、退出与草稿恢复，保存和导出同布局。

## V31-04 字体与统一颜色（P1，F09/V02/A03/A14）
运行时 UIFont.familyNames / fontNames(forFamilyName:) 枚举可访问字体，过滤符号/无效、按实际 glyph 覆盖标注中文适用，默认精选中文黑体/宋体/楷体/圆体/手写候选（仅设备确实可用），英文经典 serif/sans/mono/handwriting；提供完整可用字体列表、搜索、最近使用、真实中文和 Aa 预览，按语种/分类。存可选 PostScript name，旧 NoteTypeface 兼容，缺失保留原字段并回退，测量、输入、画面、导出使用同一个 font resolver。字体是否内置以设备为准，不捆绑系统字体。自定义色板提供系统或统一色谱/网格、RGB/HEX、最近使用，颜色选择直接实时预览并可取消，统一文字、照片边框、贴纸、装饰。颜色可达性、深浅纸张、混合字符、缺失字体/备份迁移、一次撤销。

## V31-05 真实轮廓描边（P1，F05/V04/A04）
区分 Stroke（None/Solid/Dash/Dot）、Color、Thickness、Gap（与 alpha 边界间距）；保留现有 white/cream/ink/paper card 旧样式及默认白边。真正沿 alpha 外轮廓/偏移路径描边，保留内部透明孔洞语义；不以外接矩形冒充，不把虚线烘焙进素材。圆头、dash spacing 随 stroke 合理匹配，gap 和线宽独立。缓存轮廓/偏移路径，避免 slider 时逐帧昂贵计算；实时真实纸面预览、松手单事务。选择框含视觉外扩但透明区域命中策略不倒退。测试多主体、洞、细枝、浅色/深色、旋转/缩放、同素材实例独立、缓存和导出。

## V31-06 横滑上下文工具栏（P0，V03/C12/A11）
固定 dock 高度；工具 44pt 以上命中区，横向滚动不缩成密集图标，不设 More/ellipsis 作为功能入口。选中状态切换时显示第一项；同一对象面板之间保留滚动位置；右缘自然露半个下一项暗示可滑。source thumbnail 仍固定于独立区域；键盘 Done 固定。Idle: Text/Photos/Stickers/Decor/Camera/Paper。Photo: Crop/Frame/Shape/Adjust/Replace/Arrange/Copy/Lock/Original/Move/Copy to day/Delete。Text: Edit/Font/Color/Style/Layout/Fit/Arrange/Copy/Lock/Move/Copy to day/Delete。Sticker: Outline/Effect/Flip/Copy/Arrange/Lock/Style copy/Style paste/Original/Calendar/Move/Copy to day/Delete。Decor: Style/Color/Stroke/Size/Arrange/Copy/Lock/Move/Copy to day/Delete。精准 transform 入口及旧菜单全部能力迁移后再删除旧入口。锁定态 Unlock 优先。统一二级 inspector，不再嵌套 More；同类动作放一个直接命名面板。验证所有旧动作可达、无横滑误点、屏幕宽度、源图/键盘、VoiceOver、失败提案。

## V31-07 原生可编辑装饰（P1，F04/F18/A08/A09/A14）
新增独立 decoration 对象，不写入图片库，不伪装 raster sticker，不自动成为日历代表贴纸；和照片/文字共享选择、变换、图层、撤销、存储、导出。首批 5 类：虚线矩形（宽/高/角圆度，线宽/间隔）；曲线（长度、端点、高度/弧度、线型）；圆/椭圆（独立宽高、等比可选）；邮戳（圆/椭圆印章，双圈、可选日期/短文，低饱和墨色，日期不自动改变）；经典五角星（宽高、实心/空心、线宽）。候选扩展线条/分隔线、胶带、下划线以后再评估。默认点一下入纸并选中，实际形状预览；直接手柄拉宽高/端点，独立线宽滑杆（不是拉长时拉粗）、颜色/透明度、solid/dash/dot（适用）。不强行填满纸面。可选持久字段、版本兼容与导入校验；旧页不变，未知新对象旧版本不保证能读取，须明确最低读取版本并防止无声覆盖。无媒体引用、计量/清理/分享/搜索均核对。读/编/封面/导出同一矢量路径。

## V31-08 自主体验改进（P1/P2，C10/C11/M11/V02/A12）
P1: 编辑工具打开最小滚动露出选中物件，不自动居中/重排；单击选中保持稳定，空白取消；对齐线只拖动时出现、选中装饰空白不吞下层点击；所有对象支持统一图层/复制/锁定/撤销；保存失败保留提案。默认样式克制、最近使用（仅新对象，不影响已存在对象）。P2 候选：多选和批量对齐、对称/等距分布、常用装饰收藏；先做对照 demo 证明收益，不纳入当前必交付范围。拒绝大而全、固定模板和过度动效。

## 新增验收台账（必须维护）
| ID | 软件测试/视觉证据 | 真机专属 | 状态 |
|---|---|---|---|
| V31-01 | 自由八点/稳定源映射/焦点缩放/取消、原图摘要、旋转/遮罩/读编导出/重启 | 多指/跟手 | P |
| V31-02 | 同素材六款对照、旧 frame 迁移、shape 兼容、导出 | 质感确认 | P |
| V31-03 | 首条/独立文字同框拖动、输入/选择/宽度/undo/草稿/键盘 | 输入触摸及移动 | P |
| V31-04 | 实际 UIFont 列表、glyph、缺失回退、色板、一次撤销、读编导出 | 字体显示/色板 | P |
| V31-05 | 真实 alpha 路径、线型/gap/width/色、缓存、透明孔及实例隔离 | 滑杆流畅 | P |
| V31-06 | 所有旧工具可达、横滑、四宽度、source/键盘、UI 测试 | 手感 | P |
| V31-07 | 每种装饰参数、尺寸独立、层级/存储/备份/undo/导出 | 手柄体验 | P |
| V31-08 | 选中/对齐/视口/命中/默认样式回归，P2 不算本轮完成项 | 操作质感 | P |

基线已有 8,205 portable geometry assertions（旧证据）；当前 HEAD push CI 47464708761 failure。没有本轮代码或测试执行证据。先做稳定直接操作/文字/工具栏，再做字体颜色/相框/描边/装饰，最后完整 UI/视觉/存储/核心取贴回归。仅真实 iOS 原生编译、测试与视觉证据满足后才进入 D 真机专属。禁止提前声称通过。

## 实施约束与设计冻结（用户确认 2026-12-05）
以 V31-01–08 的全部交互、视觉、参数和验证描述为交付合同；不允许以固定比例代替自由八点裁剪、以另一文字框代替原位编辑、以更多菜单代替横滑工具栏、以矩形假描边代替 alpha 路径、以位图代替原生参数化装饰。六个相框是候选视觉方向，必须同一真实照片对照并验证明显差异，旧相框兼容。英文 UI 与中文字体覆盖并存。实现前补齐涉及的对象模型/渲染/手势/存储迁移技术方案；每个变更关联 V31 ID 与既有主台账 ID。新增设计偏差需记录理由、对照原型与用户决定；普通缺陷自主修复。验收不能以新增按钮、静态 demo、仅几何测试代替原生 UI 和实际持久化/导出回归。V31-08 的 P2 候选非本轮必交付。原图连续取贴、source thumbnail、已有数据与相邻路径必须回归。


### Implementation slice 1 — V31-03/04/06/08
F04/F09/C09/C12/V03: persisted primary text uses shared paper-object interaction when not typing; dashed text selection and input border; stable tap selection. Horizontal dock uses fixed-width tools, fixed Done/source, direct low-frequency actions replacing More in V3 dock; existing precision path preserved; UI test routes adapted. Optional device PostScript font field, common resolver and metrics, searchable device list with Chinese glyph check/recent; old fonts and archives preserved. Color picker still existing, decoration not yet added. Native tests and visual checks NOT executed; first-note typing/gesture, accessibility/keyboard, old UI tests, font fallback, scrolling behavior remain open. V31-01/02/05/07 not implemented in this slice. V31-08 partial selection change only.


### Implementation slice 2 — V31-01/02 (F08/A05/A06/A14)
Separate transient screen crop window and normalized source crop; eight handles (side handles suppressed when too small), fixed source surface, pan/pinch changes source not frame, grid during active crop, source-safe clamping; cancel/apply retain existing transaction. Added Vintage/Film/Tape styles with shared renderer and legacy frame values. Film/Polaroid rectangular compatibility, six main choices. Actual native visuals, small/extreme crop handle hit targets, pinch centroid, original source digest, export, old archive regression remain open. No native test execution in this slice.


### Implementation slice 3 — V31-05/07/08 (F04/F05/F18/A04/A09/A14)
Instance outline pattern/gap/color/width fields, Vision contour extraction from padded alpha dilation (no rectangle fallback), shared renderer and cache. Vector decoration type with five presets, independent width/height/stroke/pattern/color, corner/bend/stamp/fill/opacity controls, direct corner resizing, shared render/read/cover/export and no media references; calendar/timeline excludes decoration. Backups v3 accepted by new reader, old v1/v2 still read; old clients cannot read new object/frame enums and must not overwrite their unreadable manifest. Text transform preserves explicit moved coordinates. Added native storage/roundtrip and portable geometry assertions; not executed in this slice. Remaining: native compile, full UI/gesture/visual regression, actual contour quality/performance/hole tests, curve endpoint manipulation and small-handle ergonomics, true device color live preview, full viewport and existing-path parity. All rows P, not PASS.


### Implementation refinement and measured geometry evidence — V31-01–08
Text input draws dashed boundary at final shared logical frame and includes edge-only drag that commits current text before moving. Corner/width/crop gestures own scroll and have interruption cleanup. Custom color stages one proposal, native picker and exact HEX, Apply once/Cancel discards, shared recent palette. Curated device-confirmed Chinese font tiles plus complete searchable list. Old-style backups keep v2/MOMENTS3 if no V31-specific fields; new data uses v3/MOMENTS4 to reject unsupported import in older clients. Contour cache bounded. **Actual executed geometry test:** 9,117 assertions PASS, exact geometry blob 38bc23424ca4c02b4b35b538a24517611eabff50 and check script d18d9bc954fd9adf75dcb410557969c76dcb6c12 copied and Git hash verified, compiled via Swift CLI Linux. Source CI run 47468795171 failed before steps (job 145512055715 steps null); no native compilation or UI visual acceptance. All rows remain P. Remaining: native run and visual/device gates, crop tiny/extreme ergonomics, contour gap/hole/performance, full viewport and curve endpoint handling.


### Implementation refinement — stable crop and vector endpoint controls
Freeze paper extent using the original object during crop, fit the current crop to a stable square editing area, add endpoint-specific curve handles that preserve the opposite endpoint and retain independent width/height/stroke, compact font inspector to a single horizontally scrolling row plus All fonts. Added and executed 130 additional portable assertions: total 9,247 PASS (Swift CLI Linux); expected geometry blob 1edf3052d71b3d41aab75a328e089924b6700970, script 32b6be626844efd09184e58900b98fae1defb8b8. Native validation remains blocked; CI run 47469570013 failed. Visual quality and native UI gesture results still unverified, all V31 rows P.
