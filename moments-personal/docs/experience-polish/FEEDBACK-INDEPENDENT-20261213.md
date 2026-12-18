# 历史反馈独立修复 — 2026-12-13

## 范围与协作
负责人明确允许临时独立修复分支；唯一发布分支仍为 integration/ios-v1。起点 0d5f63b3e52958bf86c22eda8b68b484a04cdf98；源码候选 e081c382fe7bcdc48b77d12d3954bfaf4d8ce5d2。字体输入/橡皮擦和排版/导入专项由其他 Agent 负责，不重新实现、不覆盖其成果。本分支不请求 TestFlight、不调整 workflow、不取消集成 CI。Shared PersonalRoot/PersonalStore/PaperBoardGeometry/PaperObjectEditor/测试需对最新集成 HEAD 三方合并，仅迁移本专项语义。

## 实际改动及验收（候选，非已关闭）
| ID | 实际修复 | 验收与限制 |
|---|---|---|
| G01/F21-01 | 自由单对象移动、旋转、缩放、双指变换允许跨纸面；可选 authoredPaperOverflow 独立于布局几何；有限局部坐标包络；生成布局保持严格新几何判断；页面菜单纸外素材进入既有图层，选中对象可移至纸面中央，原始资源/角度/缩放不变 | EditorR6Tests 新增自由与严格几何、越界非法值、撤销/重做、冷启/备份恢复测试；均未执行 iOS 原生。需真机确认部分越界不回弹、完全出纸可找回、选择控点、裁剪/样式/多选/阅读与导出 |
| G02/F21-02 | 移除单对象旋转的整框 containment 阻塞；保留现有纸面 artwork 最终 clip 及独立 selection chrome；JournalMediaTests 新增非正方透明贴纸中央旋转、跨边及返回中心的导出像素回归 | 原误裁唯一根因未证实；实际编辑/阅读/动态贴纸各入口及导出像素未验，不能标修复完成 |
| M04 | 新增视觉素材库仅展示批准 supplemental artwork；独立保留原生 Shapes/Components 功能（原可编辑标签、tracker 非纯视觉资源），旧纯视觉资源不在搜索/收藏/最近/类别新增入口；原 catalog 仍解析历史作品/模板。删除冗余 kind filters，更新原 UI 入口测试不删核心断言 | DecorationSupplementTests 新增旧视觉素材不可新增、旧作品仍可解析测试；更新组件及新素材 UI 用例，均未运行；最终视觉素材清单需核真实库 |
| H05/H06 | 首页 daily ribbon 不重复显示时间地点；常驻 Open/New journal 移到既有更多菜单，保留手帐可发现路径及跨日辅助动作；原真实滑动五张回归改为验证无常驻文字按钮；封面最后一排按实际素材数居中 | 保留跨日起手边缘规则；首页固定3:4封面已经存在。需真实 UI、VoiceOver、长日期和小屏检查 |
| M01/B03 | Live 视频转换按显示面积量化 240/360/540/720 px，活动页不恢复前三项限制；动态贴纸避免重复静帧处理、修正静帧回退缓存 key | 新增显示像素预算测试；Linux Swift 提取数学函数的5个边界用例实际通过（非 iOS XCTest）。仍需 >=5/10 项混合媒体真实设备 trace、Live 背景黄屏与前后台资源释放 |
| M02/M03 | 标准 Cascade 前30项至少20ms 间隔、后续软压缩；入场 delay 变为可取消 sleep 再动画；触发 ID 包含效果/顺序/减弱动态，切页/重播取消旧任务 | Linux Swift 提取公式实测三档速度30项最小间隔约20ms、999项<1s；扩展 JournalMotionTests 未执行；需要真机30素材录屏及快速翻页 |
 
## 尚未关闭的其他反馈
G03 动态重选、G04/G05 四角/取景位置、G06 黄红图标；B01/B02 背景取景/手势所有权；H01-H04 每日收藏同构、默认样式、批量描边、滑选/缩放、真实抵达动效；H07 同日多页删除；I06 艺术无限加载（与其他导入 Agent 协作边界）；M01/M03 性能/翻页真实验收。既有实现不得视为已通过；应复用而非重复改写。B04 编辑/阅读 chrome 和 L/T/I 其余按对应 Agent 需求文档集成；不要把这一分支当全量反馈闭环。

