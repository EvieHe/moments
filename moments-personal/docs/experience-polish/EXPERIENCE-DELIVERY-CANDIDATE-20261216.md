# 原始录屏体验专项 · 集中交付候选（2026-12-16）
核对 EXPERIENCE-VIDEO-REGRESSION-20261216.md、EXPERIENCE-VISIBLE-FIXES-20261216.md 及后续实际代码。候选产品源码 8e18de0ab022d6e6a99d751e65bc4da25325ca24，integration/ios-v1 仍为 9c79e8a0f1c8748b127c01be7c7ab7a85711c217。此文档及 portable runner 不改变产品运行逻辑。不是原生通过或可安装声明。

## 交付范围与状态
原 20 个 ID，V05 按用户决定暂缓；其余 19 个均有针对性源代码，未将“有代码”当成完整通过。保留 S0–S2。已实际实现的功能及此前缺口的补齐：
| ID | 产品代码与可感知结果 | 状态/验证边界 |
|---|---|---|
| D01–D03 | 最新贴纸居中、首尾可居中、日期直达、成功提取与页面同事务记录 | 源码实现；布局独立数值通过，真实回归待执行 |
| E01–E02 | 选图按钮不裁切；固定模板框拖捏取景，普通照片/应用后自由布局不变 | 源码实现；原生测试待执行 |
| E03–E05 | 同一实时几何驱动控点；左上裁剪角直接拖动/点击进入；自由角、等比缩放及裁剪模式边/角吸附并在真正达到目标时轻触反馈；固定对角、不新增操作；正在拖的窄边控点不因阈值卸载 | 46450df、8e18de0，独立几何与吸附检查通过；真实触摸所有权、撤销、模板/轮廓及导出需原生回归 |
| C01 | 防止过期/非法裁剪样本进入保存；激活的侧边控点保持挂载；c97aba5 对超大虚拟源改用可见区域 Canvas，保留源坐标、掩模与原有调色顺序，普通尺寸保留原渲染 | 已修复明确的稳定性风险，原闪退栈未知，不能声称原缺陷根因已确认；Canvas 像素/颜色/边界必须实机对照 |
| B01–B02 | 转场目标仅接受真实居中页，反向从当前展示状态开始，飞行与纸卡共用纸边；固定页终态4pt圆角 | 18c740b + 前轮；尚未验证连续开合、快速取消、纸张端点 |
| B03 | 自由照片物理惯性；901f71f 独立播放元数据与帧缓存，跨页/缓存淘汰保留时间；速率变更保留有效帧、不同身份不复用；邻页还未接近时不提前消耗入场效果 | 纯逻辑独立执行通过；真实视频/动态贴纸/系统动效、暂停、Reduce Motion、切页相位需原生确认 |
| B04 | S0–S2 性能架构成果保留，本轮不再扩大重构；极端裁剪有界，播放时钟更新与帧缓存分离 | 真机 AB/hitch/首响应/峰值内存未执行，不给假提升比例 |
| B05、X01 | 首页、每日详情、编辑器纸外空间主题承接；三处额外 sheet 背景忽略安全区，保持实际内容安全区 | 全屏截图/滑动/键盘/分享等回归未执行 |
| V01–V04 | 共享 Dynamic Type 标题层级，封面名称外置；分类玻璃按钮按压反馈与底部导航一致，选图样式统一；More 在常用工具之后 | 代码实现；真机小屏/大字/深色主题、全功能可达和玻璃质感待验证 |
| V05 | 保持用户暂缓的右下快捷项 | 不擅改 |

