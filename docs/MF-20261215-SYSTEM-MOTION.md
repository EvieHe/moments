# MF-20261215-SYSTEM-MOTION · 系统动态贴纸
- r1，2026-12-15，用户已确认上一轮方案并授权开发。产品基线 integration/ios-v1 @ 40cc1914b805bfa5f69de19de58b207e62917f4d；产品代码仅在该分支，main 仅本文。
- 依据：用户录屏、已确认的 8 款 Little Wonders 动态素材 HTML/APNG 原型、AGENTS.md、CREATION C01/C08/C13/C14/C15。原型为视觉基准，不使用 WebView。目标：离线可复用的局部动态装饰，不将装饰误认为生活记录，不新增一级入口。
- 实现选择：复用现有 VectorKitLibrary 分类、PersonalStore.addDecoration、JournalDecorationMotion、PaperObjectContent/StudioMovie 导出链路，以系统装饰 placement 表达系统贴纸，不用 keepDynamicStickers（会写个人收藏）。采用原型几何/粒子参数的原生确定性绘制，持久化稳定预设 ID + speed/paused，静态 poster 与时间采样共用算法。旧 Sparkle/Pulse/Float 保留。无远程依赖、无用户媒体迁移。原型 APNG 是参考，原生绘制与其逐像素一致尚未验证。

## 一、功能点
- S01 分类：普通编辑器已有贴纸抽屉内「我的贴纸 / 系统贴纸」同屏切换，默认我的，系统复用原有 Decor 库及静态分类，增加同级「动态」筛选；不新增导航层。现有 Decor 入口直接复用同一系统库，不移除原入口；系统库动态类含旧通用动效和 8 款完整新素材。无新增全局 Tab、全局 +、提取入口。系统可搜索，名称中英，预览有稳定 ID；默认静态预览，动态分类可见预览按播放预算/减弱动效控制。普通选材保留个人搜索、选择、收藏夹、多选；系统切换不应丢弃尚未提交的个人选择。
- S02 素材：冰晶树 frost-tree、彩灯树 light-tree、杯口烟花 mini-fireworks、金色星轨 gold-orbit、星屑 stardust、热气 steam、心动 heart、飘雪 snow。透明 320×320 设计坐标、3 秒循环，发光细线、渐显/淡出、确定性粒子，禁止白底/大色块/卡通替代。仅画布放置时产生独立层，不创建个人贴纸、日期记录、收藏、素材源或无意义空页；重复使用是不同 placement ID。
- S03 交互：点预设即放在纸面中心/可见合理位置，允许与照片重叠；使用现有独立选择、拖动、缩放、旋转、层级、透明度、删除、Undo。沿用系统装饰已有 keep adding 开关，不额外要求确认；个人多选未提交时保留选择且不隐式应用。失败留在原处，不假成功。纸面不跳变；不强制改变用户已有排版/模板。
- S04 动效：素材自身动效与页面转场/翻页/元素动效独立；读、编、静态封面/导出、动态导出统一画法。暂停、Reduce Motion、静态导出使用有内容的 poster，不能退回占位星形；显式速度 0.5–2。预览/可见播放有界，后台停止。无意义的填充/笔画等对预设隐藏或禁用，不影响普通装饰。
- S05 生命周期：稳定 ID + placement 参数持久化；复用现有保存/撤销/备份、恢复及验证。任何删除/撤销仅作用本页实例。未知/旧预设不得导致崩溃；旧动态提取与旧装饰 recipe 兼容；不做老数据迁移。
- S06 邻接路径：全局 +、相册/相机、提取静态/动态、首页/日期、全部贴纸、收藏夹、从贴纸新建、模板填槽、替换、拼图补组均保持既有入口和语义；系统装饰非模板媒体槽内容，不混入专用个人贴纸选择器。现有 Decor 静态、搜索、收藏预设、连续添加保持。

## 二、完整用户路径与影响
| ID | 之前 → 之后 | 边界/验收 |
|---|---|---|
| U01 | 编辑→添加→贴纸→个人选材 → 同路径默认个人，新增同屏系统切换 | 无新增必经点击；返回/取消无写入；个人搜索、收藏夹、多选不变 |
| U02 | 编辑→Decor→分类 → 原库新增动态类别 | 旧分类默认和搜索保持，点预设直接插入，旧 3 个动画入口仍可用 |
| U03 | 编辑→贴纸→系统→动态→点预设 | 不离开原抽屉另开页，不下载/确认；正常一次点击插入、选中新层 |
| U04 | 动态层→拖/缩/转/调透明度、速度/暂停→完成→重开 | 变换与实例身份保持，Undo/删除无个人库副作用，阅读可播放 |
| U05 | 个人多选→切系统→切回 | 原选区与顺序不丢；插入系统时不隐式提交个人选择 |
| U06 | 首页/日历/全部贴纸/收藏、新建选材、专用补组/填槽/替换 | 系统预设不出现；用户动态素材不变；日期代表不改变 |
| U07 | 导出静态/动态、备份恢复、后台/减弱动效、取消/失败 | poster 正确，动态采样一致，失败不污染；无资产下载依赖 |

