# Moments 编辑器内容与交互重构 — ED-20261211 r2

状态：设计评审稿，用户授权开展调研及设计，尚未批准此修订的新增实现范围。既有批准缺陷仍按当前批次修复。基线 integration/ios-v1 @ 6fe0e3a5e878e69aee7ac9ca091204a3139951b6，PR #9 未合并；本文件在 main 协调层，不改变候选产品树。迁移门禁完成后从唯一产品分支实施。不重复建立功能分支。

## r2 竞品功能对齐、入口重组与保全矩阵（本节优先于 r1 冲突处，待评审）
用户明确要求：不是只围绕反馈增加功能；从成熟产品现有入口及操作习惯出发，补齐重要且低成本的缺口，强化手帐独有高频能力，所有已设计能力可迁入口但不可丢失。仍是设计授权，非实现批准。
### 竞品可核实结论
- 美图秀秀移动官方[拼图](https://www.meituxiuxiu.com/zh-Hans/academy/puzzle)（2025-07-29）：首页拼图→相册→海报/基础/拼接/自由；单图点选尺寸、滤镜、调色、替换，长按排序。借鉴先确定构图再编辑单个元素，保留固定纸面、Layout 唯一入口，不复刻独立拼图模式。
- 移动官方[贴纸](https://www.meituxiuxiu.com/zh-Hans/academy/stickers)（2025-08-08）：底部贴纸→分类→选中编辑；[文字](https://www.meituxiuxiu.com/zh-Hans/academy/word)（2025-08-05）：样式/字体/素材/文案，字距行距、描边阴影、背景透明度/圆角/边距、收藏字体；[涂鸦](https://www.meituxiuxiu.com/zh-Hans/academy/brush)（2025-08-08）：绘制、长按选中编辑。借鉴入口语义、分组和连续效果预览。
- 美图电脑端[形状蒙版](https://pc.meitu.com/pchelp/collage/xingzhuangpintu20221125)、[圆角](https://pc.meitu.com/pchelp/photoedit/yuanjiaotupian20221122)支持形状裁剪；仅佐证功能范式，不宣称手机版入口相同。
- 轻颜[App Store](https://apps.apple.com/cn/app/id1375390276)、[历史产品说明及更新](https://apptopia.com/ios/app/1375390276/about)、[历史操作图文](https://jingyan.baidu.com/article/4853e1e5ca8edd5908f72646.html)：风格、滤镜、强度、收藏风格与原相机调节。借鉴先选好看预设→实时强度→微调→复用；不做美颜、妆容或社区。当前版本具体工具栏未真机验证，历史资料不可当最新 UI。
- [Zinnia 1.48 官方](https://support.pixiteapps.com/hc/en-us/articles/53980873119507-Zinnia-1-48)：按对象显示工具、最近工具及 More，点背景改色。借鉴上下文与纸面素材，不复制视觉。
### 入口重组（ED01/11）
固定页面级 dock：Content / Layout / Style / Art（拟新增直接入口，Art 同一服务非另一流程）；Share、Undo/Redo 保持稳定可达（位置拟顶部，避免重复），多选/Arrange 可从选择状态或 More 进入。Style 内 Paper/背景为唯一设置，点击纸面背景可作为指向同一面板的快捷方式；不恢复 r4 已移除 Look/Style All 或独立 Template。Content 保留默认 Stickers 多选；Photos 已有真实入口 PersonalRoot 524，Camera 526、Text 528、Decor 531；将 Camera 收入 Photos 首屏快捷（全局+仍直开相机），补 Motion，选照片明确原图/取贴。当前有而非缺失，改的是入口、路径和可用性。
上下文一级工具顺序（小屏横滑，More 保证不隐藏已有功能）：
- Sticker：Art / Outline / Adjust(Effect) / Arrange / More。More 保留 Flip、Copy、Lock、Precision、Rotate、Copy/Paste style、Calendar、Original、Move、Copy day、Delete、Select；高频取贴/原图返回仍直接可达。
- Photo / Dynamic Photo：Crop / Shape / Filter / Frame / Adjust / More；More/Arrange 提供 Replace、Size、Flip/Rotate、Opacity、Shadow、Copy、Lock、跨页、Original、Delete。Motion 额外播放/暂停；图像内部裁切与框变换独立。
- Text：Edit / Font / Style / Color / Align / More；保留字号、Bold/Italic/Underline、Highlight/Background、Fit、字行距及设备字体搜索。新增建议见 ED13。
- Decor：Style / Color / Size / Stroke / More；仅适用对象显示控件，保留矢量色、组件参数、填充/描边、线型/间距、圆角、弯曲。
- Multi：Style / Art / Arrange（新增批量对齐/分布建议）/ More；All/选中范围明确，锁定不改变，已有批量操作继续。
### 对比矩阵与补齐候选（新增 ED13–15 待批准）
| 能力 | 现状源码/历史验收 | 取舍与可观察验收 |
|---|---|---|
| 拼图/自由编排 | Layout 已有候选、密度、留白、重叠与固定页 | 强化 Layout，保留7套原模板视觉资产、六种排版中已批准仍保留的能力，旧模板模式按 r4 不复活；混合 photo/sticker 布局不丢对象、不改变锁定；检查当前实际支持类型 |
| 贴纸与艺术 | Outline/Effect/Flip/Art/批量/收藏/原图已存在 | 核心：Art 一步可达（无选中直接全页贴纸选择）；保留现有画风、独立调色、原图恢复、批量、缓存；不另加同义滤镜工具 |
| 裁剪与形状 | Crop/Shape/Frame/Replace 已存在，真机故障 | ED03–05/10 修复增强，保留所有 shape/frame、裁剪及替换能力 |
| ED13 照片基础调色 | Inspector 457–475 仅亮度、饱和、四个亮度/饱和预设、Opacity/Shadow | 建议低成本新增对比度、色温（Core Image 等现有管线评估）、独立 Filter 强度和原图对比、Reset；照片/动照同 recipe（实时动态成本单独验证），选择预设+强度实时可见，保存/撤销/导出一致；不要重复添加已有亮度和饱和；不做美颜、AI 特效 |
| ED14 文字样式复用 | Font 有 Title/Body/Caption/Handwritten 与设备字体；Style 有高亮/背景、粗斜下划线；Layout 有对齐、字行距 | 把既有预设放到 Text 首屏并可预览；新增最近/收藏字体、日期/星期简短文案组件，建议文字描边/阴影及背景圆角/边距（需评估 read/edit/export 一致成本，不能承诺低成本）；保持原地编辑和字号层级，点击预设后可再调、可撤销 |
| ED15 通用构图效率 | 已有 Arrange 层级、锁、复制删除、吸附设计、复制贴纸样式与跨页 | 优先复用：More 分类一致，补混合多选对齐（左右/居中/上下）、等距分布、统一宽/高（锁定对象排除），明确精确尺寸及批量可用范围；位置变化可一次撤销；已有吸附不得当新功能重复开发 |
| 背景/风格 | PageStyle 分类及 PaperBackgroundAsset、现有 Art/批量 Style | 单一 Style/Paper，近期颜色/已有样式预览，保留原有动态背景，建议在现有分类内支持最近/收藏 recipe；不恢复 r4 已移除的整页 Look/Style All，整页跨类别主题如要新增另审批 |
| 素材/手绘 | VectorKit、基础形状、手描主体、装饰组件 | ED09 优先现有原创矢量；笔刷自由绘画虽竞品有，当前不列入首批低成本（新增渲染/编辑/导出复杂度），不混淆自定义 mask |
| 马赛克/人像/消除/AI/长图视频剪辑 | 非手帐核心 | 不新增；已有能力不得删除，不影响隐私/本地存储 |
### 三维与旧能力保护增补
ED13：Photo→Filter 预设→强度→Adjust→Reset/对比→返回重入/导出；ED14：Content→Text 预设/直接输入→Font 收藏或 Style→继续编辑→重入；ED15：多选→Arrange→对齐/分布→一次提交→Undo；所有支持对象、批量同一能力、静态预览/导出/本地持久化共享，不新增平行编辑器。明确所有新功能为提议，成本须结合实际渲染与存储审计复核。
保全门禁：开发前以 MASTER-ACCEPTANCE 最新有效 F/C/M/V 项、MF-20261210-01 r4 及当前代码生成逐功能 old path→new path→回归用例表；冲突以最新已批准规范为准，绝不恢复有意退休的模式。特别检查收藏分类/搜索/滑动多选/批量/原图/分享/跨页、Art V5/V6 原图恢复及配方、Layout 密度留白/重叠/锁定/素材、全部原照片形状/相框/替换/裁切、文字设备字体/颜色/高亮/对齐/字行距、Decor 组件/矢量/描边、图层锁定/复制/删除/撤销/日历代表贴纸/跨页、动态背景、导出与近场共享、相机与连续取贴/日历与页间动效。当前只完成关键入口源码和文档抽查，不宣称完整旧功能逐项保全验证已通过。
体验验收目标（设计目标而非测量）：Content/Layout/Art 从无选中态一次点击可达；Photos 从 Content 两次点击打开相册；已选照片一键 Crop/Shape/Filter；所有普通属性即时预览、一次手势一次撤销，工具切换不改变画布焦点；专业低频工具从 More 最多再两次点击。以真机任务步数和完整回归检验。

## r1 基础需求（保留，以上 r2 修订优先）

## 目标与竞品证据
美图秀秀为主编辑交互对标，Zinnia 为手帐内容与素材对标。轻颜仅补充参考，不再以 Canva 为首要参照。
- [美图秀秀官方拼图](https://www.meituxiuxiu.com/zh-Hans/academy/puzzle)：普通图、视频、Live 混排，自由拼图与图片移动缩放。借鉴直接操作、分类与构图能力；不照搬美容、社交、AI 功能。
- [美图秀秀官方贴纸](https://www.meituxiuxiu.com/zh-Hans/academy/stickers)：贴纸分类与选中后调整。借鉴预览、上下文属性与素材组织；不复制图标或专有素材。
- [Zinnia App Store](https://apps.apple.com/us/app/planner-journal-zinnia/id1485310935)：日历、卡片、相框、素材分类、裁剪、锁定、层级及撤销。[官方照片教程](https://support.pixiteapps.com/hc/en-us/articles/32296596364051-Import-Photos)：照片插入与再次裁切、相框适配。借鉴手帐素材语义；不照搬订阅或完整绘画软件。
- [Apple Live Photo](https://developer.apple.com/documentation/avfoundation/capturing-and-saving-live-photos)：静态图与配对视频；[HIG](https://developer.apple.com/design/human-interface-guidelines/live-photos)：可识别动态媒体。优先复用原生本地媒体。
证据限制：已读公开官方资料与关键源码，未在实体手机逐项录屏对比竞品；下文精确工具栏、手势及默认值为 Moments 拟定设计而非声称竞品完全一致。开发前补齐关键路径录屏或可核实操作演示，不能以截图替代手势验证。

## 基线审计
- DynamicStickerFeasibility.swift 仅离线探针，临时抽样最多12帧、主体框匹配；明确无生产动态贴纸。不能要求用户从不存在的入口体验。需明确区分真实动态取贴与静态贴纸动画预设。
- PaperBackgroundAsset.swift 已提供静态+可选 movie 的内容寻址、Live Photo 配对导入、静态回退、受限播放器及本地资源验证；复用而不重复建立视频存储。
- PersonalRoot.swift 约 4240–4408、4410–4537：照片已有 Crop、Frame、Shape、Adjust、Replace，Crop 有 pan+Magnify 与 Cancel/Done；非 Original 隐藏自由裁剪框控点。实际 shape 内手势不可用须按用户反馈复现，不能因源码存在关闭。
- EditorV3Inspector.swift 约 425–440、582：shape 点选直接 change；矩形专属边框冲突会要求换白边。PersonalRoot.swift 约 4160–4249、4845–4899：commitEditorStyle 捕获 store.update 等错误后仅设置 proposal/failed，Retry/Discard 出现，关闭与 dock 被 pending 阻断。确认保存失败状态存在；本次错误及按钮无响应的真实根因尚未复现。应记录错误类型，检查尺寸越界、过期对象、触摸遮挡及失败恢复；不得用吞错掩盖。
- PersonalStore.swift 约 100–220：PersonalLayer 有 crop、photoAspect、photoShape、scale、decoration，logicalAspect 依赖裁剪比例，方形强制 1:1；外框与内部取景耦合。EditorV3Inspector.swift 528：普通装饰已有独立宽高，kit artwork 只有 Scale。优先统一既有模型，非全量重写。
- MF-20261210-01 r4 既有固定3:4纸张、Content 默认多选、Layout 单入口、Paper 单一来源、普通属性实时保存、动效及持久化不得回退。其未验收项仍由原批次维护。
- 基线 push runs: TestFlight 48676520298 conclusion success（仅 run 证据，未读上传与 ASC 资格，不声称可安装）；iOS 48676520333 cancelled。此专项不触发 CI/发布、不抢占租约。

## 1. 功能点（纵向）
| ID | 需求与方案 | 可观察验收 |
|---|---|---|
| ED01 | 编辑结构：无选择时 Content、Layout、Paper/现有 Style、Share；背景仍在 Paper 中唯一设置，不另建重复入口。Content 一级 Stickers / Photos / Motion / Text / Decor（Shape 归 Decor）；默认 Stickers 多选保留，类别切换不暗中丢弃选择；工具显示随元素类型改变，常用在前，其余横滑或 More。保留现有英文/中文本地化。 | 五类均可达；不选元素时可添加；空白清选择；旧布局、艺术贴纸和分享不回退。 |
| ED02 | 静态 Photos：Content→Photos→相册（可选相机），支持一张/多张，明确 Original photo / Extract sticker 两种使用方式，不自动抠图。原图默认直接放入，单选时可先选 Shape 或入页后再改；批量直接布局后再编辑。静态入口选到 Live 时明确使用静态关键帧或切 Motion，不静默丢失运动。照片转贴复用现有主体提取及收藏规则。 | 原图/抠贴两条独立路径；取消不产生对象；多图、空页、有内容页均可添加；替换保持 ID、层级及外框。 |
| ED03 | Photo Shape：Original、圆/椭圆、矩形、圆角矩形、星、邮票、花等复用已有 mask；提供自定义闭合路径（指尖绘制、撤销节点/重画、闭合预览，非法/自交路径明确提示）；路径以归一化坐标保存，原图不销毁。普通形状即时预览并保存，允许进入 Adjust crop；不把选 shape 当异步生成。边框不兼容显示明确替换预览/取消。 | 预置及自定义轮廓在编辑、阅读、封面、静态导出一致；恢复 Original 保留原图；取消自定义无变化；更换形状不丢图。 |
| ED04 | 框内取景：独立外框尺寸/位置/旋转与内部 crop/pan/zoom。选照片→Crop 或 Shape 面板内 Adjust crop；双击照片作为快捷入口（拟定）；裁切状态下外框固定，单指平移内部图、双指按焦点缩放，框外可看淡化原图；Reset、取消、✓完成始终可用，完成一次事务。默认 cover，限制不露空白，旋转对象使用逆变换计算。外框宽高改变时重算 cover 并保留主体中心。 | 星/花/邮票/圆角/原图均可内部拖移缩放；框不移动；旋转后方向正确；取消、保存重入、撤销、导出像素一致。 |
| ED05 | Shape 保存故障：定位真实 store 错误及按钮命中，普通形状无需 Apply；特殊裁切/自定义使用 Cancel/Done。失败时保留已保存基线、明确错误、Retry 重新验证与提交、Discard/叉恢复基线并可退出；不得全局锁死编辑器，失败期间不宣称保存成功；尺寸不合法先预览、可调整或提示，不静默移动/缩小。 | 正常 shape 可即时保存并关闭；模拟非法尺寸/磁盘失败/对象已删时 Retry/Discard 真实有效，取消后其他工具可用，无数据丢失。 |
| ED06 | Dynamic Sticker：Motion→Dynamic Sticker，先明确真实主体随时间运动（本期需求），区分可选静态贴纸浮动动画（非本期必做）。选 Live Photo，主体选择、时间段预览、本地连续分割/跟踪、透明帧稳定坐标与尺度、生成成功后入页/按现有规则入收藏。失败可重试、换主体、明确选择静态结果或取消；不得把当前抽样探针直接包装为成品。 | 宠物/手/物品连续运动；无背景残留、明显闪烁、跳位或裁切；失败有可操作恢复，离线可用，退出与删除安全。 |
| ED07 | Dynamic Photo：Motion→Dynamic Photo→Live Photo（首版优先）。普通静态图可选择静态；不把短视频/GIF 支持当成已批准，列为后续可选扩展。复用配对 still/movie 及本地导入，保留原始媒体，静态封面先出，再无跳变播放；静音默认。与普通 photo 一样支持 Shape、Frame、Crop、比例、布局、层级、替换。 | 动态照片在星/花/邮票等形状内播放，裁剪及缩放一致，暂停/恢复无黑屏，重入和备份恢复有效；不支持的媒体明确说明。 |
| ED08 | 背景：Paper/Style 中现有纯色、纹理、静态背景及 Live 动态背景统一保留，选择背景与选前景独立。动态播放策略与前景统一，静态封面始终可用。 | 背景更换不改变前景 crop/位置；原有动态背景行为与静态导出正常。 |
| ED09 | 文字与装饰库：Text 保留原位编辑和已有字体；Decor 分类 Basic shapes / Frames & paper / Calendar & labels / Hand-drawn / Everyday icons。第一批新增极简日历（按页日期，手动改月份可选）、耳机、手绘花、蝴蝶结、线条、经典小图标、邮票和票据框；复用 Object Atlas/VectorKit 已有素材，增补原创/合规本地矢量。区分照片 mask 与独立装饰、可着色与固有色、日期组件与普通 SVG，不重复入口。 | 指定素材可找到并添加；日期正确、无低清像素；编辑/导出样式一致；不破坏原有素材及已用 ID。 |
| ED10 | 独立宽高比：选中照片/装饰→Size 或侧边控点，默认锁定自然比例；四角等比，解锁后边中点分别改变宽/高，支持 Width/Height、常用比例及 Reset；圆、星默认自然比例，明确可变椭圆/拉伸轮廓。照片改框不拉伸源图，装饰可明确选择拉伸（对文字型日历保持字形，重排容器；矢量图标默认比例锁）。禁止无意变形；纸张仍固定3:4。 | 宽变高不变、高变宽不变、等比/自由切换、复位、旋转后操作、边界限制、撤销及重入均通过；日历文字不被压扁。 |
| ED11 | 统一手势与事务：普通态单指拖对象、双指操作画布；明确裁剪态双指属于内部图；拖控点归对象；触摸命中明确，锁定对象不改变；工具面板稳定高度、切换连续、实时预览，普通滑杆一次连续操作一次撤销。触摸优先级与无障碍标签统一；尊重 Reduce Motion。 | 手势切换不误选、不跳动、不丢操作；锁定、撤销、重做、返回和键盘状态回归。 |
| ED12 | 媒体一致性与性能：共用本地内容寻址、预览 tier、引用计数/归档、封面和导出渲染；动态可见才播放、离屏/后台/低电量/Reduce Motion 停止；有界并发与解码缓存；静态 JPG/PNG/PDF 保留静态关键帧，明确提示，不冒充动态导出；动态导出格式及近场分享动态兼容需专项批准，备份保留原始资源及 recipe。 | 多动态前景+动态背景不崩溃、不无限解码；静态导出构图相同；备份恢复、删除、重复引用安全；无网络依赖。 |

## 2. 用户路径（端到端）
- ED01/02/09：进入手帐即编辑→Content 分类→相册/素材/文本→添加预览→放置、自动排版或继续添加→返回同一页。拒绝权限、取消选图、空分类、重复导入均有自然退路。添加不绕回每日取贴；全局 + 相机保持不变。
- ED03/04/05：选照片→Shape 横向预览→点选即生效→Adjust crop（或双击）→框内单指拖、双指缩放→✓提交；×撤销本次裁切。选择自定义→绘制→预览→完成；失败显示原因与恢复，不出现不可退出的重试。重新进入同一页取景不变。
- ED06/07：Content→Motion，两个明确卡片 Dynamic Sticker / Dynamic Photo，选 Live Photo。前者选择主体与预览生成，后者直接预览配对视频并放置。进度可取消，失败恢复原选择，不生成孤儿文件；已保存后可播放/暂停、裁剪或删除；退出到列表仅封面静态，返回恢复。没有 Live 照片时明确引导从系统相机拍摄或选择静态，不虚构动态。
- ED08：Paper→选现有背景或导入→返回编辑器；播放失败用原封面并提示；原有前景不受影响。
- ED10/11：选中对象→Size/控点→比例锁/宽高→边界提示→松手保存，Undo 返回操作前；空白取消选中；双指在普通态缩放纸面且不改变选中对象。返回时结束编辑事务，不重复提交。
- ED12：保存→退出→重进→阅读/分享/备份恢复。静态导出提示静态封面；资源缺失时显示占位和恢复途径，不删除其他对象。所有路径均以真实 UI 与状态持久化验收，不仅验证源码存在。

## 3. 产品统一性（横向）
| 范围 | 统一约束 |
|---|---|
| ED01/02/09 | Content 仅管理前景新增，Paper 管背景；Layout 仍是唯一排版入口，编辑工具随选择改变。沿用已有文字、取贴、收藏、VectorKit、固定纸比例和中英 icon。 |
| ED03/04/05/10 | 同一 photo/motion photo 使用共享 mask、框和内容变换；几何 shape 与 kit 装饰共享尺寸控件，按 capability 隐藏不适用选项；普通属性提交与裁切草稿分开，错误可退出。 |
| ED06/07/08/12 | 动态媒体不是另一套编辑器。可选 motion 资源/recipe 附着现有对象，播放器生命周期、缓存、still fallback 和 archive 引用共用；背景不混进图层选中，动态主体仍是 sticker，动态照片仍是 photo。 |
| ED11 | 所有页面共享选择、坐标、命中、锁定、边界、变换、undo transaction；不新增平行编辑器；贴纸库、日历、笔记本列表原有滑动缩放不被修改。 |

## 技术与非目标
先审计现有 PersonalLayer/PersonalStore/EditorV3Geometry/PaperObjectEditor/JournalExport/PersonalArchive/WorkPackageCodec/PaperBackgroundAsset/VectorKit，优先增加兼容可选字段与统一 geometry/capabilities，不引入收费 SDK、不重写存储。框坐标与内部 normalized crop 独立，所有 renderer 消费同一模型；媒体导入原子提交，失败清理临时文件，删除仅移除引用，不能破坏共享媒体。动态主体需实测跟踪质量、帧稳定、耗时与磁盘峰值；不达标不得宣称完成。具体帧率/尺寸/并发上限由真实设备基准确定；旧 10s、40MB 约束仅为现有背景实现参考，不擅自扩大。无云服务、无正式外部发布、无新增纸比例、无全量迁移、不复制竞品素材、不将静态动画冒充真实动态取贴。GIF/普通视频导入、动态导出、动画贴纸预设及更多素材包为明确非首批承诺。

## 原始诉求反查与验收
逐点映射（非私密概述）：
1 美图秀秀主竞品/手帐对标→调研、ED01/09；
2 动态背景已可体验→ED08；3 动态贴纸不可发现/体验→ED06；
4 Add Content 照片入口→ED01/02；5 现有照片经星/邮票/花/方/圆/圆角切片→ED03；6 自定义形状→ED03；
7 背景选择→ED08；8 Sticker 与 Photos 分流→ED01/02；9 静动态照片及动态新入口→ED07；
10 Shape 内缩放/移动→ED04；11 无 Apply/关闭异常→ED05；12 Retry/Discard 无响应→ED05；
13 静态照片或静态贴纸可选→ED02；14 文字与形状→ED09；15 极简日历→ED09；16 耳机→ED09；17 手绘/经典素材→ED09；18 独立宽高比→ED10。
18/18 原始要点映射（设计覆盖，不是实现）。横向新增保护 ED11/12；三维设计均覆盖 12/12 ID，尚无真机验证。下一步以 12 个独立验收 ID 为基础拆分子用例，先补竞品关键交互证据与当前失败复现，明确实际产品 SHA/版本，开发后分别记录源码、自动化、自测、真机、CI、TestFlight 证据，不用通过率替代失败项。批准修订后，现有 PR #9 迁移完成再整批实施新范围；原有批准缺陷可先修，不等待本稿。发布邮件必须给 Dynamic Sticker/Photo 与 Crop 可直接操作路径，不要求用户猜入口。