## 本轮真实执行（Linux Swift 6.2.1）
- 新生产 NotebookPlaybackPhaseState.swift，git hash-object 核对仓库 blob 6664bb4f9ec50319c74bd7ad6fc01145773610a9：22,438 项断言 PASS。覆盖 50 页×20层、样本隔离、非有限值、2,048 条 metadata 上限、持续淘汰/重置。重放：bash moments-personal/scripts/verify-playback-phase-portable.sh。
- 当前 EditorV3Geometry 的 rotatedVector、directCornerCrop、cropRenderRegion、oversizedCropSource 与 PhotoCrop.valid 独立提取：9,798 个组合、76,634 项断言 PASS。保持相反角及 source mapping，普通/极端虚拟源、有界 viewport。不是完整 iOS 渲染测试。
- PaperAlignment 的 constrainedCorner/freeCorner/match 等生产方法独立提取（Linux Foundation 替换 CoreGraphics import）：160,719 项断言 PASS。约束向量、准确命中、双轴自由吸附、进入/退出迟滞。非真实 haptic 验证。
- 前轮生产 JournalDecodeTicket 与 JournalPageEditLog 文件 SHA 未改变（2400b0d185904220f50d1f7e495edd2eab6c74aa、84885198e6524a421c5534a55223094c1101aa84），重新执行分别 5,500 和 6,009 断言 PASS；布局独立重放 25,280 断言/560 组 PASS。
- 新原生回归 testDirectCornerKeepsOppositeCornerAtAllAngles、testVirtualCropSurfaceUsesVisibleViewportAndPreservesCoordinateMapping、testNotebookPlaybackContinuityKeepsEpochAcrossFrameBudgetAndPressure、testNotebookPhaseMetadataIsBoundedAndRecentlyUsedSurvives；增强 testV3PhotoShapeInspectorAndOnPaperCrop，真实手势正反拖动8次且纸面宽度不变/进程在前台；前轮 D01–D03、E02、More、导航与稠密性能用例保留。原生 XCTest/UI 尚未执行。独立测试没有证明 Canvas 的实际画质、真实触摸事件和 crash 路径。

## 三维及交付门禁
实现：19/19 有针对性代码或风险治理，不能等同于完整需求实现，C01、B04 等仍未闭环。实际独立专项自测 6/6 通过，原生验收 0/19；V05 不计入当轮完成率。产品符合需真实运行、截图和性能证据，不虚报百分比。没有新增必选步骤、页面或解释文案；D02 减少一次导航，E04 免先进入裁剪模式。交互细节决定：裁剪 Canvas 仅大虚拟尺寸触发（2048pt/面积阈值），播放元数据限2,048条，缓存图片原32MB/64对象预算不变；玻璃 UI 保持减弱透明度、目标拖放/抽屉场景的实色回退。独立代码变更不代表真机验收通过。
当前 GitHub Actions 查询专项分支没有 run。已有 workflow_dispatch，但 connector 没有调用该操作；push allowlist 不含本专项分支，PR 仅针对 feat/moments-personal。环境 Linux，无 Xcode/Simulator/真机，不更改 workflow、不创建绕行分支，不绕过 R1 的原生合并门禁或 Dot 交付 ownership。TestFlight workflow 仅 integration/ios-v1 的正式请求触发；本轮未合主线、未提交发布请求、未上传。实际交付需要精确候选原生编译、UI 和 Release 安全门禁，复测 C01 原始 winter wish 录屏路径；同源通过后由既有交付负责人合入产品分支并提交 strict diagnostic TestFlight，继续全量及设备 B0 对照。已知不通过不发。不得让用户将本台账当作已可安装版本。

## 最终收尾审查
在 19af64e 的并发文档与脚本检查点上保留全部成果，增补 PersonalRoot.swift（blob c7636a55bfe0fd535ef81b64d22397da18e81d95）：框内 pan 不得提交活动裁剪边/角的手势，resize end 必须匹配活动 handle；等比角点缩放采用终止样本，过滤非有限位移与存储失败期间的写入；快捷裁剪吸附对齐真实相框外缘（含纸边），不是内部照片像素；手帐初始异步 settle 不覆盖已经反向的 flight，打开过程中使用已有有界优先级预取中心及邻页。未增加新入口或步骤。上述收尾仅静态审查，未在 iOS 执行。当前文档首段的 8e18de0 为上次产品基线，本提交为新的冻结候选；原生测试需针对新 HEAD，不沿用旧源码结果。此前 3 组本地独立测试在本轮重新执行通过（phase 22438、geometry 76634、alignment 160719），phase 生产文件 blob 重新核对一致。真实裁剪闪退根因及设备视觉/性能仍不得提前关闭。


