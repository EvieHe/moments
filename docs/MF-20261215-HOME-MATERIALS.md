# MF-20261215-HOME-MATERIALS r1 — 首页视觉、材质与动效
状态：待用户确认的设计稿，不代表已实现。产品基线 integration/ios-v1 @ 40cc1914b805bfa5f69de19de58b207e62917f4d；原始基准为用户附件 Moments-Materials(1).html（CSS/JS，非生产数据）。开工重读最新 HEAD、AGENTS.md、runbook、相关 notebooks-v1 验收及在途修改。仅 integration/ios-v1 开发发布。本文同时是需求、技术方案、验收矩阵；不增加串行门禁。

## 原则与冲突裁决
视觉与动画以 HTML 为准，业务/入口/手势/数据以现有 App 为准；本需求不改编辑器、日历模板、日期键、纸面比例、收藏或取贴流程。HTML 硬编码日期/6页/循环假贴纸、模拟导入、程序生成风景及粒子均不进入产品。首页设置接入现有 Settings > Appearance，不增首页独立入口；每本封面接入现有本级操作，长按仅在不与原拖放冲突时提供快捷入口。保留既有搜索/设置/导入/收藏/新建/展开等全部路径及手势。首页、日历目标选择器需分开处理展示参数，不影响 capture target hit regions。动效、材质、视觉、边界与业务同为本批必交付项，不准转 TODO。

## 功能、路径、技术与验收（H01–H12）
| ID | 用户体验与范围 | 原生实现及验收 |
|---|---|---|
| H01 | 首页布局：全屏环境，月标题、周与日、每日贴纸、双列手帐、已有底栏。空白层次不堆卡片 | PersonalRoot.calendar(target:false) 抽取展示组件；以可用宽 W 归一：日历边距4.5%W，header 17%W，月数字14%W，cell 12.6%W，间距横0.8%W/纵1%W，rail 30%W，shelf 顶5.1%W/边5.8%W，书架间距横4.7%W/纵6.6%W，封面3:4；安全区/字号/小屏适配，底栏复用原路由。Didone demo @font@ 为占位，优先核查已有授权字体/系统衬线。 |
| H02 | 真实4/5/6行日历、今日、选择、日期标记与横滑 | calendarCells 当前固定42；首页按 ceil((preceding+days)/7) 行，保留 PersonalDay、homeCalendarDailyMark、CalendarHorizontalPan、历史和未来日期规则；4/5/6行平滑高度过渡400ms，手势取消复原，不改 target 网格行为。 |
| H03 | 背景先呈现，日历/贴纸/书架层次进入；不在普通回页时重复播放 | HTML 同起点不同持续时间530/680/700ms（不是硬编码顺序延时），日历 Y8→0、贴纸 scale .94→1、书架 Y20→0；背景640ms交叉淡入；曲线 .2,.76,.22,1。只在真实首页初次展示/合法背景切换时触发，恢复现场无闪烁。 |
| H04 | 纵滑背景视差、日历后退、贴纸轻移、书架轻俯仰 | u=clamp(y/300,0,1)，按 W/403 缩放距离；背景Y=-20u scale=1+.06u，日历Y=30u Z=-55u X旋转5u° opacity=1-.68u，rail Y=6u，书架7°及最多4.2%缩小。标题根据实际背景对比度调色；底栏向下滑隐藏/向上恢复（保护既有入口及拖放）。单一滚动进度，不重建根视图，不更改 hit testing。 |
| H05 | 每日贴纸：中心清晰、两侧缩小淡出、平台轻接触阴影，真实记录；空日有原新增路径，跨日跳过无记录 | 复用 DailyHomeRibbon / DailyRibbonGeometry / DailyRibbonPlayback / pinch anchor；HTML step=.232W，scale=clamp(1-.275a,.28,1)，opacity=clamp(1-.37a-.038a²)，Y=6a（a为距中心步数）；选日代表贴纸飞入430ms，其他450ms，吸附350ms；不用 modulo 循环复制或叠放，保留已有 density/pinch/日边缘手势和收藏、拖动、动态素材预算。连续位置插值，取消/快速反向无跳帧。 |
| H06 | 手帐封面：真实书脊、纸页厚度、烫印标题、照片/框景/素色，独立书名与真实页数 | notebookCoverArt 抽取复用 BookCoverSurface；沿用旧自动内容封面作为未设置旧本的兼容选项；预设林间/素笺/酒红/深海/苔绿/照片、纯色、5材质；统一首页/预览/开合渲染，保留空本、日记及非3:4内页。 |
| H07 | 点封面从原位置放大打开；关闭回原本位置 | 复用 HomeNotebookCoverFrames、NotebookCoverOpening、homeNotebookFlight、原滚动恢复；740ms 单进度，位置/尺寸阶段0..0.77 smoothstep，封面旋转阶段.29.. .92 目标-148°，内页.37..1出现；封面背面隐藏，弧线高度18、轻转2°，背景遮罩同步，封面/内页真实比例独立。中断/空本/滚出屏/恢复均有原路径，无重复层。 |
| H08 | 立体翻阅、侧页点按只居中、中心点按阅读、阅读横滑，上滑回翻阅，返回原书架，阅读点按编辑、编辑完成回阅读 | 复用 NotebookBrowseGeometry、NotebookPagerMotion、NotebookStickerSpring、NotebookPlaybackContinuity、已有 reader/edit 路由；HTML 翻阅宽.698W（高上限约.72H），阅读宽.946W；侧页最大Y角51°、缩小8.5%、Z退94，位置公式按 draw()；snap440ms、zoom360ms；保留内页真实比例、长页/原编辑手势。贴纸由滚速驱动阻尼并在停止时归零，照片文字背景固定，非重播式弹跳；真实页数、上次页位置、空本和末页边界。 |
| H09 | Settings > Appearance > 首页外观，景色/照片/纯色、12色、自定义颜色/HEX、柔焦0–100、无框/柔格/细线、环境与视差开关 | 复用 settingsView/现有颜色与材质控件；原 Theme/默认纸张保留不混淆。纯色/照片互切保留上次配置，即时预览，关闭即生效，无多余确认；系统 Reduce Motion 优先，关闭后动画状态清理。 |
| H10 | 首页及各本封面均可自选5种质感与强度、互不影响、重启持久 | 色板 F5F1E7/E5D7C0/E4C8C3/CBDDE3/C9D8CC/D5D0DE/A05843/723943/624B42/33564F/314760/343536；无纹/细纹纸/粗纹纸/磨砂/亚麻；复用现有 journalMaterial 或统一预缓存纹理；HTML 混合系数 0/.00295/.00225/.0021/.0054 作为视觉基准。PersonalStore 加可选外观字段；封面按 NotebookRef 稳定 ID（含 diary），媒体走现有资源事务，引用、备份恢复、清理、归档、旧数据解码覆盖。预览连续更新、持久写入合并且最终值可靠，不在每帧写盘。 |
| H11 | 至少12套真实高清自然风景；照片/纯色可用，至少6套优先微动态（目标） | 清透海浪/平静海面、松雾/清冷森林、雪山/雪原、晚霞/暮色、云海/云层、月夜/星空。选真实来源非生成，竖构图、上部留白、低饱和；逐资产记录原链接、作者、授权/核验日期、文件哈希、裁剪/调色、动静态配对。Pexels/Unsplash 许可不等于无条件再分发：仅 App 内场景、不可作为独立素材下载/售卖，公开仓库不得放可直接取用的受限原片；有疑义换明确许可资产或获授权。未核验不得发布。AVQueuePlayer+AVPlayerLooper 静音循环，静态 poster、本地缓存/离线，首页不可见、低电量、Reduce Motion 时停止或回退，单播放器。禁止程序化景色/假粒子。 |
| H12 | 完整视觉/交互/业务交付，不增加不必要路径 | 比较真实同尺寸 HTML/native 截图与录屏，记录静态/关键帧/快速滑动及手势中断、弱设备性能；旧导入/跨本拖放/收藏/编辑/设置/备份/多页/动态贴纸回归。实现/自测/符合度各自分子分母，实际证据对应 SHA；UI细节缺口先修，不作为后续优化。 |