## 测试与合并约定
当前运行环境 Linux Swift，无 Xcode/iOS SDK；git ls-remote DNS 无法解析 github.com，使用 GitHub connector 条件 blob 更新。没有执行 Xcode 编译、XCTest、XCUITest、真机性能或发布。原生门禁必须在合入最新集成候选后运行；未通过不得宣称可交付。比较起点与分支检查实际变更、保留并发 Agent 的最新实现；共享函数使用语义合并，不整文件覆盖。先保证 Release 冷启与编辑冒烟，再原用例/像素/持久化/多媒体压力及完整回归，最终只在唯一发布分支发包。


## 第二轮逐项需求核对（源码候选 7a7938a；原生 CI 候选 07c5857）
范围依据 MF-20261211-03 r6 F21/F29/F30/F31/F32/F33、MF-20261212-REPAIR-HANDOFF、M04 r3 与 21:04 反馈。后续分支以本文件记录为准。下表是全部40设计条目逐项分流/源码核对，不等同原始全部邮件销账；排版导入和文字专属交互明确委派给并行 Agent，不能用本分支替他们验收。

| ID | 源码核对 / 本轮措施 | 关闭前证据 |
|---|---|---|
| G01 | authoredPaperOverflow、PaperPairGeometry、PersonalStore；自由越界、保存及纸外恢复 | EditorR6Tests 自由/严格、Undo、cold/backup；真机 |
| G02 | 6578bf6 固定 artwork frame 后统一纸面 clip；去旋转 containment；像素回归已写 | 实际中央误裁根因仍未复现；JournalMediaTests/真机录屏 |
| G03 | 6578bf6 稳定独立 hit surface，动态帧不承担事件；原 media long press 仍有 | 动态重选、长按、取消真机 |
| G04 | 6578bf6 照片左上 crop/右上 rotate/左下 more/右下 resize；小物外移；贴纸保留左上 resize；非文字 | 旧 testMediaCornerActionsOpenForPhotoAndSticker 测底栏，须追加新角可达性、手感、对角固定 |
| G05 | 6578bf6 crop commit 使用 expected baseline，允许已裁边照片继续取景；对角裁剪保持未动边，pan 不改 at | 旋转后 crop/回读/Undo、原图 |
| G06 | 既有纯 SwiftUI placementMenu + confirmationDialog，本轮重新接四角且移出 grade | 黄红占位尚需设备真实复验；不能宣称根因已消失 |
| L01 | 并行排版 Agent，模板首次选择/退出状态 | 由该 Agent 核对 F21-03 |
| L02 | 并行排版 Agent，工具保持/删重复位置大小外边距 | 对应 F16-04/06 |
| L03 | 并行排版 Agent，配方与比例 | 1–12 配方及小屏 |
| L04 | 并行排版 Agent，行列间距 | 真实极值及整体尺寸 |
| L05 | 并行排版 Agent，retained/offPaper | 4→1→4、backup |
| L06 | 并行排版 Agent，容量 | 日历真实日期及提示 |
| L07 | 并行排版 Agent，槽位 | 混合媒体顺序、换位、空槽 |
| L08 | PageElementStyle 已有共享默认/局部覆盖；不改布局/文字专项 | 全局/单/多选继承组合尚未原生验证 |
| I01 | 并行导入 Agent，轻进度/部分失败/重试 | 对应 F16-01/02 |
| I02 | 并行导入 Agent，原生相册滑选 | 真机相册 |
| I03 | JournalCaptureCamera、newPageImport 路由由导入 Agent 协作；不更改其入口 | 各入口切相机/图库 |
| I04 | JournalCaptureCamera 现有串行 session、前摄镜像、90° portrait、缩放/曝光/Live、取消代次 | 不重写相机；真机前摄、Live、方向及权限仍开放 |
| I05 | PaperRasterMovieGeometry 方向共用、动态缓存修复；JournalMediaTests 有旋转/镜像 | 真实 Live 与动态导出方向 |
| I06 | efd2c2a/fee25dd/934c504 三个 Art 预览入口 25s 无进度恢复及 epoch 防迟到、原图回退异步中等缩略图；既有保存取消/原子事务保留 | 超时是 UI 恢复、非证明 native worker 能即时停止；保存及重试真机 |
| I07 | 并行导入 Agent，四来源及意图 | 最新 F16-08 |
| B01 | PaperBackgroundImportFlow 首次取景确认；paperFramingOverlay 重取景即时保存；7a7938a 拒绝非有限参数 | 静态/Live、取消、撤销、重开与导出 |
| B02 | a2f8f3b 普通 media 双指 viewport、迟到单指不提交；既有 crop/bg 专属 probe 互斥；文字/显式组独立契约保留 | testPhysicalPaperPinchOnPhotoChangesViewportNotObject；真实迟到第二指 |
| B03 | PaperBackgroundSurface 真实 raster pixels，底层静帧 fallback | 黄屏、调色、前后台实机 |
| B04 | 编辑器工作台 chrome 由并行排版 Agent 负责 F16-07 | 对比阅读/编辑录屏 |
| T01 | 并行文字 Agent，旧入口移除 | 文字 D01 |
| T02 | 并行文字 Agent，输入与变换 | 文字 D03 |
| T03 | 并行文字 Agent，字体预设 | 精确字体许可/视觉 |
| T04 | 并行文字 Agent，蒙版和采色 | 文字专项原生/设备 |
| H01 | DailyCollectionBrowser 和 libraryGrid 已共用 SharedStickerGrid + StickerGridArtwork；独立业务 ID/adapter | 原生双指/缩放/选中、两入口真机一致性 |
| H02 | CollectionStickerArtwork 共用 edge 2.2/shadow/backdrop AppStorage；BatchStickerOutlineSheet 日常及收藏共用入口 | Settings、恢复继承、真实批量描边 |
| H03 | StickerSweepSelection horizontal-first、第二指取消、SharedStickerGrid TouchGate | existing UI sweep/pinch；重复20次实机 |
| H04 | 已有 dailyFlight 实际 sourceBounds、目标几何、匹配 UUID、目标不充分可见时平滑降级；不重复建设 | 真实相册→取贴→列表过渡录屏，不仅源代码 |
| H05 | DailyHomeRibbon native pan 起手边缘判定、同日全量 LazyHStack、中心强调，首页菜单减法 | 0/3/5/30条、跨日停顿、选择及入口发现 |
| H06 | notebookCoverTile 固定 3:4 及最后一行居中；常驻 Open journal 隐藏进更多菜单 | 封面空/1/3/4、长标题、小屏与真机 |
| H07 | appendBookPage/deletePage/restorePage、PageRef 自定义 UUID，既有 testNightBatchIndependentDiaryPagesAndSoftDelete 和 testCustomBooksShareEditorStoreAndKeepDailyDateIndexSeparate | 同日多页真实入口、删除恢复、归属检查 |
| M01 | JournalPlaybackBudget active reading/notebookPager 全部 eligible；按显示大小视频转换；后台/非活动回退 | >5/10 混合真机 trace、低内存及播放时序 |
| M02 | Cascade 30项可辨间隔、可取消延时；pageRevealControls 效果、速度、图层顺序且重复点击重播 | JournalMotionTests + 真机30张/重播 |
| M03 | reader turn 与 reveal 分离、旧延时可取消；现有 testReaderPageTurnsReturnToExactPageAndCancelShortDrag | 真实快翻/反向/Reduce Motion |
| M04 | 仅新视觉素材可新增，Shapes/Components 保留编辑工具；旧引用可解析 | DecorationSupplementTests/组件 UI；真实资源审美 |