## 用户优先级修订 · 2026-12-16
- 分类/Tab 共性：标准有限选项沿用系统 Picker(.segmented)，不模拟玻璃；自定义底栏（保留创作加号）和可滚动分类（保留缩略图、滚动及捕获命中）使用共享 MomentGlassSelectionGroup / Indicator，在 iOS 26 使用 GlassEffectContainer + glassEffectID 的原生选中形变；减少透明度、旧系统、拖放目标及抽屉保持现有实色或匹配几何回退。每个挂载组独立 namespace，不能跨抽屉串选中态；不将动作按钮改为选择器，不增加交互步骤。来源 Apple Applying Liquid Glass to custom views / Adopting Liquid Glass。
- 自动封面：复用真实保存媒体与 NotebookBindingSurface，改为稳定的柔和色板、单个视觉主角、更多留白、克制边线；无媒体时使用已有文字或空白纸材。自定义/照片封面保持原样；书名及页数仍在封面外，沿用现有同一封面飞行入口。无新资源下载、持久化字段或默认数据迁移。视觉质量需截图与真机验收。
- 裁剪 P0：异步取消回滚绑定当次 crop generation 和 inspector session，避免旧手势清掉新手势/新裁剪会话；不改变裁剪坐标、源像素、热区或保存事务。C01 原始崩溃栈仍未知，不宣称已复现修复。
- D03 每日记录既有修复保留，剩余语义缺口按用户决定不阻塞本轮；其他功能和已批准路径不降级。
- 本次源码审查及精确差异核对，原生编译、玻璃动效、封面审美、裁剪真实触摸均须新 HEAD 验证；不以旧 CI 证据合并。未新增用户必选步骤或文案。

补充：StudioCatalogTabs 的有限分类直接改为系统 segmented Picker；EditorInkTabs 是通用的可滚动二级工具切换（重按可重播），复用公共玻璃指示器，保留 44pt 热区、原选择回调、滚动居中与无障碍。一级 StudioBookmarks 是打开/关闭抽屉或执行创作的工具入口，暂保留纸面书签设计，不误用选择器覆盖动作语义。未将选项/命令/拖放目标机械归一。


## 2026-12-16 · 用户反馈：对比度与轻薄卡片统一
- 底栏和贴纸分类及共用二级选项：前景统一深色墨色 #242927，不再由浅主题 accent/43% opacity 控制；玻璃只作用于背板，局部浅底、原生 regular glass、原始贴纸颜色及透明度不变。保留选中图标形态/字重和系统选中反馈，减少透明度有实色回退。
- 首页手帐封面不再模拟厚书脊、叠纸和深投影，改为薄的连续圆角卡片、柔和接触阴影；默认封面白色浅色调和真实主体。自定义照片、材质、用户页面内容、导出和编辑坐标完全独立。
- 首页/翻页/固定比例查看/飞行共享 HomeVisualGeometry.cardCornerRadius：按显示宽度 12.5%，上限30pt，小卡不超过半宽；阅读放大根据端点圆角连续插值，旧无限长纸页保持原有阅读边界，避免裁掉内容。统一连续曲率、弱化侧页明暗。首页开合改为浅12度卡片浮起+连续淡入，不再148度硬翻书，保留可逆进度、源身份、纸面/贴纸播放与真实几何。原有20度邻页透视不变。
- 原生视觉、深色底图/预设主题、选中与未选中截图、转场首末帧及反向操作须在新 HEAD 真机回归。新增几何验收覆盖半径边界、转场全程可见性；既有测试的51度/0.915过时值同步为代码原有20度/0.87，不降低回归范围。


## 2026-12-16 · Material Lab B（用户确认）
- 视觉基线：用户确认 Moments-Notebook-Material-Lab.html 的 B 轻薄实体手帐，以及打开后的原生圆角内页卡片。替代上一轮纯卡片封面设计。
- 封面：共享 NotebookBindingSurface 恢复中性灰白背板、2–4pt 薄页边、极轻 3–12pt 书脊渐变；仍用连续大圆角和软阴影，无厚叠纸、旧褐色、拟真纹理。封面、用户自定义照片、材质及首页源/飞行动效共用此组件。书名仍在封面外，不照搬 Demo 的样例文字。
- 开合：共享进度保持可逆，仅前封面围绕书脊轻微弯转，峰值25°，两端为0°，背板不跟着硬翻；保留真实目标几何、已有播放/手势所有权和取消逻辑。内页延续已经落地的原生大圆角、单层浅阴影及原生连续滚动，进一步柔化阴影；不复制 HTML 的渲染机制或素材。
- 纯几何回归补充薄边尺寸、圆角与连续性约束。邻页透视旧测试 -51° 修正为本分支既有 -20°（未改变邻页滚动几何）。待精确 HEAD 原生编译和真机视觉回归；不得将上一版本 Device SDK 结果用于新源码验收。