## 三、统一性/技术边界
| 维度 | 约束 |
|---|---|
| 入口 | 一级、二级导航深度不变；分类是筛选，保留原 Decor 及个人选材入口 |
| 存储 | 复用 decoration layer + PersonalStore；不创建 PersonalSticker、DailyStickerRecord、假来源影片 |
| 编辑 | 复用对象变换、遮罩、层级、撤销；静态装饰保持原编辑能力；系统动效仅呈现有效参数 |
| 视觉 | 同一 VectorKit 分类条/抽屉、短标签、无提示堆积；固定纸面及已有 JournalMotion |
| 播放 | 同一确定性原生渲染；透明、静态 poster、按时间采样；仅可见视图动态 |
| 兼容 | 旧 recipe 默认值与旧备份可读；现行版本保存后重开、导出需真实验证 |

## 四、验收
V01 8 款稳定 ID/名称/3秒透明渲染及 poster；V02 普通个人选择路径、切换及回退；V03 系统分类/搜索/插入、旧 Decor 及旧三动效；V04 个人库、每日记录、收藏无变化；V05 专用槽位/新建/模板/相册不变；V06 编辑独立层、重复放置、撤销删除及速度暂停；V07 保存重开、备份及旧 recipe；V08 静态、动态导出与读编一致；V09 减弱动效/后台/翻页及性能；V10 小屏、VoiceOver、点击区域、无纸面跳变。实现/实际自测/产品核对分别统计；未执行不得算通过。已阅读基线源代码，以上为产品目标而非完成声明。先提交本文再改产品代码；不抢其他 Agent 的 CI/TestFlight 协调职责。

## 五、实施检查点（2026-12-15）
- 产品分支实际回读 HEAD `00d09cad2049687e935171ef0823dc0a9ba307d9`；提交 `99f03059` 原生预设/同屏来源筛选/共用系统库/渲染和导出，`4f3cb33` 选中新预设自动播放、比例锁定、读态播放预算、透明和 poster 测试，`00d09ca` 端到端 UI 回归用例。未新开分支。源码采用 [skip ci]，不抢 `moments-loop-state.json:delivery_ownership.owner=dot` 的交付协调权。
- 代码覆盖 S01–S06（6/6 有实际源码），不将覆盖率记作完整实现率；S01、S02、S03、S06 的主体代码已接入，S04 的原型视觉一致/可见性与实际性能、S05 的未知未来 ID/完整恢复验证未闭环。当前原型不是逐帧 APNG 字节入包：以同一构图、3s 周期及光轨参数原生 Canvas 重绘，随机数序列及光晕像素与 APNG 不保证一致。旧源素材保持原路径。
- 源码回读 11/11：分支、8 ID、普通入口 gate、存储无 stickers/daily 写入、选中播放、旧 recipe、采样导出、周期、个人选择保留、等比缩放、XCTest 存在；后续测试专用提交回读成功。仅静态核对，不是 iOS 编译、UI 执行或视觉证明。
- 新增两个 XCTest 方法（ID/时间/旧 JSON/各预设透明 poster/时间差异、两个实例及收藏/每日隔离、冷启与备份）、一个 XCUITest 方法（个人选材→系统→插入→个人选择保持→取消→Undo）。本环境没有 iOS SDK/真机；三项未执行，V01–V10 实际自测 0/10、产品实证验收 0/10。需同精确源码运行现有 CI，核实透明绘制、导出、真实触控、取消返回、旧路径和性能，不能以源码断言替代。回读时精确 HEAD push workflow 数 0；未发 TestFlight。
- UX 三项：① 路径：普通贴纸抽屉默认个人，系统同屏筛选；原 Decor 静态入口保留，旧 Sparkle/Pulse/Float 归入 Dynamic，调用这些旧效果多一次分类切换（当前已在 Dynamic 时不增加）。专用选材、首页、收藏、相册及日历没有新增入口/写入。② 繁琐度：原个人路径无新增必经操作；新素材点击立即插入，无下载/确认；待提交个人选择不被系统插入消费。③ 调性：复用 VectorKit 分类及抽屉、纸面不主动缩放、新预设仅速度/暂停/透明度和公共变换，禁用无效颜色/描边及自由变形；深色小预览为辨认浅色光轨，不进入实际纸面。上述均为源码审查结论，真机画面未验证。
- 交付协调者下一次冻结候选时包含本批，使用现行门禁；不得以此文档认定 native 通过。