明确仍需继续修复/验证而非关闭：G02 独立内部裁切、G06/B03 黄红占位、G04 控点与 UI 自动化补强、H04 动效真实录屏、I06 保存任务的真实长耗时与取消、M01 真机资源预算。以上交付标准不降级；不发布或合并未经门禁候选。

### CI 证据
临时仅在本独立分支增加现有 CI workflow push filter，触发完整 native 验证 [Run 49120303661](https://github.com/EvieHe/moments/actions/runs/49120303661)，冻结 07c5857b06eed2d332799df3d677117e64d2f758；产品树为 7a7938acec3eb761c155b16216df406baa518c1d。Linux job 151099847742 实际 success，195 Swift 文件语法检查；便携式 capture 3944 assertions、batch/density 2672350 assertions、1600 brush cases、9251/20683 assertions、142 supplemental PNG 检查、艺术 40 边界及5种 HD render；原生完整计划 413 unit/89 UI，不是已跑通过的计数。当前 Mac Native build 151099848322 和 iPhoneOS arm64 Release build 151099848082 在途，尚无原生 XCTest 或启动结果。集成 latest-only job 被跳过，未取消集成 CI。验证后恢复临时 workflow 分支 filter，不把其合入集成。 


## 第三轮：继续关闭体验与资源管理缺口
源码检查点 42412e76bb5004828fddbe087cf68710dc247372；不触碰文字输入/橡皮擦及排版导入的专项逻辑。
- G01：越界作品复制保留用户几何，不以强制 fit 失败；返回纸面和原图保留不变。
- G02/M03：旧 Coastal reveal 局部 mask 在动画完成后仍留在渲染树，改为可插值的临时 mask，完成即解除；原有纸面最终裁切不变。该项属于识别并修复的具体风险点，尚无证据证明是用户反馈的唯一旋转误裁根因。
- G04：选中媒体控点从小型/旋转对象自身 frame 移入独立纸面 overlay，以屏幕点定位，44pt 命中目标，最小中心间隔 88pt；保留四角语义、旋转吸附、对角缩放及底栏等效入口。被中断的媒体变换清理未提交草稿。WorkspaceGeometryTests 新增不同角度下最小距离与中心对称；现有媒体控点 UI 回归增加实际 AX 节点断言，保留原底栏复制/删除断言。
- I06：三种 Art 入口的 previewTask 显式取消，watchdog 无进度后取消 worker（不再仅隐藏 spinner）；保存阶段 60s 无进度请求取消，批量每完成一项重置计时，保留既有原子保存及取消检查；退出取消所有相关任务。系统原生不可中断调用仍须等待其返回才能保证资源释放，不宣称绝对无阻塞。
- H04：DailyFlight 增加会话 epoch，旧日期/旧操作取消不能清除新动画；最多12个前景飞行候选，仅有效真实可见目标做落位，缺失目标原位渐隐，拒绝非有限/超出原图范围的 source geometry。回归补正常/非法源矩形、精确 fit。
- M01：阅读页面统一活动播放负载，分档 24/20/15/12fps 采样（不超过素材原始 fps），不改变播放资格与实际时间轴；原有按显示像素预算与离屏释放保留。新单测覆盖小/大页及低帧率素材。真机实际内存及流畅度仍未证实。
- M02：整页入场 rank 预计算一次，保留原图层 zIndex，旧 reading 兼容排序与新 layer order 共用实现；新增排序映射断言。

### 上一轮原生证据与限制
Run 49120303661 的 Linux、Native build (once)（TEST BUILD SUCCEEDED）、Device SDK build (unsigned arm64) 三个 job 均 success。原生 UI/单测运行及 Release cold-start smoke 被 CI job 条件跳过，不能把 build-for-testing 算作测试通过。该结果仅对应 07c5857，不覆盖第三轮新提交。需要独立候选显式触发完整测试 job（处理上游 skipped 对隐式 success() 的影响）；只在独立分支临时修改 workflow，保留集成分支最新优先机制，触发后恢复，不发布、不合并。

剩余验收项：上述新源码原生编译、XCTest/XCUITest 真实结果、旋转像素对比、黄色禁止占位/Live 背景设备复现、真机5/10/30项动态 trace、取贴/控点/翻页录屏及完整需求体验核对。原40条矩阵的其他 Agent 项仍需其对应验收。本分支不能替代最终集成候选测试。


## 第四轮：真实渲染与过渡细节修复
产品源码冻结 846482a339955b646a42e7d16222c0f546378df7。
- G02/M03：StudioSample 在非 Coastal 动画和 Coastal 落定后不再保留无意义的矩形 mask；静态画布在 reveal 前明确媒体局部 frame，最终纸面 clip 仍独立。JournalMediaTests 扩展 0/37/90/143°、普通/Coastal、静态/已落定动态输出的像素比较。该修复有实际代码路径依据，但用户报告的真实编辑器误裁仍需设备复现证明。
- M02：JournalRevealEpoch 仅新到达或不同重播 UUID 启动新入场；同一 replay 期间 rank/recipe 重算、临时 immediate 不重新播；单测覆盖重入及连续重播。
- H04：取贴落到网格实际 artwork inset，而非整个 tile；飞行到达后 140ms 与原生列表样式交接，epoch 保护取消；保留无真实目标的降级路径。新增 artworkFrame 回归。
- I06：详情和收藏的风格样片在选中配方渲染、保存期间暂停，避免低优先级渲染与主任务竞争；保留第三轮 watchdog 和任务取消。
- 原生门禁：上一轮 07c5857 Mac iPhoneOS 和模拟器测试包编译成功；XCTest/启动冒烟未执行。独立候选临时显式排除上游 skipped 的隐式 success gate，并触发 [49122914447](https://github.com/EvieHe/moments/actions/runs/49122914447)（2bb226bab81e7975881b7fea2fbb7f8eacb1bab2）。截至查询 pending；尚无本轮编译/单测/UI结果。已在 0cadc68 恢复共享 workflow，产品源码不变。不得以该 run 的创建替代实际测试通过。
- 尚未闭环：直接样式改变媒体几何与批量样式在纸边的统一 marker 契约需进一步核对；原始黄色/Live 背景和旋转缺陷、取贴衔接和动态帧率仍需实际设备证据；并行 Agent 所属需求需在集成版核对，不在本分支宣称通过。

## 第五轮：纸边样式、照片取景及动态背景
- **G01/L08**：现有素材的单选保存、批量改框或改形状、恢复继承均按同一个规则重算越界标记。照片无需移回纸内即可保存，缩回纸内清除标记。纸面限制实际命中区域，页外控点仍由独立选择层提供。锁定、画布生成排版、草稿过期保护继续走原约定。
- **G04/G05/G06**：自由照片双击进入固定外框取景，左上角进入裁边；裁一次之后仍可继续操作裁边控点。只打开关闭、被系统取消的手势不提交变更。补测真实左下菜单、左上裁边、双击取景及关闭前后框的位置和大小。
- **B03/M01**：Live 背景封面与视频帧使用同一取景视口，无法解码时保留取景后的封面。播放按实际纸面像素选择转换尺寸；阅读时完全在纸外的固定纸面对象不启动解码，按可见素材数量分配采样速率。影片索引在同一清单版本内复用，增加首帧与会话生命周期的本地 Instruments 标记。
- **验收边界**：在 iPhone 上复验原始旋转误裁、左下角黄色红标、Live 背景切换／调色／释放时的闪屏，并以 5、10、30 个混合动态素材记录帧率、内存与停止后的资源释放。对应原生测试用例随代码提交，真机证据仍待获取。分支继续独立于字体输入与排版导入。
- 产品代码提交 `109ad51ff78e9751f6c4a8a0edf00e6cb4015a0e`。同源原生候选 `3fa441ee00d9c3154f5ef46553bccf7379e5df1d` 触发 [Run 49124677299](https://github.com/EvieHe/moments/actions/runs/49124677299)，提交时已进入队列。独立 workflow 验证提交不作为集成改动，分支头恢复原 workflow。Swift 语法检查和完整用例清单生成通过，420 个单测和 89 个 UI 用例为发现数量。