## 原生边界与执行
既有源文件 PersonalRoot.swift（calendar、calendarCells、notebookCoverArt、settingsView、enterBook/closeNotebook、reader/edit）、DailyHomeRibbon.swift、NotebookBrowseMotion.swift、NotebookIdentity.swift、PersonalStore.swift；共享 JournalMotion、现有 material/asset renderer。建议新展示层文件 HomeAppearance、HomeMotion、BookCoverSurface、HomeBackgroundRenderer（名称可按现有架构调整），不平行重写 PersonalRoot/Store。视觉和真实业务使用同一状态机，home→opening→browse→reading→editing→reading→browse→closing→home；中断清理临时 overlay 和隐藏状态；所有模型稳定 ID。避免 per-frame store 发布、磁盘 I/O、图片解码或根视图更新。动态背景与贴纸解码分别预算，profiling 目标60fps，支持设备尽力120Hz；记录实际测试设备及 p95 帧时间/内存/启动差异，不能以 CI 绿证明视觉。

开发顺序：公共 token+外观存储与资产、首页布局及日历+贴纸、封面+开合+翻阅/阅读、全面对照/回归。可独立并行但同批验收；不逐功能等 CI。冻结前核并发 diff 与最新 HEAD，所有 H01–H12 体验细节实现后全量 native CI + 按 runbook 由当前交付 owner 触发同源个人 TestFlight；本次涉及 root/持久化/路由，按严格诊断门禁，不外部分发、不重复发同源包。输出精确源码、run、版本、Apple 可装状态、视觉证据、授权清单、每项路径/步骤/调性影响；模拟器/真机验证独立，不把未执行记通过。

本稿仍未采购或逐条核验12套资源、未完成字体授权核查、未执行代码/CI/真机。默认沿用现有用户外观、封面和原纸张设置，新安装默认建议米白细纹纸48%（HTML 初始值）；实景由用户选择。需在开发前确认无与在途专项冲突。原始 HTML 仍以对话附件为准；本文记录可复现参数，不替代原始文件。