## 六、r2 · 原型、播放与恢复闭环（2026-12-15）
回归目标：用户认可的素材应直接成为作品内容，非重新设计特效；分类和收藏隔离保持 r1，避免引入新的功能层、控件或交互。
- 视觉：以附件原始生成器、320×320 60个逻辑帧（20fps，APNG会合并重复帧）、3s、原版第36帧 poster 为唯一 V1 基准。离线复现已经逐一验证 8 APNG + 8 poster 共16文件字节一致。优先把原图帧作为版本化本地资源；为避免 APNG 随机 seek 合成差异，逐帧独立 PNG 打包，保持源像素与时长，读/编/导出同源。保留原 native Canvas 仅作为资产缺失时的诊断回退，不把回退算作视觉通过。生成工作仅一次 Linux 资产任务，不给 iOS 构建增加 Python、联网或新 Mac 门禁。
- 性能：预解码有界缓存、小尺寸预览、按时间索引跳过迟帧、页面/后台停止和全页共享播放预算，不为每个实例重复生成光晕。性能实测需区分 Linux 原型帧解码与 iOS 真机帧时间。
- 恢复：持久 ID 不依赖文件路径；未来未知 ID 保留原值且明确降级，不变成普通矩形；旧无 preset 的 recipe 无损解码。备份/本地 archive/作品分享须有明确最低 reader 版本，旧客户端不可静默丢弃新素材；旧版本读入仍保留。新增冷启/恢复/导出回归。
- 三维自审：仅改变已批准素材的内部实现，不扩大用户任务、入口、选择、等待或提示。素材生产任务与正式 CI/TestFlight 分离，现有 dot 交付协调权不变。后续记录实际资产任务、原生测试及验证限制。


