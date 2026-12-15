# 首页材质与动效逐项验收 — 2026-12-15

基准：用户上传的 Moments-Materials(1).html，设计与 CSS/JS 原始参数优先；已有 Moments 业务和真实用户数据优先于样例占位数据。实现分支 feat/home-materials-motion；本记录代码基线 8a1494c57008b11c85c65369477d13959b53e473。

状态定义：接入 = 已写入真实原生路径，未通过 Xcode/真机；部分 = 已有实现且存在明确缺口；未完成 = 不可交付。禁止把接入或数学测试通过等同于视觉验收。所有下列缺口仍是本专项交付范围。

| ID | 用户操作 | HTML 依据 | 原生代码/适配 | 状态 |
|---|---|---|---|---|
| M01 | 首次进入首页 | 日历530ms y8、贴纸680ms scale .94、书架700ms y20，同起点，cubic .2,.76,.22,1 | HomeLayerEntrance；每次根视图会话一次 | 接入；需验证延迟挂载首帧 |
| M02 | 首页上下滚动 | u=clamp(y/300)，背景 -20/scale1.06，日历+30/rotateX5/alpha .32，rail+6 | HomeScrollMotion、HomeAppearanceSurface；日历 Z 深度使用原生等效缩放 | 部分；需真实屏幕对齐、背景上下边缘裁切 |
| M03 | 手帐封面进入视区 | 单封面角度7°、scale1-.042f | HomeShelfPerspective，真实 viewport 几何 | 接入；需校验命中区域和飞行起点 |
| M04 | 上下滑底栏隐藏与恢复 | y>64 下滑隐藏，y<32 或上滑显示 | HomeDirectionalDock 方向采样；隐藏禁命中 | 接入；需确认无跳动 |
| M05 | 月份切换 | 400ms 高度/位移/透明度 | calendarCells 4/5/6行；月切换状态，创作目标日历保留原交互 | 接入；需校验所有月份与快速反向拖拽 |
| M06 | 点日期 | 日期代表贴纸430ms飞行，其他450ms入场 | HomeDailySelectionFlight、真实源/目标几何，代表贴纸锚点；缺少其余贴纸协调450ms轨道 | 部分；需防闪、检查未挂载的目标 |
| M07 | 每日贴纸拖动/松开 | 0.232W stride，距离缩放、淡出、下沉，350ms吸附 | DailyHomeRibbon 原生惯性、连续景深、平台阴影；保留双指密度和真实有限边界，不复制/循环假贴纸；边缘淡出有适配 | 部分；普通原生吸附时间非固定350ms |
| M08 | 每日贴纸跨日期 | 样例循环，真实业务按有内容日期 | 原有边界新向外手势、350ms跨日及交接，日期不越今天 | 接入；需回归空日/首末日/反向接管 |
| M09 | 点击手帐本 | flight 740ms，e=smooth(f/.77)，turn=smooth((f-.29)/.63)，-148°，y-18，roll-2°，亮度1-.35turn | HomeVisualGeometry / NotebookCoverOpening，真实封面和真实内页，无WebView | 接入；需真机逐帧比对 |
| M10 | 打开时背景与底栏 | reader alpha smooth(f/.45)，22px柔焦，#0e1d2a69；dock 1-e，chrome smooth((f-.37)/.63) | NotebookEnvironmentTransition、NotebookFlightChrome、NotebookFlightDock，保留实际首页 | 接入；需验证安全区、视频背景交接和返回位置 |
| M11 | 手帐横向翻阅 | 69.8%页宽、49.3%侧间距，51°、Z=-94light、scale1-.085light、light*.79 | NotebookBrowseGeometry、NotebookPagerArtwork；真实异比例页保留几何和防遮挡最小间距；Z 用透视比例近似 | 部分；原生自由手势吸附时间、邻页完整动态光照仍需视觉校准 |
| M12 | 翻动时贴纸惯性 | loose x/y/rotation 随速度衰减 | 保留 NotebookStickerSpring 和实时 NotebookStickerMotion，仅贴纸运动，正文与照片固定 | 接入；原稿速度单位与原生弹簧不同，需实测停稳与幅度 |
| M13 | 点侧页 | snap440ms | scrollTo center，0.44s曲线 | 接入；需验证 side hit-test |
| M14 | 点中心页进入阅读 | zoom360ms，侧页展开，阅读页宽94.6% | JournalCoverFlight 360ms；保留真实纸面比与现有读态；邻页过渡仍需精确轨迹对齐 | 部分 |
| M15 | 阅读态横滑 | snap440ms | readerTurnSettling 440ms；真实页面数据 | 接入；需真机校准 |
| M16 | 阅读态上滑返回 | 交互缩回，取消回弹 | NotebookReaderCollapse原有手势接管；原稿阈值与真实纵向/横向区分有适配 | 接入；需验证中断、取消、编辑返回 |
| M17 | 关闭手帐 | 740ms flight 逆向，恢复原位 | 保留首页与源框，逆向共用相位 | 接入；需验证滚动和少量/空白手帐 |
| M18 | 长按封面、设置 | 490ms长按，340ms面板、滑下关闭 | 490ms长按和原生 sheet，既有设置页 Appearance；每本独立 | 部分；系统sheet时序和拖拽阈值未精确复刻 |
| M19 | 调整背景、颜色、柔焦、日历、封面 | 原稿实时预览、纯色/照片/材质、HEX、强度 | HomeAppearance、NotebookCoverAppearance、现有材质渲染器、原生 PhotosPicker、300ms合并落盘；现有媒体和备份引用 | 接入；需持久化与迁移回归；原稿材质强度视觉校准 |
| M20 | 选择实景自然背景 | 用户明确禁止程序化景色；至少12套真实高清，优先自然微动态 | 当前照片背景路径已接入；候选来源见 SCENERY-SOURCES.md；尚无内置高清素材、视频、资源校验或成品选择器 | 未完成 |

业务回归必须覆盖：搜索、设置、创作、现有日历周月年/日期路由、日贴双指、贴纸点入与跨日、书架所有入口、空白本、新建、同日多页、读态点编辑、编辑完成回阅读、侧页居中、动态贴纸、导入导出与备份、老数据升级、前后台/低内存、减少动态与减少透明度。没有业务路径通过 Xcode UI test 或真机证据，不能关闭对应验收项。

本轮已实跑：Linux Swift 编译 HomeVisualGeometry.swift（git blob 7731424a3dc378e7cc1350da05327bbdbfcfd484 与远端一致），28种日历排列、4种宽度各741个时间采样、相位端点，共14,854项断言通过。新增 XCTest 已提交，未执行。容器无 Xcode/iOS SDK；git 网络解析失败，不能完整检出。未启动 iOS CI、未发 TestFlight、未合并 integration/ios-v1。待交付门禁为原生编译、全部测试、逐操作录屏对照、素材完成与真实许可清单、主分支合并、TestFlight。