## 七、r2 实施及实测证据
- 资产任务 [49446544854](https://github.com/EvieHe/moments/actions/runs/49446544854) 已成功（job 152209076693），资源提交 `35c44699`。8 个 MSP1 包、11,641,146 字节；原附件 APNG 按每帧时长展开为480个逻辑帧，按原版 Pillow 12.3.0 生成并逐像素 SHA256 门禁。容器用原附件独立复建 8 包，与仓库 Git blob SHA1 8/8 一致；480/480 解包 RGBA 帧、8/8 第36帧 poster 完全一致。原 APNG+poster 再生成16/16 文件字节一致。生成脚本 `design-tools/system-motion-v1.py` 保留，一次性有写权限的资产 workflow 已删除（`b3b7b1d`），不增加日常构建步骤。
- 产品实现提交 `49e705837ac02f7232ff350738cfb2af6ab7737f`：以真实预生成 PNG 取代逐帧 Canvas 重绘；同一资源支持编辑、阅读、预览、采样导出；独立 PNG 避免 APNG delta 随机寻帧问题。帧包大小/签名/偏移校验，串行解码队列、共享 NSCache（16 MiB 解码缓存目标、48帧 countLimit；NSCache 限制是软上限）、128px 预览、320px 纸面、按单调时间跳过迟帧、后台/减弱动效/离屏停播。编辑保留已批准的选中/长按播放，阅读最多8个活动系统层，按全页活动负载计算目标总32次采样/秒，超过活动预算的显示原 poster。缺失/未知资产只显示明确不可用的中性占位，不再维持一套不一致的 Canvas 回退引擎；正常8款均已入包。预览每项4次采样/秒，画布单项最多20次/秒。未实测 iPhone UI 帧率，不宣称达到60fps。
- Linux 实测：与仓库 blob 哈希完全一致的 `JournalSystemMotionPack.swift`、`MomentsSchema.swift` 使用 Swift 6.2.1 -O 执行17,948项断言通过（480帧、损坏包、边界索引、1–8个活动实例采样预算、旧版备份/归档/Work接受规则及新 reader gate）；3584组备份/归档 feature/version 组合。解析+读取480帧约86.49ms（不是图片解码）。原生产 recipe 的 Foundation 部分单独提取测试64项 JSON 编解码、未知 ID、速度、ID合法性全通过，未执行完整 iOS PersonalStore 恢复。Linux Pillow实际解码 320px 1440次中位1.917ms/P95 4.490ms，128px 1440次中位4.553ms/P95 7.292ms（含缩放），仅作为资产解码工作量参考，不等价 Apple ImageIO 或真机帧率。
- 恢复：原 optional systemPreset JSON key 不变，未来未知 ID 原值保留、已知旧 effect 正常解码；新增 backup v11、archive v12、Work v6、Studio package v3 的 reader gate，仅含系统预设时提升；旧文件版本规则实测不变。可编辑 Work 既有静态交换策略不变，系统预设保留 ID 并暂停以显示正确 poster，不导出虚构矩形、不引入私人源。冷启、备份真实恢复及原生 renderer 测试已补充但未在 iOS 运行。用户正常路径和菜单无新增。
- 并发：另一专项提交 `0223097` 已包含本次产品代码并启动 [CI 49447473465](https://github.com/EvieHe/moments/actions/runs/49447473465)；回读时状态 [{"name":"Fast feedback (Linux; not iOS acceptance)","status":"completed","conclusion":"success"},{"name":"Supersede obsolete CI and coalesce ordinary pushes","status":"completed","conclusion":"success"},{"name":"Draft integration — push diagnostics only (not merge acceptance)","status":"completed","conclusion":"skipped"},{"name":"Plan native scope (Linux)","status":"completed","conclusion":"success"},{"name":"Device SDK build (unsigned arm64)","status":"queued","conclusion":null},{"name":"Find paired exact archive audit (Linux)","status":"completed","conclusion":"skipped"},{"name":"Native build (once)","status":"in_progress","conclusion":null},{"name":"Stop beta with failed exact Release safety","status":"completed","conclusion":"skipped"},{"name":"Release cold-start smoke","status":"completed","conclusion":"skipped"}]。原计划独立 Mac 解码测试因已有同源产品 CI 进入在途而不重复占用 Mac。当前 HEAD `b3b7b1d4ed78165b040ed00883b6cfe5304fc6ab`，一次性工作流清理不改变产品源码。无 TestFlight 请求。
- 验收口径：r2 原型资产一致性实证完成；播放性能的资源解码/预算与恢复版本/recipe 核心逻辑有上述实际证据。iOS ImageIO/原生编译、完整存储恢复/Work/模板交换、实际编辑阅读/导出画面、iPhone帧率与端到端 V01–V10 仍未完整通过，不能将 portable 检查冒充 native 验收。保持既有全量 CI、真机及产品核对门禁。


## 八、r3 · Coffee Motion（用户确认替换，2026-12-15）
- 依据：用户批准的 Moments-Coffee-Motion-r2.html 六个动效及本轮指令；覆盖 r1/r2 的新建素材目录，不覆盖个人库隔离、原入口、独立层、原有保存恢复与播放预算。旧八款从新建目录/搜索下架，旧稳定 ID/帧包只读兼容既有作品；原 Sparkle/Pulse/Float 不再作为系统动态素材快捷入口，保留普通装饰动效和既有实例。
- R301 新建目录仅六款，使用新版本 ID（surface-orbit-v2、typography-ring-v2、letter-rain-v2、gold-orbit-v2、quiet-steam-v2、christmas-trace-v2）；不重用旧 ID。效果参照 HTML 的细光芯/光晕/粒子尾迹、前后文字、细字符雨、香槟金、丝状热气和螺旋树。
- R302 透视仅光轨、文字环、金色星轨、冰晶树；控制轨道椭圆深度而非对象高度，默认 0.36，0.12–0.85。字符雨与热气不展示。亮度（0.5–1.5，默认1）、透明度、速度/暂停均独立；文字环支持自定义文案，默认 HAVE A NICE DAY。无下载/确认。
- R303 使用现有装饰 Style 抽屉、knob transient preview/commit/undo；不改变画布大小、手势、静态装饰和个人贴纸路径。稳定 ID+可选参数 Codable，旧 recipe 缺字段默认值，未知 ID 不丢失；导出/读/编共用效果采样。非破坏性下架，不删除用户作品。
- R304 原生参数化几何（不能把透视做成整张 PNG 拉伸），局部 Canvas 按既有可见播放预算驱动，不逐帧修改 store 或布局，不影响旧帧包缓存；静态/后台/减弱动效使用 poster。HTML 是视觉参考，不宣称原生逐像素一致；实测验证透明、参数差异、保存恢复、旧 ID、搜索隔离、实际真机画面和帧率。
- 三维：功能新增仅系统动态对象的有效参数；路径不新增一级入口，点击仍直接插入；调性沿用原滑杆/短标签，无不可用控件、无额外确认。新目录变化是用户授权；旧对象保留是数据安全决定。
