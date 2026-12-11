# Moments 编辑器内容与交互重构 — ED-20261211 r6

状态：r4 产品已确认，新增 ED16 全局基础调色已明确要求；r5 技术实施基线，本轮仅设计，下一轮进入已确认范围的集中开发，受现有迁移与租约约束。既有批准缺陷仍按当前批次修复。基线 integration/ios-v1 @ 6fe0e3a5e878e69aee7ac9ca091204a3139951b6，PR #9 未合并；本文件在 main 协调层，不改变候选产品树。迁移门禁完成后从唯一产品分支实施。不重复建立功能分支。

## r6 固定纸面工作空间与控点锚定（用户明确批准，P0）
本节补充 r5 ED03/04/05/10/11，ED01 面板规范；不改变其他已确认范围。用户反馈独立映射：WS01 进入Crop照片突然变大→ED04；WS02 右下角缩放错误以中心为轴→ED10；WS03 点击工具纸面突然放大缩小→ED01/11；WS04 固定一页纸及统一工作台背景→ED11；WS05 抽屉平滑上移/收起、尽量不缩纸→ED01/11；WS06 工具栏限制高度、选效果同时看到对象→ED01/11。六项均需真实验收；新增设计细节已授权直接实现、内部TestFlight，无须另审。
### 1. 功能点
- WS01 原位裁剪：进入Crop保持选中照片中心、可见轮廓尺寸、旋转及框内图像的当前取景；禁止切为随viewport变化的大正方形。裁剪态以进入时冻结的外框视觉尺寸与角度为基准，内部移动/双指缩放仅改源crop。Free裁剪手柄改变目标轮廓并锚住对侧，比例/Reset由用户明确触发时可改变轮廓但不重算整页缩放；确认/取消不得额外Fit或突变。保留现有非矩形mask与长按原图路径。
- WS02 控点：拖动任意角时固定其对角；右下→左上固定，左上→右下固定，另两角相同，旋转对象以对象局部坐标计算。基线角度/中心/尺寸/尺度/board.unit在手势开始冻结，沿对角线投影计算等比scale，中心移动=旋转后的局部半尺寸变化，预览和提交同一解；达到尺寸/纸面边界停住（不能通过clamp中心破坏固定角），手势取消/第二指撤销未提交预览，单次完成一次undo。独立边宽高后续r5沿相同锚点；文字宽度变换保留左侧；曲线保持对端点。
- WS03/04：区分固定逻辑纸张、纸面外工作台（统一不随纸色/背景改变）和用户视口。初始Fit使用稳定的无抽屉基准空间；面板/选中/键盘/裁切/样式切换不重算fit scale、不改变用户zoom。屏幕尺寸真实变化或用户Fit才重新算初始适配；兼容老自由页，不修改其持久几何。纸面边界与背景严格分开。
- WS05/06：主工具栏固定；属性抽屉固定高度并内部滚动（普通属性约118pt内容、44pt头部；复杂素材有界展开，初始目标不超过工作区40%，具体安全区/动态字号适配）；面板使用短平滑bottom transition（Reduce Motion无空间动画），纸面尺寸稳定，优先保持位置；若目标被遮挡仅最小竖向滚动揭示，动画连续，不重置缩放、不水平重心漂移。可以手动平移查看更多纸面；选中对象与面板同屏，抽屉不能无限上长。退出只恢复可见范围，不强制fit/居中，切二级保持高度与滚动焦点；拖拽取贴优先。
### 2. 端到端验收
同一固定3:4页记录纸面frame、zoom、选中照片frame；打开/关闭Crop、Shape、Frame、Adjust、Outline、Font、Decor、Style、Layout及多选，切换参数20次；除用户显式变换，纸面scale差≤1pt可测量误差，位置只允许遮挡时最小平移。Crop进入不放大，原图取景和角度保持，取消恢复，完成仅用户修改生效。四角分别拖动含0/45/90度，固定对角漂移≤1pt，触边仍固定，单Undo恢复。键盘/抽屉收起、减弱动态效果、不同屏幕字号、双指画布/裁剪、连续取贴均不冲突；截图/视频与UI frame断言并用，真机未执行不能算通过。
### 3. 横向/技术
现有 PersonalRoot.readerPaperWidth 根据实时viewport.height重新fit，paper() VStack中footer改变viewport；editorCropSurface另用boardViewport推导大方形；updateObjectCorner对非基础装饰沿中心径向缩放。均为已核实代码原因，不等同真机复现。先独立修复现有批准N05/N07/N10/V31体验缺陷，完整r5新功能仍遵runbook迁移门禁。统一稳定fit参考、锚点计算纯函数、原位crop显示映射、面板高度/揭示策略，现有store/历史不变；完整r5 T02/T03承接进一步统一PanelHost及独立框宽高。六项独立记录代码/自测/文档符合，纳入ED01/04/10/11门禁且不可被旧48项通过率掩盖。

### 本轮实现与交付证据（WS01–WS06，2026-12-11）
- 现有批准交互修复已提交 integration/ios-v1 产品源码 477d8c0c27f10a45d6f4a2ddafd787a59ae4f8f7；原子更新 7 文件：PersonalRoot、EditorV3Geometry、EditorV3Inspector、PaperBoardGeometry、WorkspaceGeometryTests、PersonalNavigationTests、MF r4 验收记录。未启动未迁移的新批次代码。
- WS01–03 源码候选：固定工作区fit reference、原位crop显示尺寸、对角投影/旋转/边界限制、取消手势清draft。WS04 固定纸面已有独立工作台背景，保持；legacy自由页视觉不强改。WS05/06 面板开关动画、固定属性高度、Decor也滚动、最小竖向revealing与Reduce Motion。未完成r5统一PanelHost/独立媒体frame模型及完整新功能。对极端窄屏/键盘/抽屉遮挡、所有裁剪比例及边界、实际控点/动画仍需原生与设备复验；不要把几何测试当真实触摸验收。
- 本轮实际执行 Linux Swift 移植的同一新增纯几何函数：60断言通过（16组四角/旋转的scale及固定角，边界，横/竖/方形crop，稳定fit）；新native XCTest 3方法与现有UI回归扩展已提交、未执行通过。原UI照片fixture是legacy页；其固定页宽度断言有条件，后续必须补真实固定页开关抽屉与四角拖拽/截图证据。
- 全量 CI 已真实启动 run [48697660531](https://github.com/EvieHe/moments/actions/runs/48697660531)，截至检查运行中；内测请求提交 1c9bc6ea2cbdf51404cf0c824229398972cc2233，仅 TestFlightRequest.txt；source与CI同一SHA；TestFlight run [48697855522](https://github.com/EvieHe/moments/actions/runs/48697855522)，实际Apple记录检查成功、Archive/upload运行中，未确认上传/可安装。前一run 48676520298 实际只通知自检成功，Archive跳过，不能算上传。
- 当前分支迁移门禁仍未完成；r5/r6 ED01–16整批实现必须在唯一产品分支迁移后继续；三个既有Loop按runbook接续实际CI/Archive错误修复、内测及验收，不另开分支，不重复发已有效候选。未经完整验收WS01–06均为candidate，不关闭历史失败。

### r6 后续收尾检查点（f289370，2026-12-11）
冻结内测产品源码仍为 132e383，TestFlight run 48721012634；本次后续代码不进入该候选。ED08 已增加 Paper 面板 All/Paper/Color/Pattern/Photos/Live 分类筛选，默认 All 保留既有入口，非适用类别隐藏；颜色类别复用 JournalColorPalette 近期色板与 HEX 解析，选色通过既有 draft/publish 路径，不增加 Apply。新增原生 UI 测试断言切分类不改变已选纸材。色轮交互、保存失败/撤销、近期颜色跨入口、背景资源与实际界面仍须验证；不将源码检查视为 ED08 完整通过。后续继续已批准范围的剩余缺口，按 ED01–16 和 WS01–06 完整回归；不重做已实现能力，不改变冻结内测候选。

### r6 后续收尾检查点（bc32da2，2026-12-11）
- TestFlight run 48721012634（build 22.1）实际Archive失败：Xcode 26.3花形轮廓cos重载歧义。签名不是已观察阻塞；无上传。2f84fb9显式Double三角函数与CGFloat转换，Linux Swift验证181个花形路径采样点与原计算坐标一致且均在框内（不等同Xcode 26.3编译）。6eb18d9仅追加发布元数据，冻结产品2f84fb9；重试run 48722851441已触发，Archive状态待证据，不能宣称可安装。包含之前f289370 Paper分类，不包含后续fbb6e94。
- ED08/13 fbb6e94：Paper Color分类新增色轮草稿（Cancel不提交，Done一次提交且校验source baseline），保持共享近期色板及HEX；批量照片按住Compare为渲染投影，仅移除作用域内未锁定照片局部grade/filter/旧brightness/saturation，保留pageGrade、位置、未选/锁定对象及持久状态；新增单项复位且保留原Reset；切换类别/离开/Discard清比较。新增原生作用域、未选、锁定、全局及单项Reset断言。远端接入回读已核对，原生/真机尚未证实。
- bc32da2：CI的unsigned arm64 job改用与TestFlight一致的macos-15/Xcode 26.3/Release，保持原job ID、PrivacyInfo校验、Debug simulator、原全量测试与门禁，不增加重复设备编译；实际触发全量run 48723255656。此为针对Debug绿色而Archive失败的防复发措施，尚待真实Release CI验证。当前依旧是同一integration/ios-v1，PR9未迁移。
- 未关闭整批48项验收。当前代码/文档接入核对不等于全量功能验证；继续ED01/05跨工具事务、ED14特殊文本一致性、ED12备份与像素、ED06/07真实动态性能及WS01–06真机回归。精确候选与CI结果独立记录，不用旧精准CI作为当前全量通过证据。

### r6 集中代码收尾（6e308de，2026-12-11）
实际产品分支 integration/ios-v1，PR #9未迁移。相对bc32da2，本轮6提交/12文件；本次冻结SHA 6e308def830a532943b6d9c52056faad6bb38e25。此前23.1（冻结2f84fb9）run48722851441已核对真实ARCHIVE SUCCEEDED、EXPORT SUCCEEDED、Upload succeeded，Apple可安装资格未核实；不含本轮代码，不重复上传。
- 7eb4bad：全量run48723255656真实失败日志暴露原生文字输入框0尺寸/焦点丢失、素材网格与Layout按钮不可触达、补充原创耳机ID被旧正则拒绝、旧文字中心断言与已批准r6固定边缘规则冲突。原生输入移出调色shader（含中性路径），准确放行耳机ID，固定有界素材/布局高度和shuffle可达，保留并明确锚点断言。
- 903e28d：针对组件快速输入丢字改为按当前page/selection/section读取最新存储对象、仅更新指定字段；pageStyle同步保存失败写入可恢复状态；分享格式一次性初始化。上述为源码修复候选，不能把假设根因当复验成功。
- 054c4fc：普通/弧形/模板紧凑文本共用描边阴影及背景外边距，保留可编辑文本；原位输入保留原生键盘/插入光标，补阴影及grade高亮，输入时实际弧形/描边视觉仍需核对。动态主体/片段变更清理旧生成结果，工作期间禁止切主体，后台取消任务释放原始数据，Reduce Motion及非活跃时停预览。
- 57da14f：批量滤镜共享单图近期/收藏偏好和真实代表照片样张；固定工作区不锁存短暂零高度布局。
- d7d4578：背景库确认删除入口、当前/已删/Undo/Redo页面引用保护，仅删除库记录不直接删文件；静态work清除装饰动画；新增真实store背景引用、全页grade撤销/重做/backup/archive/work元数据往返回归。
- 6e308de：增加全局调色持久化/Undo/Redo及固定纸面宽度UI回归，扩展Shape开关至20次；保留所有历史用例，实际触发[ci:full] run 48727976460，待核对。
真实此前全量run48723255656：Linux、原生Debug、Xcode26.3 Release arm64均通过；242单测中240通过、2失败；74 UI中63通过、11失败；固定工作空间旧3次开关用例通过。不能以旧SHA通过的303/316用例宣称新SHA验收；本轮提交后全量待运行，无新真机证据。13个旧失败用例持久化至delivery-repair，修复候选已提交、尚未关闭。完整48项A/B/C与WS六项仍须最新原生/真机逐项关闭；统一事务状态机尚未整体替换（复用现有session/baseline，继续审查异步和工具切换）；复杂固定矢量保持等比；真实Live跟踪/帧率/低内存、原位编辑特殊文字视觉、像素一致性及旧数据恢复是实测门禁。此检查点不是最终验收或所有源码完备的证明。

## r6 收尾检查点（2026-12-11，接续 b277a00）
实际回读 PR #9：产品分支 integration/ios-v1，HEAD a82b90bb874cc0c12a6b25e2de4062aac15c03cb，未合并。相对 b277a00 累计13个提交、14个文件变更（本轮11个业务/测试提交，另2个并发CI修复）。用户要求集中收尾、及时推送，不以CI等待阻塞开发。并发Agent推进4d2ec12 / f0d7bce，后者修复ED10 Inspector作用域原生语法失败；本轮两次原子更新因HEAD变化未落地，后续按最新HEAD及文件blob分拆提交，保留并发成果，无force。
- 77f2fbf ED03/04/05/06：裁剪与属性预览绑定page及对象baseline，过期或已删对象拒绝保存；自定义轮廓失败保留modal；动态贴纸应用逐帧修边。
- 005d909 ED03/06/13：空框shape样张、局部调色按住Compare（只改变画面，保留全局调色及位置）、单参数/全部Reset、最近滤镜、动态修边帧cache；路由切换取消旧modal。
- 9568556 ED01/05/14/16：Style固定关闭、失败重试/丢弃、异步Art不被普通工具切换静默取消；文字样式真实字体样张及批量锚定。
- 861afae ED03/04/06/12：自定义轮廓编辑以当前有效crop/比例绘制；真实mask内部裁剪、保留框比例及局部调色；同首帧digest不同来源/序列不覆盖已有收藏（冲突时明确失败，需另选片段）。
- 581a74e / c8132f7 ED09/10/14/WS：原生形状自由宽高/比例锁；简单box/pill/ellipse/smallEllipse可编辑文本组件支持改变比例后原生重排、不拉伸字形；锁定修改后的比例不回到旧形状；复杂固定矢量/多字段组件保持等比。空框进入Shape选择。新增比例、批量文本锚点与固定纸面UI回归。
- fe8d864 ED02/05：Content→Photos新增明确Add original photos与Extract stickers，保留Photo library/空框与原有取贴流程，单张原图不再被默认送进提取页面；预览/点选回调增加调用方baseline检查。
- 9a5a458 ED10：photo及可编辑decor共用EditorR6Sizing边界数学，锁定时同时夹紧宽高而不改变比例；非法或不可表达比例拒绝。
- 41838a5 ED03/05：关闭未成功保存的自定义轮廓modal，丢弃其未提交proposal。
- 635db00 ED09：原生形状中英文关键词搜索与既有187项/新增素材搜索共存。
- a82b90b ED10：完整共享尺寸边界矩阵进入原生XCTest。
**真实执行**：Linux swiftc编译精确远端EditorR6Sizing.swift（Git blob d56aa2f4e5a74c8e0eaf50a1e909d4aa228e25ad，本地git hash-object一致），9×9当前尺寸、11个请求值、两个轴向、锁定/自由模式以及非法数值，共12478断言通过。本轮远端源码回读20个接入标记均存在（静态检查，不是编译或功能通过）；EditorR6Tests现有14个测试方法（本轮新增4），另新增1个UI方法testR6FixedWorkspaceAcrossEmptyFrameAndShapePanel，尚未原生执行。之前1193纯逻辑及60工作区几何断言仅为此前记录，不能计作本SHA全量验证。
**剩余验收/缺口**：ED01/05跨工具状态、保存失败、复合手势仍需原生回归，当前baseline防护不是完整统一事务状态机；ED08纸材/图案/我的背景分类及统一自定义色板仍需补全，ED13批量局部对比和全部颜色数学需校验，ED14特殊模板文本/原位输入描边阴影与实际字体测量需核对；复杂多字段kit组件和固定矢量保持原始比例，不假称任意拉伸；ED06/07真实Live主体跟踪、动态修边帧率和内存仍需设备测试；ED12静态交换、旧备份/新版本往返、导出像素、历史/删除恢复未完成原生验收；ED11/15布局/拖排及WS01–06纸面大小/位置、裁剪、控点、抽屉与键盘必须以最新候选重新回归。未执行完整原生编译/全量UI/真机，不能关闭48项完整门禁，不能宣称最终版本可用。未主动发起本轮CI/TestFlight，其他Agent的CI修复独立存在；保持同一分支，不回退并发提交。

## r6 集中开发检查点（2026-12-11）
用户明确要求继续整个 r5/r6 已批准范围、逐模块及时 commit/push、不等待CI。本次在当前唯一实际产品分支 integration/ios-v1 接续，PR #9 尚未迁移；这属于用户即时集中开发指令下的实际分支状态，不代表绕过正式合并门禁。产品源码累计 HEAD b277a00f8402066dae444372f0b25ed24661c961（不含 main 文档更新），相对上一答复 21a6a94 有 9 提交 / 24 文件变化；相对工作空间发布请求 1c9bc6e 有 25 提交 / 31 文件变化。全部 [skip ci] 检查点，不是已冻结交付候选。
### 实际新增提交
- 3343b54 ED06：实例级非破坏性修边、擦除/恢复、笔刷、缩放、撤销/重置；实现采用有限归一化笔划配方而非额外PNG mask digest，原始/收藏不写入、共同渲染器对可见裁切内容应用alpha mask、编码随page。动态序列修边尚不支持，入口禁用；需继续完善逐帧mask或明确能力范围，不把此项全量关闭。
- ac002d1 ED14：普通文本描边/阴影、背景圆角/边距/透明度、单/批控件，logicalSize纳入边缘；模板弧形/紧凑文字仅背景属性，原位输入尚需核对视觉一致性。 
- 2f43e2e ED06/07：Motion→Animated decor，Sparkle/Pulse/Float，参数、暂停及低动态模式；普通装饰仍原对象，静态预览输出封面。
- a237fa8 ED06：详情/收藏批量/画布共用真实128像素Art样张，顺序加载、有界并发、按代表素材变化取消、失败可重试；批量样张为首个选中素材，不是每个素材效果的承诺。
- 1f1d81c ED07/12：Live导入事务失败清理、动态帧与movie摘要互斥、静态work拒绝动态媒体描述符、动态贴纸共用原描边/阴影。 
- 08d64ab ED09：真实读App/VectorKitResources/asset-manifest.json和design-assets/vector-kit-v1/asset-manifest.json（均187），已有b-06/b-07月历、c-19/d-24音乐、c-20/e-07花朵，名称检索未发现耳机；新增第一方原创SVG moments-headphones-01，独立命名空间不改原187及原素材ID。修正搜索标签不将音乐/花误标为耳机。
- 74dfb75 ED03/04/06/09/12/13/14/16：新增10个EditorR6Tests测试方法，局部属性验证不在每次slider写入扫描整个库，新增原创资产开启editor reader版本；高清导出先显式处理局部grade，再整页grade，转换失败中止而非静默导出原图。
- 9fe86e8 ED11/15：多选Layout入口和作用域、候选实际去重、不同主角分配、可控重叠；非Grid无法生成时明示失败而非冒充Grid。补空框真实替换保持原ID/坐标/逻辑尺寸的测试。
- b277a00 ED07：前景Live与动态贴纸持久暂停/播放、替换与静态work清理pause；Art选择动贴时明确提示以静态帧处理、Original恢复动态，仍需真实测试。
### 实际执行证据及三维门禁状态
本轮Linux Swift执行从远端复制的纯值类型MomentsSchema、JournalPhotoContour、JournalStickerRefinement（去除不适用的SwiftUI/UIKit imports），1193断言通过：新旧backup/archive/work版本矩阵、多边形合法性/编码往返、边界/自交、修边笔划数量/点数/编码往返。不等于iOS编译、像素、存储、手势或设备测试。原生新增EditorR6Tests 10方法已提交，未运行；前轮WS独立60几何断言仍仅为前轮证据。新旧全量CI未在本轮主动触发/等待，未发布本轮新候选。
逐ID源码核对（每行的A/B/C完整验收均未通过，仍为P/未执行；不能将代码存在、局部断言或旧SHA成功当48项完整验收）：
| ID | 本次与累计源码 | 必须接续的缺口及验收 |
|---|---|---|
| ED01 | 既有EditorV3Panel、稳定workspace、recoverable inspector、上下文工具 | 统一PanelHost/跨工具事务token与普通/草稿一致性仍需审查；多抽屉、键盘、选择、收起、20次切换真机 |
| ED02 | Content已有贴纸、照片、空框、相机、Motion、文字、Decor入口 | 单/多照片原图/取贴完整路径、默认多选、权限、连续同指取贴、旧功能回归 |
| ED03 | 空框、填图、形状、独立宽高、自由轮廓；新增测试 | 形状草稿失败反馈、每种mask/Replace/导出，空框真实UI |
| ED04 | 原位crop、对角锚定、frame ratio逻辑 | 旋转后各shape pan/pinch、取消及进入无跳变、双指冲突；具体设备录屏 |
| ED05 | 过期对象拒绝、失败显式关闭、局部属性检查 | IO注入、Retry/Discard、边界及异步保存token；不将单一退出修复称完整事务统一 |
| ED06 | Art真实预览、动态主体跟踪、动画装饰、静态贴纸Refine | 连续跟踪质量/性能/取消、静态修边alpha与原始不变、动态Refine缺口、八画风九色调及Art恢复 |
| ED07 | Live前景导入、播放、暂停；动态资源引用 | 真实Live、帧方向与crop、背景、离屏/后台/取消/低内存/静态封面 |
| ED08 | 原有Paper、背景颜色/照片/Live，调色背景帧路径 | 纸材/图案/我的背景分类与共用色板入口完整性、参考管理、原动态背景回归 |
| ED09 | 实际187项清点、搜索/最近/收藏、原创耳机 | native shape检索及所有历史资产可达、组件宽高比例/编辑、真实矢量渲染、旧模板保持 |
| ED10 | photo尺寸比例锁、四角锚定、基本装饰独立宽高 | kit可重排组件尺寸、旋转/边界/文字宽度、真机 |
| ED11 | 四构图/多选范围/去重、图层调整及工作区稳定 | 实际候选视觉、锁定与布局误差、旧Layout、事务和抽屉交互 |
| ED12 | backup8/archive9/work4、动态资源、静态exchange | 原生备份/损坏/旧版本/删除恢复/近场/导出像素与资源清理 |
| ED13 | 六项局部调色、滤镜预设及强度、收藏、单批共用 | 最近使用、局部前后对比/单项复位、旧预设准确效果、GPU/CPU对比及失败测试 |
| ED14 | 字体预览/收藏、普通文字高级样式/批量/逻辑尺寸 | 视觉化文字预设、模板特殊字/原位输入/测量/键盘及中英文一致性 |
| ED15 | 拖排、四方向、多选对齐分布尺寸、范围布局 | 真实拖动/锁定/Undo/跨页、所有历史操作可达 |
| ED16 | 全局六参数/对比/Reset、画布/封面/布局/导出、独立pageGrade | GPU/CPU色差、动态帧、文字输入、选择框不染色、全页锁定视觉/重入/备份及完整像素输出 |
| WS01–06 | 前轮477d8c0修复，后续照片/调色/抽屉修改需重新回归 | 纸面比例/位置稳定、原位裁剪、四角对角锚定、受限抽屉、键盘、Reduce Motion，真实fixed-page UI断言/录屏均待补 |
当前状态：T01–T08均已有部分实现，主要能力已进入源码但本批尚未满足全量实现、三维自检和发布门禁。48项完整实现/执行通过/产品符合不可根据本次局部核对可靠计算；目前不关闭任何整项，不能按旧估算百分比标为完成。接手者应先继续剩余业务细节、修正原生编译错误及完整验收，再按用户最新要求决定统一CI/TestFlight；不要重做竞品调研、重审批或重新开发已存在能力。仍遵守非force expected SHA、保留其他Agent改动及单产品分支。

## r5 技术实施冻结：r4 产品确认 + 全局基础调色 ED16（2026-12-11）
审批/时序：用户明确确认 r4 其余设计，增加全局基础调色，并要求本轮梳理技术重点、下一轮集中编写全部代码。不重复审批同一产品范围。以下技术设计为自主实现决策，不扩大到未确认的专业HSL/曲线/AI/自由笔刷、Group、GIF/普通视频、动态输出、外部发行等。r4 对 P2 提出的空框填图、局部修边、Live前景/装饰动画/真实动态取贴纳入实现任务，不得用可行性探针冒充生产功能；真实动态取贴质量不达标则明确失败/阻塞、其余完成，不默默删需求。原有批准缺陷无需等待本批。当前实际 PR #9 仍 draft、未合并、mergeable=false，HEAD 6fe0e3a5e878e69aee7ac9ca091204a3139951b6；09–11北京时间租约 holder=loop-2（候选记录非最新HEAD）。runbook 要求先完成该一次性迁移再开启新批；不要抢租约或在旧分支开新范围，不另外开分支。迁移后唯一开发及发布分支 feat/moments-personal。此文档是协调/实施契约，不是代码已完成，不自行假定下一轮会启动或异步执行。用户本轮要求技术方案，暂不改产品代码。
### ED16 产品规范（纵向、路径、横向）
入口：无对象选中时 Style → Adjust（全页专属，选中单/多对象时仍为局部属性）；固定二级面板，六项横向选择 Brightness / Contrast / Saturation / Temperature / Tint / Fade，复用数值与滑杆，前五[-100,100]、Fade[0,100]，默认0。选项切换无副作用，实时效果、松手一次持久事务、单项/全部Reset、按住查看本次全页调色前效果（仍保留原有单素材滤镜/Art与背景，不是回原始照片）；松开恢复。不需要Apply。关闭普通面板不撤回成功调整。全局定义为当前手帐页最终成品的颜色，包含照片、贴纸、文字、装饰、背景及其已合成阴影；不会修改元素自身recipe、锁定、位置、ID、收藏原始素材或其它页；锁定保护对象本身，允许全页视觉调色覆盖其显示。工具栏、选框、对齐线、键盘、遮罩及导航不调色。新入页素材自然继承全页效果；复制页带全页recipe，跨页移动单元素不带原页recipe；Undo/Redo只回到之前页面状态；既有单/批颜色和Art保持独立；中性无色差无额外渲染开销。全局调色有效的显式空自定义页保存；隐式Diary仅在非中性调整成功后按已创作页保存（避免中性/取消创建空页），重进、列表、导出一致。用户路径：进入页→Style→Adjust→选择参数拖动→按住对比→收起→继续编辑→退出重进→封面/分享；单图局部调色及全局复位交叉验证；失败显示原因并恢复最近已保存值，不锁死。与ED01/11/13/06/08/12共用控制与颜色数学、事务及渲染契约。
### 0. 已核实的源码接入与关键限制
- ArtStudioNative.swift:597–620 的 ArtStudioColorGrade 已包含6整数、premultiplied RGBA数学、Task取消；apply 限定宽高1...1600，不能直接调用在2160×2880或长页高清输出。PaperObjectEditor.swift:28–142 单照片仍 SwiftUI brightness/saturation，两个旧字段的尺度不同。JournalExport.swift:render 用 ImageRenderer，按24M像素/12000高上限渲染；JournalPaperPreview.swift:29–156 JournalStaticCanvas/JournalCoverPreview 负责封面与静态渲染，纯色纸材目前部分由调用者 .background 提供。PersonalRoot.swift:3334–3523 活画布包含背景、可交互对象、文本输入、guide/selection/held overlay，不能直接全根视图套滤镜。PaperBackgroundAsset.swift:124–192 用 UIViewRepresentable+AVPlayerLayer；Apple [colorEffect](https://developer.apple.com/documentation/swiftui/view/coloreffect(_:isenabled:)) 说明 UIKit/AppKit-backed 视图可能无法被滤镜捕获，[ImageRenderer](https://developer.apple.com/documentation/swiftui/imagerenderer) 只输出 SwiftUI 直接绘制的内容。故不能靠一行 .colorEffect 或截图整画布完成。
- PersonalStore.swift:290–371 PersonalPage 自定义CodingKeys/encode/init，新增页属性必须三处齐全；hasContent:426 不包含纸色/全局grade，必须处理样式空页。1278–1368 write/persist/undo snapshot、save边界与草稿；1722–1780 applyPageStyle/applyAutoLayout 比较字段，Art/Composition同样逐字段检查，新字段必须纳入对比及保护。2083 update 找不到对象时return需改为明确错误并保留历史可预期行为。
- PersonalStore.swift:2920–3035 referencedKeys/movies/validateNotebook、3080–3120 makeWorkSelection 目前静态交换主动剥离背景movie；WorkPackageCodec 只允许 PNG，requiredAssets、版本和大小约束明确。MomentsSchema 现有最高 backup7/archive8/work3；PersonalArchive魔数及图片/电影验证必须一起变更。不得仅加 optional 字段导致旧读者默默丢效果或清除动态资源。保持既有静态交换契约，明确动态将以关键帧发送（本地完整备份保留）；不能冒充动态分享。
### 1. 架构与数据契约（先共用基础再功能模块）
- 唯一持久数据仍 PersonalNotebook→PersonalPage→有序 PersonalLayer。新增可选 pageGrade:ArtStudioColorGrade；中性编码nil；layer可选 photoGrade、photoFilterRecipe（稳定ID/intensity 0..100/配方版本）、photoFrameAspect、frameRatioLocked、normalizedMask（有限点数）、refinementMask digest、textAppearance（描边/阴影/背景透明/圆角/边距）、motion descriptor（still/movie/frames/recipe），仅支持的kind可写。具体字段可依最新源码命名适配，不新增平行对象kind体系；动态photo仍.photo，动态主体仍.sticker，动画装饰仍.decoration；空框需要明确未填充状态且不引用伪造空digest，填图原子转换；所有renderers可识别。收藏记录同步可选motion引用，日记录有still投影与motion引用；原来每日静态取贴链不改。可复用轻量近期/收藏设置存本地有界偏好（stable ID，删除失效项；不放进全局照片数据），作品级recipe必须随页备份。动态参数与剪裁、颜色、mask分离。老字段decode nil保持原像素和布局，不批量重写数据；只在用户修改时显式升级对应对象，新字段值域/组合检查、有限浮点、ID一致。必要版本建议 backup8/archive9/work4（实施先核最新版本避免冲突）；仅含新特征才升版本，旧格式仍读；旧reader拒绝不支持版本，不默默丢字段。新版本Work仍静态PNG，序列/movies明示转换still且移除动态descriptor，仅保留兼容的可编辑静态对象及grade；不传私有原图除用户原有includeSources选项。覆盖删除页、跨页、复制、恢复、undo/redo、媒体引用、临时文件、导入校验、缓存清理。
- 事务：扩展EditorV3Session，显式 EditorRoute/SelectionScope/PanelRoute（none/page/object/multi；工具/子页）、InteractionMode（idle、propertyPreview、cropDraft、maskDraft、refineDraft、inlineText、transform、captureHold、renderTask）、TransactionToken(pageID, selectedIDs, baselineRevision, generation)，不能让不相容mode同时激活。PanelHost共享两种高度（属性、素材抽屉），固定返回/收起、同类滚动、可访问44pt。普通点选store原子写；连续slider只变本地draft，松手对expected baseline提交一次；同一字段同一手势一Undo；不可用值提前预检，不允许已删对象写成功、陈旧回调覆盖新页。失败保留持久baseline与可编辑preview（若安全），Retry验证当前基线，Discard退回持久态；面板叉/返回可退，不用失败禁用整个dock。crop/mask/refine为显式草稿、×取消、✓一次提交。异步任务token、Task取消、暂存文件defer清理、原子提交才成功。所有外部入口（返回、切换对象、键盘、背景、导出、撤销）走finish/resolve guard，不能跳过pending；用户可取消失败任务。现有store history为唯一Undo，不能自建第二套。
- Capability注册以对象类型+选择范围+锁定+资源状态推导工具/属性是否适用；单选、Style、多选复用属性值/默认/范围/预览/变更/复位和Mixed，不需要把整个Root重写为新编辑器。先保留现有可达性映射，避免并行Agent覆盖。普通态单指对象、双指画布；crop态单指内部、双指内部，外框控点单独；手持取贴优先；滚动抽屉、边缘返回、键盘不可抢手势。按现有 InteractionTouchProbe/PaperLiveZoom/transformOwner 做最小结构迁移，拆控制层与视觉层。
### 2. 颜色与全页渲染实现（ED13/16）
- 复用 ArtStudioColorGrade 参数/数学，不改变八画风的输出golden。定义共享 ColorGradeUniforms：b=brightness*.0025，c=1+contrast*.0065，s=1+saturation*.01，t=temperature*.0016，m=tint*.0012，f=fade*.0032，灰度Y=0.2126R+0.7152G+0.0722B；直通中性；按既有算法先去预乘、饱和度、对比/亮度/温度色调、fade再clip再乘alpha，alpha=0输出0，保持 alpha。明确定义 sRGB工作空间和舍入；保留 legacy SwiftUI亮度/饱和度映射及旧像素路径，旧photo没有新recipe不改效果；新增局部配方先预设强度（0无预设、100完整，参数插值）、再手动grade，最后外框与描边，禁止双重调色。Art的现有派生PNG先按原recipe渲染，绝不改其原始缓存；新全局只影响画布最终外观。
- 实时首选iOS17 SwiftUI Metal colorEffect，建立明确视觉画布边界：背景+艺术对象合成一次后应用pageGrade，选择框/拖点/guide/导航独立overlay，不grade整应用。仅非中性启用，控制触摸/几何与画布稳定身份保持；UIKit文本输入不强行放进shader，输入态使用按同公式转换的文字/背景视觉预览或纯SwiftUI文本镜像+独立键盘命中，不能让文字消失。动态背景/前景先用AVPlayerItemVideoOutput或有界解码输出可供SwiftUI Image/Metal合成的帧，在可见/active范围运行，确保shader可见；保留原播放器用于中性路径且不出现双播放器。若shader对目标渲染不可用，采用同色数学的CI/Metal raster路径，以同一帧输入/静态封面恢复；不得 silently ungrade动态帧。先验证小型合成fixture+真实视频，而非另开仅供演示入口。高分辨率导出对未应用全局色的成品 ImageRenderer 输出，走共享CPU/CI逐行或tile无1600边界算法，一次应用全页，避免shader+CPU重复；先合成所有纸材（包括调用者的纯色/纹理）再grade；PNG/PDF/分版均使用同一冻结像素。tile处理维持原上限，off-main可用，避免多张24M复制；identity短路。
- JournalStaticCanvas/JournalCoverPreview/JournalCoverFlight、Layout候选缩略图、JournalExportPaper及阅读相邻页必须接入同一视觉规范；编辑/阅读/封面、日历代表贴纸保留原语义（单贴代表与收藏仍独立，不被全页grade污染），作品型封面带grade。跨版本备份导入不得丢pageGrade。性能：拖滑杆只更新uniform不重新解码/分割/全页写盘；既有medium/detail tier、cache key=source+localRecipe+mask+size；全页GPU不缓存每个滑杆值；20次连续交互、背景和多元素真机测帧时/内存；颜色基准 neutral字节相等，透明像素alpha一致，RGB CPU/GPU在固定sRGB样本目标≤2/255（抗锯齿边界单独比较），同页PNG/PDF/截图颜色差异需解释并修复。该GPU方案尚未实际编译，不能提前保证可行；若实测不满足目标，仍须完成正确可用的渲染路径而非删功能。
### 3. 任务拆解与接入点（内部依赖，不是多轮交付）
| 工作包 | ED | 主要文件/实现 | 完成校验 |
|---|---|---|---|
| T01 基线/清单/基础 | 01,05,11,12 | 读取AGENTS、r4/r5、MF r4、V31及MASTER，确认唯一分支和最新SHA；盘完整asset-manifest、历史功能old→new→test，定义新schema/capability/事务 | 冻结验收清单和兼容fixture；严禁仅做T01就汇报停止 |
| T02 面板与Content | 01,02,05,11 | PersonalRoot/EditorV3Inspector/Session/PanelHost/collection；统一工具层、固定返回、显式Photos原图/取贴、Camera、Motion入口、默认多选、分类搜索、错误可退出 | 每类入口真实可达，原入口迁移、20次切换、失败注入 |
| T03 Photo容器与几何 | 03,04,05,10 | EditorV3Geometry、PaperObjectEditor、PersonalLayer/Store；框内cover裁剪，独立frameAspect/lock，预设花/椭圆/圆角/自由mask，空框填图/Replace、所有renderer一致 | 每形状pan/pinch、旋转、比例、×✓、越界、原图不变，注入保存失败 |
| T04 颜色与Art | 06,13,16 | ArtStudioNative、StickerArtRecipeControls、CanvasStickerArtReview、PageStylePanel、PaperObjectArt、JournalPaperPreview/Export；六参数局部/全局、真实视觉预览/强度/收藏/Reset、Art异步预览与高清提交 | 八画风九色调全回归、旧照片像素、全局/局部隔离、静态/动态/导出一致 |
| T05 素材/文字/背景 | 08,09,10,14 | VectorKitLibrary/Bundle/Catalog/组件渲染、JournalTextMetrics、PaperObjectArt、PageStylePanel、PaperBackgroundAsset；分类/搜索/收藏/近期、日期组件、补实际缺失原创耳机/花等、宽高/比例、文字可编辑样式预设和描边/阴影/背景参数、Paper颜色/纹理/背景 | 完整manifest可检索、素材ID不变、日期正确/比例/字体/键盘/静态输出；背景不改前景 |
| T06 Layout/Arrange/Refine | 11,15,06 | JournalFixedLayout/PageLayoutPanel、Store、Root；Grid/Hero/Scrapbook/Editorial、选定范围、候选去重、锁定；层级拖排+四按钮、对齐/等距/统一尺寸；局部非破坏mask擦除/恢复 | 1/3/6/12素材布局/溢出、2/3+对齐分布、一次Undo；mask透明边/同素材不同实例 |
| T07 Motion | 06,07,08,12 | PaperBackgroundLoader、AVFoundation、有界frame provider、DynamicStickerFeasibility→生产服务、现有Vision extractor、PersonalLayer/Sticker/Store；Live导入、程序化动画装饰、主体序列与透明mask | 动态图形裁切/颜色/暂停、真实主体跟踪质量、失败明示、后台/低内存/取消/静态封面 |
| T08 兼容输出与全回归 | 01–16 | MomentsSchema、PersonalArchive、WorkPackageCodec、referencedKeys/validateNotebook、JournalExport、全部renderer/近场/数据清理/测试 | 旧备份读、新备份往返/旧读者拒绝、现有分享/取贴/日历/跨页/删除/恢复/回归；原图digest不变 |
依赖 T01→T02/03/04/05基础可并行，T03→T07照片容器，T04→T07调色帧，T02/03→T06，T05可独立推进，T08测试从第一模块同步写，不能最后才考虑。优先P0基础后P1再P2只是同轮内部顺序，独立代码不等待CI。共享文件先按模块合并小提交，避免同文件并行覆盖。
### 4. 几何、素材、排版、Motion 具体实现约束
- Photo：源图正常化方向、真实像素比例A_s，目标内框A_f。cover初始 crop width=min(1,A_f/A_s), height=min(1,A_s/A_f)，围绕旧中心约束；内部pan逆旋转/逆scale映射到源归一化坐标，pinch保持焦点且crop范围合法，最小cover/最大zoom取现有minimumCropDimension限制；改变框宽高重算cover而不是拉伸图；外部width/height沿逻辑340基准，边界和控点共同使用一份resolved geometry。旧固定squareShape无frameAspect仍保持1:1。normalizedMask≤256有限点、闭合、非退化、拒自交、编辑可撤销，不直接覆盖源图；Refine mask单独digest，与模板trim及alpha保持坐标一致，擦除/恢复仅当前实例，保存/分享/归档含必要mask。空框实体不许用假PNG欺骗store，允许保存可填充对象或明示占位状态（新增合法kind state），替换不换ID。
- Decor：完整manifest逐条按能力和资产类型建立索引，保留旧ID/分类兼容，search中英关键词，近期/收藏有界；只对确定缺失且已确认的花、耳机、经典手绘等新增原创矢量；日历b-06/b-07及日期票、音乐、清单等优先检验真实可编辑字段，不重复实现；固定色或字形不强行拉伸，尺寸锁定时等比，解锁支持可拉伸shape和可重排component；文字背景padding参与测量和hit test，阴影/描边外扩纳入fitsPaper，旧样式默认nil。所有层的大小、坐标和导出不另造模型。
- Layout：已有JournalFixedLayout行列为Grid候选/安全回退；Hero选明确主角或面积排序，大小比例有界；Scrapbook有界错落、只在允许重叠时重叠；Editorial组合主次与对齐留白；同一素材顺序与稳定seed确定性生成≤6实际不同候选，以纸面越界/保护对象碰撞硬拒绝，再评估覆盖、留白、视觉平衡与多样性；selected IDs作用域，不动锁定/未选/已写文本装饰，原有间距/留白/重叠有效；失败给可操作拆页建议不自动删/缩破下限；Arrange对齐以包围框或锁定参照，分布≥3，统一尺寸对photo/decor保持已选比例语义，文字不拉伸；原子一次undo。
- Motion：复用配对Live原始still/movie校验、离线导入、原始digest/有效时长；Live Photo目标前景以AV帧或现有中性播放路径呈现，mask/crop/grade同Photo，静音默认、可暂停，后台/离屏/Reduce Motion立即停止/封面；程序动画用本地可复现时间recipe（星光/浮动/轻微闪烁，不改物件本体几何/静态封面），同一可编辑对象。DynamicCutout不可直接调用12帧探针当成成品；从Live关键帧用户选择主体，跟踪/分割每采样帧，结合上一帧IoU、中心/面积和时间一致性匹配，统一原始帧坐标、用所有有效mask共同bbox+padding裁出稳定透明画布，保留真实运动位移而非每帧自动居中；低置信/目标消失提示重选、缩短区间或明确静态，禁止拼接错主体。首版建议用户选择≤3s片段、12fps、≤36帧、长边≤640、派生帧总24MB为初始保护值（必须实测，不是已达性能），按帧/时间戳存有界PNG digest序列及still，缓存只预取邻近帧，后台/取消清理所有临时数据；媒体导入原子，参考计数含收藏/已删页/Undo，失败不遗留；原始Live仍保留，归档限额不放宽，静态work明确只传关键帧。对多主体遮挡、出框、变姿态及离线设备实际样本验收；质量不足记录独立失败，不冒称完成，不阻止其余模块推进。
### 5. 验收矩阵（16个功能ID × 每个三项独立门禁 = 48行逻辑验收；源码实现/已执行测试/文档符合分别以48为分母，待真机项不算执行通过）
| ID | A 功能/正常 | B 异常/边界/持久化 | C 旧行为与横向回归 |
|---|---|---|---|
| ED01 | 所有页面及上下文菜单可达、固定退出 | 空白/切工具/失败状态恢复 | 单/批/阅读原入口、导航/手势 |
| ED02 | 单批原图与取贴、相机/相册 | 拒权/取消/部分失败/重复 | 默认多选、连续同指取贴、来源回溯 |
| ED03 | 旧5+新shape/自由mask/空框填图 | 自交/无内容/取消/Replace | 原图/旧frame、阅读/导出 |
| ED04 | 每个shape框内pan/pinch、旋转 | 极值/Reset/×✓ | 画布双指、外框尺寸、Undo |
| ED05 | 正常实时保存与关闭 | 注入IO/越界/已删对象、Retry/Discard | 不锁dock、不虚假成功、原页持久 |
| ED06 | 8画风9色调+真实动主体/动画/Refine | 取消/缓存/跟踪失败/擦除恢复 | 收藏/Art原图/批量/实例独立 |
| ED07 | Live Photo播放、Shape/Crop/Frame | 离屏/后台/失败/替换 | 静态图及原动态背景 |
| ED08 | 纸材/颜色/图案/静态Live导入 | 引用删除/失败/Reset | 固定3:4、不改前景、复用 |
| ED09 | 素材搜索/分类/组件编辑/新增原创 | 空库/失效收藏/组件值非法 | 旧manifest ID/组件/导出 |
| ED10 | 独立宽高、比例锁、数值/手柄 | 旋转/边界/最小/Reset | 文字不拉伸、纸张不变 |
| ED11 | 统一事务/手势、四类构图候选 | 20次切换/锁定/空间不足/撤销 | 全部旧Layout、密度/留白/重叠、动效 |
| ED12 | 本地备份、分享PNG/PDF/work、资源引用 | 损坏/旧版本/取消/低内存 | 旧备份/跨页/近场、静态封面 |
| ED13 | 局部六调色/预设/强度/收藏 | 0/100、对比、Reset、快切 | 旧滤镜/Art、单批/导出 |
| ED14 | 文字样式预设/字体/描边背景 | 键盘/长文本/中英/字号层级 | 原位输入/高亮/字行距/测量 |
| ED15 | 图层拖排/四方向、多选对齐分布尺寸 | 锁定/数量不足/边界/Undo | 复制/跨页/原图/日历代表/删除 |
| ED16 | 全页六参数即时预览/Reset/对比 | 中性/极值/IO失败/Undo/新素材/重进 | 局部/Art/原图不变、全页锁定视觉、动态/封面/PNG/PDF/备份一致 |
本表每格为一独立验收项（A/B/C），其子检查全部满足才通过，不给半分；实施若发现更细历史有效项，另列回归清单全覆盖，不用48的通过率掩盖其失败。现有所有有效MASTER及MF r4/V31/Capture First/Art/模板/素材要求保持；用真实UI路径而非仅构造store对象，单测+UI+像素+归档+失败注入，自动/真机/未执行分别记证据。性能门槛沿用现有Q07/Q08/Q09，不降低；真机至少固定3:4 1/3/6/12混合素材、20次面板/拖拽、动态背景+动态前景、不同系统字号、中英、Reduce Motion；记录真实设备与SHA。
### 6. 下一轮完整交付执行契约
用户不需要再批准已确认设计或逐模块指挥。开始时只做必要的实时HEAD/分支迁移状态/租约/现有代码差异核实（不是再发一版分析），读取本节，按T01–T08同轮尽最大可执行范围集中编码、自测、逐模块原子[skip ci]提交、维护48项+旧功能保全检查表；不每个功能跑CI/发包、不因独立旧CI等待而停写业务。迁移未完按runbook先推进真实门禁/合并，其他Agent正在持有租约则安全协调、不覆盖；客观迁移/权限/环境/会话工具限制不能伪称解决。禁止删除测试、降断言、假造设备或命令执行；编译/测试仅真实工具结果算。全部批准范围实现并通过可执行三维核对后，冻结精确SHA；共享渲染/存储/路由改动用[ci:full]，同轮触发内部TestFlight请求（不因CI尚红而阻塞，确认数据安全缺陷例外），回读run及正确候选；若仍有未完成或明确数据风险，不打包冒充整批。CI失败按真实日志修复、验证；Apple可测试以精确build资格证据。报告代码实现、自测执行通过、产品符合各自分子/48、旧功能回归、CI与TestFlight真实状态、未通过/未执行/阻塞及最少用户验收路径。若因客观限制无法完成，持久化具体未完成ID、源码SHA、真实阻塞及下一个可执行动作，继续所有独立项，不把完成方案或一次提交算整批。无自动下一轮或后台承诺；本轮仅设计。原始新增诉求映射：全局基础调色→ED16；一次性技术方案→r5第0–5节；下一轮集中开发、不反复分析/催促→T01–T08与第6节。

## 已确认 r4 产品基线（与 r5 冲突时以 r5 为准）

## r4 真机竞品录屏驱动的产品设计（2026-12-11，待评审）
本节优先于历史 r1–r3 冲突处。用户提供美图秀秀约 144.48s 录屏，本轮按2秒抽帧全时段检查，并放大关键工具区；13张关键帧及12个模块的对照、全景、菜单交互演示在本轮本地 HTML 评审页中。仅源文件在用户侧，不将私有录屏/截图入 GitHub，不复制竞品商业素材。抽帧不能证明每个中间手势、每个未打开功能、每个素材或最终保存行为；录屏内未验证取消是否回滚所有变化、AI实际输出、动态导出，轻颜/Zinnia沿用前期公开证据，不冒充本轮实测。基线 integration/ios-v1 @6fe0e3a5e878e69aee7ac9ca091204a3139951b6，PR9未合并；仅协调文档变更。

### 录屏证据地图（真实观察，不把设计建议冒充竞品行为）
| 时间 | 观察到的一级/二级/功能形态 | 取舍 |
|---|---|---|
| 00:08–00:20 | 主编辑器下方横滑一级，美图配方/编辑/调色/滤镜/消除笔/文字等；编辑→裁剪/旋转/矫正/扩图/尺寸，比例预设、刻度、翻转；底栏×/✓；扩图单独开始扩展 | 拟复用固定层级与退出；不引入AI扩图、全页比例变更 |
| 00:20–00:32 | 调色→光效/色彩/细节/光影；参数横排、单滑杆、复位；亮度、对比度、曝光、色温、色调、HSL、去灰、褪色、颗粒、色散、暗角、自然光等 | 共用现有艺术颜色处理，优先六项基础；不堆专业参数 |
| 00:34–00:38、00:44 | 滤镜分类、收藏/管理、搜索、缩略图、强度滑杆、自动校色；底部调色/滤镜并列 | 真实效果预览、强度、收藏；普通参数非每次Apply；不做AI自动校色首批 |
| 00:40 | 消除笔经典/无痕移除/自动消除/复制修补；选区、涂抹、范围、开始移除 | 不做AI消除；贴纸局部修边独立评估 |
| 00:50–00:54 | 文字→花字/动态Live/样式/字体；网格素材；样式颜色、字号、透明度、粗体、拼音、斜体、下划线、删除线；画布直接显示文字与控点 | 视觉化已有文字预设，文字仍可编辑；不盲目引入拼音、动态字、删除线 |
| 00:56–01:06 | 贴纸→精选/动态Live/专辑/编辑；搜索、最近、热门、VIP、主题、网格、导入；动态星光/雪花/节日素材 | Content保留私有收藏；装饰素材分类/搜索；动态装饰不等于真实动态主体 |
| 01:08–01:18 | 边框→搜索/热门/IP/主题分类；实际作品缩略图 | 现有相框视觉化；空框填照片参考Zinnia而非本录屏 |
| 01:20–01:34 | 涂鸦手动绘制/一键涂鸦、画笔素材/颜色/粗细；马赛克素材/笔刷/智能/框选；标记→圈选/放大镜；预设直线/波浪/空实心矩形/箭头/圆，实际红线画到画布 | 保留现有可编辑线条，补实用预设；自由笔迹引擎、马赛克暂缓 |
| 01:36–01:46 | 智能优化（人像/食物/场景/静物）；抠图→选区/编辑，精准抠图/分区抠图/画笔/智能画笔/橡皮擦/导入图片 | 本地原图取贴与主体修边强化；不跟随AI能力 |
| 01:48–02:08 | 背景→颜色/图案、比例、图案网格、导入，前景缩放/位置改变，选图后背景即时出现 | 保持固定3:4与Paper唯一来源，不将背景操作自动重排前景 |
| 02:10–02:24 | 拼图→模板/拼接、比例分类、布局线框、空槽、添加图片、高级编辑；选布局画布即时变化；返回主编辑器还可继续工具 | 同一Layout里做真实构图候选，不恢复独立模板、不复制长图拼接 |
主结论：录屏能确认进入工具时面板出现、二级标签切换、画布预览、固定×/✓；不能说完全没有确认。我们需要区分普通属性即时保存与真正草稿确认；不是所有面板都强制Apply。也不能说竞品面板都严格同一方向上拉，实际不同工具有不同高度与暗色画布，借鉴语义与稳定结构而非照搬视觉。

### 1. 功能点（纵向）：最终体验候选与技术落地
**统一交互协议 ED01/05/11：** 固定顶栏返回/页名、多选、Undo/Redo、删除页/Done（现有保留）；无选中底栏沿用 Content/Layout/Style/Share，顺序/首屏待原型验证，Art 不抢占 Share。单选工具按对象提供，一级任务→二级能力→三级预览/参数。面板高度按属性/素材两类稳定停靠，素材抽屉可展开，内部滚动不带动纸面；切二级不重建画布、缩放/选中/焦点不跳，普通面板使用返回/收起（固定命中区），无Apply；选择状态回到同一对象。真正未提交操作才有×/✓（Crop/自定义mask/Refine草稿；异步Art生成须可取消、失败重试，成功原子持久化）。素材多选 Add 是新增对象的确认，不叫Apply。点选普通属性即时预览并持久化，滑杆高频预览、松手一次commit/undo；关闭时先结束当前滑动而不是另一次写入。失败保留上次持久化值，清楚原因，Retry/Discard/关闭有效，不全局锁死；数据安全时禁止伪成功。切工具/退出/后台取消旧预览任务，未提交草稿明确处理。以现有 EditorV3Session、EditorV3Panel、store history为基础抽取 PanelHost、EditTransaction、capability注册；同一属性定义、默认、值域、preview、commit、reset、显示条件，单/批量同逻辑。普通态双指纸面，裁切态双指内部图，控点归对象，持有取贴优先；点击空白清选择，不把所有空白点击都当Paper。20次切换与失败注入，真实设备验证流畅。
**ED01/02 Content：** Stickers默认多选，保留全部、默认、自定义分类、搜索、排序、近期、网格、扫选、收藏拖入、空态；Photos和Camera现有，Camera收为Photos内明显快捷，不影响全局+相机；Photos明确原图/取贴分支，单图直接保留原图或进现有取贴，批量可选原图/取贴，原照片角落复用；新增 Motion类别；Text可直接输入或选可编辑预设；Decor有可展开网格。托盘搜索显式、近期直达，切类别不意外丢选中或滚动状态。复用 PersonalRoot collection/importPhotos/beginTrayCapture 与 capture controller；不增加第二套图库/取贴引擎。
**ED03/04/05/10 Photo：** Crop/Shape/Frame/Filter/Adjust/More；现有Shape 5种、圆角、6个Frame、Replace、Free/比例、Rotate/Flip（如适用）及精确变换保留；补花/椭圆/显式圆角/自由闭合轮廓，空框填图作为后续候选。Shape即时预览保存，调整取景直接可达（或双击），Crop草稿×/✓、Reset；单指平移/双指缩放，框固定，保持cover且旋转逆变换正确。独立框宽高锁及解锁、边控点、数值，源图不拉伸；Replace保留ID/位置/层级/框/视觉属性。先复现真机保存失败与失效按钮，记录 store 错误（边界/对象/IO/触摸）；源码存在不判通过。PersonalLayer可选frameAspect及现有crop，统一Geometry/PaperPhotoArt/static renderer、验证和归档。非Original squareAspect历史兼容；原图digest不变。按每种mask、旋转、恢复、替换、退出、重入、导出验收。
**ED13 Filter/Adjust：** 保留Original/Soft/Vivid/Mono原有预设，新增可审查的主题预设和真实用户图缩略图、最近/收藏、强度、按住前后对比。现有亮度/饱和保留；复用 ArtStudioColorGrade 六参数（亮度、对比、饱和、色温、Tint、Fade）而不是另造内核；预设效果和手动调色分层，切预设不覆盖手动，强度0无预设/100全预设，Reset分别作用。Opacity/Shadow保留，统一公共属性。静态/动态/单批共享定义但动态帧性能需实测，alpha、色彩空间、旧字段兼容、阅读导出同效。HSL/曲线/AI光影/高级细节暂缓。
**ED06/11 Art/Sticker：** Outline保留原五描边、颜色、线型、宽度、间隙，Effect保留阴影与opacity，Flip、Copy、Lock、Precision、Rotate、Copy/Paste style、Calendar、Original、Move、Copy day、Deselect/Delete不丢。Art现有8画风+Color only/Original、9色调、6调色字段、单贴/收藏/页面批量，改用真实低分辨率效果卡而非纯文字，高清异步有界并发、cache key=source+recipe+size，快切取消旧任务，明确渲染进度、错误、恢复原图；从Sticker/Style/Stickers/多选均可达，页级Art快捷作为实测候选，不改一级Share。Refine（后续候选）仅非破坏局部擦除/恢复、笔刷粗细、缩放、Undo/Reset，不做AI消除；不影响收藏中其它实例。
**ED14 Text：** Content/Text直接写或选择视觉预设 Title/Body/Caption/Handwritten/日期候选，预设仍是可编辑文本；Edit/Font/Style/Color/Align/More；所有现有字号11–36、设备字体/搜索、颜色/高亮/背景、粗斜下划、Fit/对齐/字行距保留；真实文字字体预览、最近/收藏，字行距易达；描边/阴影、背景圆角/边距/透明度候选，测量与静态导出需一致，富文本/拼音/动态字不首批。沿用JournalTextMetrics/PaperObjectArt；键盘不遮工具，保持文本层级。
**ED09/10 Decor：** 先清完整asset-manifest再确定缺失；已有5基础形状及VectorKit四分类，日历b-06/b-07、日期、音乐、清单、tracker、计数、进度、色板、词典等真实组件。按 Shapes/Frames/Calendar/Labels/Everyday/Hand-drawn/Lettering 等可搜索类别映射，不改原assetID。区分装饰图、可编辑组件、可填充相框；大缩略图/展开抽屉/近期/收藏；先找耳机/花，缺再原创补。选中Style/Color/Size/Stroke/More，按capability显示日期、文字、数值、颜色/线型/宽高；基础图形宽高、线箭头、圆角、填充保留；kit图标默认比例锁，允许适用对象解锁，日历重排容器而非压扁字。保留原分类/素材及历史引用。
**ED08 Paper：** Style内Paper唯一背景设置；明确快捷指向同一面板。保留三纸材、十色、Ocean/Forest、静态导入与Live背景、Original及既有长按播放；优化纸材/颜色/图案/我的背景/Live分类，复用色板HEX/最近颜色，背景更换不改变前景，不引入第二个全页比例入口，固定3:4。引用管理与still/movie保全，删除素材不得损害已用页。
**ED11 Layout：** 保留当前统一入口、空页先选内容、最多6候选、Try another、间距/留白/重叠、锁定保护；现有JournalFixedLayout主要行列，拓展Grid/Hero/Scrapbook/Editorial构图候选及真实素材预览，选定范围、视觉层次/主角/候选去重、边界和碰撞，原ID/层级、已写文字/装饰、手工调整和锁定保持；空间不足给明确调整/拆页建议不自动丢对象，不复活独立模板与任意纸比例。1/3/6/12混合素材、锁定、一次撤销、重入与静态导出真实对照。现有布局算法作候选/回退，旧已批准视觉资产复用。
**ED07/06/12 Motion：** Motion→Live Photo/Animated Decor/Dynamic Cutout。现有背景still/movie可复用，前景Photo同shape/crop/frame/filter、暂停/播放，静态封面；程序化动画装饰星光/微浮等可预览，不能冒充真实主体；真实Live主体跟踪仍技术探针，先评估透明轮廓稳定、帧率/性能、取消/失败转静态需用户确认。播放可见/前台/Reduce Motion适配，有界解码，原始资源、归档引用与静态导出保全。GIF/普通视频及动态导出另评审，静态导出明确封面。
**ED15 Arrange与通用：** 现有缩略图层级Front/Forward/Backward/Back、锁定、复制/删除、精确变换、跨页等保留；增加图层拖排（仍保留四快捷）、多选左右/居中/上下对齐，横竖等距（3+），尺寸统一（宽/高）候选；锁定对象不移动，边界预检、一次事务/Undo，Mixed明确。Group/可编辑组合收藏为后续独立候选，不flatten。More完整迁移低频动作，高频原图回溯与取贴不埋。Share仍图片/PDF/发送可编辑作品/近场/备份全链，保留阅读入口。

### 2. 用户路径（端到端）
- ED01/02/09：进入同页编辑→Content选择真实素材/原图/取贴/装饰组件→添加/拖放→继续添加或同对象编辑；返回原图连续取贴与原滚动上下文不丢；取消/权限/空库/加载失败明确恢复。
- ED03–05/10：点照片→Shape选星/邮票等即时生效→调整取景→内部拖/缩→✓；×恢复本次草稿，普通收起保留效果。宽高独立→Replace→原框仍在；失败有退出、重新尝试与数据验证。
- ED13/06：点媒体→Filter/Art视觉预设→强度/调色→普通值即时保存，生成任务仅成功持久化；原图/Reset/前后对比；切对象、取消和批量失败不误写。
- ED14/09：Text预设/直接写→编辑字体样式；Decor搜索日期/日历/耳机→插入→改真实内容/尺寸；继续操作纸面不必回主页面。
- ED08/11/15：Style/Paper选背景不改变对象；Layout选构图、调参数或多选Arrange→回同页继续手动调整；锁定、混合属性、Undo/Redo不回退。
- ED06/07/12：Motion选类型→本地选择Live/动画/真实取贴→预览→入页→与普通照片/贴纸同编辑→退出重进、静态封面、分享；失败不生成孤儿对象。全部旧输出保持。
### 3. 产品统一性（横向）
- ED01/05/11 全部面板统一入口/返回/草稿/事务与手势所有权；普通属性不伪装异步任务，不新增平行编辑器。
- ED03/04/10/07 共用框/内部媒体/变换/渲染；动态不是另一种编辑器；纸张仍固定，Photo独立比例。
- ED13/06/14/09 同类预设预览、颜色、opacity、尺寸、Reset、收藏、可编辑语义一致；单/批量capability同源；现有全部配方与字体/资产ID保持。
- ED02/08/12 共用本地内容寻址、原始素材、引用/归档/静态输出；不新增云服务，不复制商业素材；UI英文/中文统一。
- ED15/11 选中、锁定、层序、对齐、布局、撤销都走同一事务，旧功能逐项old path→new path→测试；实际真机录屏和性能是最终放行依据。
### 实现优先级与保全门禁
先P0交互协议/现有故障/框内取景/尺寸解耦，再P1创作质量（素材发现、原有组件、Art预览、六参数调色、文字预设、构图、Arrange效率），再P2新增空框/Refine/动态前景等按可行性；不删除原有功能，不新增重复入口，先验证已有实现是否完善；新增范围待用户批准，原已批准故障继续修，不等待本稿。关键决策自主拟定：保留Share一级；Art作为现有路径+候选快捷；普通面板用返回/收起而不是把×误用为保存；仅明确草稿有×/✓；底栏不改成竞品纯单张修图导航；现有布局作为fallback。实现前补 asset manifest 完整清点、历史已批准验收项全量迁移与真机故障复现；源录屏仅抽帧、未真实操控竞品，不能承诺全量精确复刻。用户审查重点是最终产品全景与作品效果，技术细节由研发承担。本轮无产品代码/CI/TestFlight变更。

## 历史 r3（与 r4 冲突以 r4 为准）

## r3 深度审计：先还原 AS-IS，再设计 TO-BE（2026-12-11）
状态：审计与设计修订，尚未批准新范围。r2 的一级 Art、工具重排等均为候选，不是实施指令；本节优先于旧修订。基线 PR #9 integration/ios-v1 6fe0e3a5e878e69aee7ac9ca091204a3139951b6（open）。不改候选、不抢租约、不发包。目标：让用户快速做出愿意保存与分享的作品，并在重复记录中积累自己的素材。不能保证爆款，需以实际体验与留存验证。
证据定义：A=官方操作文字/版本说明；B=第三方历史操作资料；S=精确 SHA 源码路径与分支；D=已批准产品文档；U=用户真机反馈；V=真实设备操作验证（本轮无新增 V）。源码存在不是通过。官方美图教程附图直接请求失败，图片搜索得到的多为旧版/桌面/第三方图，未用作最新 iOS 布局证据。轻颜最新完整菜单不可核实；禁止伪造全量截图或顺序。以下盘点覆盖相关已取证模块，不宣称三个 App 的全部功能、每项素材或真机交互都已核验。资产清单 manifest 的具体文件未读取，不能声称 187 项全部可用或耳机一定不存在。
### A. 竞品实际入口、能力和素材
美图秀秀（A，2025年官方教程，非最新 build 全菜单）：
- [贴纸 2025-08-08](https://www.meituxiuxiu.com/zh-Hans/academy/stickers)：首页→图片美化→相册→底部贴纸→精选/AI生成/专辑/编辑。精选混合风格、流行元素，专辑按主题；编辑选中贴纸→擦除、混合、透明度、旋转、长按图层排序；✓后右上保存。取舍：素材分类+直接预览+独立编辑；AI生成不做；擦除/恢复用于自取贴纠边，混合模式暂缓，不能误称它是已存在功能。
- [拼图 2025-07-29](https://www.meituxiuxiu.com/zh-Hans/academy/puzzle)：首页→拼图→多图/视频/Live→海报/模板/拼接/自由。海报按版式，模板有配方，拼接横/竖/去重/台词，自由支持移动缩放旋转重叠、点背景挑选或导入。所有模式长按改顺序，点单张尺寸/滤镜/调色/替换；右上保存。取舍：有设计的候选、多图媒体组合、背景直达与单图再编辑；不恢复独立模板模式、不复制长图拼接和外部纸比例。
- [文字 2025-08-05](https://www.meituxiuxiu.com/zh-Hans/academy/word)：图片美化→底部文字→样式/字体/素材/文案。样式颜色、描边粗细/透明度、阴影、发光、背景透明/圆角/边距、对齐/字行距；长按字体收藏；点素材可改文本；长按文本局部独立样式；✓保存。取舍：先用可改的标题/日期/注释素材再微调；普通文字样式补齐，分段 rich text 与外发光暂缓（跨编辑、测量、导出复杂度）。
- [滤镜 2025-10-16](https://www.meituxiuxiu.com/zh-Hans/academy/meitu-filters)：图片美化→底部滤镜→主题合集、长按收藏、管理批量收藏、同主题批量预览，胶片/萌物等主题。取舍：照片与 Art 预览用用户实际素材、收藏配方；避免纯文字菜单；不直接复制素材。
- [调色 2025-10-30](https://www.meituxiuxiu.com/zh-Hans/academy/color-adjustment)：底部调色→光效（亮度、对比度、曝光、高光、暗部等）、色彩（饱和、色温、色调、褪色、HSL、曲线等）、细节（锐化、清晰度、颗粒、暗角等）及其他专业模块。优先本地共用六项已有艺术调色参数；曝光/高光/暗部等需单独评估，不追求全参数。
- [Live贴纸 2025-10-09](https://www.meituxiuxiu.com/zh-Hans/academy/live-stickers)：图片美化→贴纸→动态Live；花瓣、星光、爱心、律动边框，部分动态描边可调整粗细/距离。与真实 Live 主体抠图不同；本期可独立评审轻量本地装饰动画（不替代真实动态取贴）；真实动态导出方式尚无本轮验证。
- [涂鸦](https://www.meituxiuxiu.com/zh-Hans/academy/brush)、[基础美化目录](https://www.meituxiuxiu.com/zh-Hans/academy/category/beautification)：涂鸦、马赛克、相机及视频等另有工具；自由笔迹、复杂马赛克、视频时间轴暂不作为首批。
轻颜（A+B，区分拍摄页与修图页）：
- [App Store](https://apps.apple.com/cn/app/id1375390276) 当前介绍侧重场景灵感与拍摄；[历史版本记录](https://apptopia.com/ios/app/1375390276/about) 有风格收藏、滤镜+构图、亮度/对比度；[历史操作图文](https://jingyan.baidu.com/article/4853e1e5ca8edd5908f72646.html) 拍摄页底部修图/风格/美颜/滤镜，选风格与调强度；[第三方修图说明](https://www.pconline.com.cn/ask/715966.html) 描述美容/滤镜/调节/贴纸/文字，仅线索，未交叉验证当前精确顺序。
- 参考预设选择→实时强度→微调→收藏，不参考社区、人像美容、不假称当前轻颜已经逐入口验证。
Zinnia（A，2026官方资料）：
- [1.44](https://support.pixiteapps.com/hc/en-us/articles/48375608462099-Zinnia-1-44) Studio 托盘可变高度、搜索、模板；[1.45](https://support.pixiteapps.com/hc/en-us/articles/50213192002323-Zinnia-1-45) 顶部 Shapes→边数/填色/描边/宽度、网格行列/间距、记住上次属性、页面吸附网格。
- [1.48](https://support.pixiteapps.com/hc/en-us/articles/53980873119507-Zinnia-1-48) 对象下方悬浮工具栏、最近工具、More、可固定位置；背景点击进入颜色、取色；[1.49](https://support.pixiteapps.com/hc/en-us/articles/56690997681555-Zinnia-1-49) 透明度大触摸区域、行间距前置。Moments 固定底栏目前不应贸然换悬浮（遮挡纸面、与手势冲突）；借鉴上下文、最后使用和可发现性。
- [Import Photos](https://support.pixiteapps.com/hc/en-us/articles/32296596364051-Import-Photos) 顶部 Photo→相册→入页；Studio→Frames→空框→点中心填图；点 Photo→Crop→拖取景；Edit→Replace/Remove。采纳照片先选/相框先选两条路径共用容器。
- [Create Stickers](https://support.pixiteapps.com/hc/en-us/articles/32297292994067-Create-Stickers-in-Zinnia) 顶部绘画或 Studio→组合素材→长按套索→Group→选中→Favorite（可在 More）→Studio Favorites。组与可复用组合为中期候选，先不 flatten、不得丢子层；手绘笔刷非首批。
- [日期组件](https://support.pixiteapps.com/hc/en-us/articles/32296566847123-Customize-the-Text-of-an-Auto-Date-Calendar-in-Zinnia)、[官方帮助目录](https://support.pixiteapps.com/hc/en-us/sections/27853344130963-How-To) 日期、导入素材、组合/取消组合、导出等。先完善已存在 Moments 组件，不重做。

### B. Moments 现有 AS-IS 完整关键入口树（S，非真机结论）
所有源路径均相对于 moments-personal/App/，可在 [精确基线树](https://github.com/EvieHe/moments/tree/6fe0e3a5e878e69aee7ac9ca091204a3139951b6/moments-personal/App) 核查。历史意图以 MASTER-ACCEPTANCE、MF-20261210-01 r4 最新已批准范围为准，不能复活退休模式。
- Root 3039–3110：顶部 Back/页名；编辑时多选、Undo/Redo、Delete page、Done；阅读态 Edit、Share、More(Auto layout, Send work, Export PDF, Delete journal)。编辑选中、文字输入、crop、持有贴纸、多选是不同状态；Root 4084–4184 底部横滑 dock、原图缩略图、草稿失败会 disable dock；须避免手势遮挡。
- 未选中 Root 4310–4330：Layout / Style / Content / Share（不是已存在的一级 Art）。Layout 空页触发 sticker 托盘，非空媒体直接 panel；Content 默认多选。
- Content Root 490–550、2383–2700、2813、6430–6500：Stickers/Photos/Camera/Text/Decor；贴纸分类、All、最近使用、按名字/日期/页名搜索、排序、网格密度、扫选、全选、批量；托盘搜索在 More、空态相册/相机；Photo 选择单图进入原图预览（Keep photo/取贴），多图进入批量选择（已有 Keep raw/取贴分支）；Camera 同入口；新文字直接入页；Decor 关闭托盘打开库。全局相机与每日生成独立保留。不是新增 Photos 或原图/抠贴能力，而是改其可发现性和路径。
- Layout PageLayoutPanel 全文件、JournalFixedLayout 33–133：实际媒体候选最多6，Try another、Allow overlap、Spacing(0–1)、Margin(8–48)，采用可移动 photo/sticker 行列组合、相对 scale/angle/order/ID 保留、共同缩放、避开文字/装饰/锁定物件；不足则报空间不足。候选是 rows/columns，不是丰富杂志构图。预览异步逐候选但源变化重算；slider on end 才提交。无可靠样式分类/主角选择/局部所选布局 UI 证据。不能拿旧7模板/8版本/6排版历史能力当当前可达。
- Style PageStylePanel 102–342：按目标是否存在展示 Stickers/Text/Photos/Paper/Decor，Look enum 存在但明确过滤。范围全页或选中、锁定排除、Mixed。Sticker：Art、原五描边/线型/颜色/宽度/间隙/阴影/透明度；Text：Title/Body/Caption/Handwritten、Sans/Serif/Mono/Handwritten、字号+/-、粗斜下划线、颜色/强调、对齐/字行距；Photos：Shape、Frame、圆角、亮度/饱和/边框/颜色/透明度/四滤镜/阴影；Paper：Fine/Rough/Frosted、10色、Ocean/Forest（3:4）、Import、照片/Live 资源复用、长按预览、Original；Decor：颜色/透明度/线型。普通属性实时持久、滑杆结束一次提交；需验收失败恢复。
- 单选 Sticker Root 4291–4298,4794–4840 + Inspector 385–424：Outline(Original/White/Cream/Ink/Paper card；None/Solid/Dash/Dot；宽1–6、gap0–12、自定义色)、Effect(无/Soft/Raised 阴影、opacity .15–1)、Art、Select、Flip H/V、Copy；Arrange、Lock、Precision、Rotate+15°、Copy/Paste style、Calendar代表、Original、Move/Copy day、Deselect/Delete。无可见局部 mask 修复/混合工具证据。
- 单选 Photo Root 4300–4306、4335–4537 + Inspector 425–475 + Geometry 3–8 + Store 82–97,180–220：Crop(Original时 Free、1:1/4:3/3:4/16:9、Reset、Cancel/Done、pan/pinch；非 original 无框控点)、Frame(Original/White edge/Polaroid/Vintage/Film/Tape，Rounded enum 保留但不在 selectable)、Shape(Original/Square/Circle/Star/Stamp，除Original固定正方形；矩形圆角)、Adjust(Light -0.25..0.25、Color .0..2、Opacity、Filter: Original/Soft/Vivid/Mono、Shadow)、Replace(复用相机路由)、Arrange、Copy、Lock、Precision、Original、跨页、Deselect/Delete。真实用户报告 shape保存、裁切异常（U）；Root 4845–4899 catch 仅标 failed，Retry/Discard、关闭受阻；Store.update 2083 找不到对象会直接 return，须查是否虚假成功。不能把猜测当实际根因。
- 单选 Text Root 4265–4279 + Inspector 268–384：Edit、Font（中文优选/设备字体、搜索、字号11–36、四预设）、Color（色板、自定义颜色/HEX、最近颜色路径）、Style（B/I/U、Highlight/Background）、Layout（左中右、Fit text、Letters/Lines）、公共操作。单选与整页重复；现有字体预设藏 Menu；不宣称没有预设。
- 单选 Decor Root 4281–4289 + Inspector 476–537：Style（组件日期/数字/文本、圆角、曲线弯曲、填充/描边、opacity）、Color按素材可编辑性、Stroke（线型/宽/间隔）、Size（普通 shape Width/Height/Equal sides；kit仅Scale）、公共操作。独立外框与 mask不同模型。
- Decor 库 VectorKitLibrary 全文件：Shapes(五基础 Frame/Curve/Circle/Stamp/Star)；Editorial/Food & Weekly/Shared；All/Decor/Lettering/Components；横滑双行78×48卡片，按支持字段过滤；无搜索/收藏/最近的可见代码。VectorKitBundle 以 asset-manifest 和可编辑字段匹配判定；Geometry KitComponentSpec 224–276 确认日历 b-06/b-07、日期票 a-31/dateLine e-17、周范围 b-05、tracker b-08、checklist b-09、计数 b-10/11/12、进度 a-20、音乐 c-19/d-24、色板 d-28/e-09、词典 d-16，以及 rename/retry UI 组件。需审查这些 UI 样式是否误作为手帐素材暴露；不删除已用素材 ID。未读取完整 manifest，耳机、手绘素材具体可见与数量待核。
- Art StickerArtKernel 1–61 + StickerArtRecipeControls 5–95 + CanvasStickerArtReview：8种 drawingCases=Oil Pastel/Soft Crayon/Retro Gouache/Minimal Line/Hand Draw Ink/Colored Pencil/Watercolor/Wax Crayon；Original、Color only；9色调=Warm Bread/Quiet Diary/Forest Studio/Natural/Cream Linen/Dusty Rose/Olive Mist/Blue Hour/Monochrome；六微调=Brightness/Contrast/Saturation/Temperature/Tint/Fade；调色复位、选择全/取消、预览、Apply/Cancel/Try again、缓存、原图恢复。当前风格控件主要文字 chip；不可直接确认视觉/性能。页面、单贴、收藏批量共用 recipe。真实用户曾报告生成持续转圈（历史 U，当前状态须复验）。
- 多选 Root 4590–4680：顶部及贴纸工具 Select，缩略图/计数/全选/取消、Style、Art；范围可包括非贴纸，Art只选贴纸；无 Group/批量对齐分布实际 UI 证据。Arrange Root 4538–4587：逆序缩略图、选层、Front/Forward/Backward/Back；非拖拽重排。单选直接操作很多，Copy style 仅 sticker，跨页/代表贴纸必须保留。
- 收藏/详情 Root 2383–2700,5663–5802：创建/重命名/删除分类、导入、搜索/最近/时间/网格、批量选、发送/分享、详情艺术/描边/背景/原图构图/恢复默认/重命名/放入今日或指定手帐/查看来源和引用/继续取贴/移出收藏（既有页保留）。不能重做第二个收藏系统。
- 输出 Root 3039–3110,3255–3278：图片/PDF、发送可编辑作品、静态关键帧资源；动态背景 PaperBackgroundAsset 已有 still/movie、配对 Live 与回退；DynamicStickerFeasibility 明确只实验，无生产动态主体入口；PersonalLayer 仅4种 kind，无动态前景资源字段。实际用户报告背景可体验（U）。
### C. 逐功能差距、取舍与可执行落地（ED01–15 原 ID；新增候选标 A/B/C，不自动批准）
| 子ID | 竞品路径/细节 | Moments AS-IS | 缺口与决策 | 验收/实现要点 |
|---|---|---|---|---|
| ED01.1 | 美图底部按任务；Z Studio | Content 5入口，Photos/Camera已存在 | 完善，不重做；保持默认贴纸，Photos显式原图/取贴，Camera快捷不丢；Motion独立 | 两种单/批导入、取消零写、保留原全局+ |
| ED01.2 | Z浮栏 last used/More | 横滑 dock 很长，选择改变会重置 | 先按对象任务频率核验，不盲目改成More或悬浮；公共动作固定分类，保持选中和滚动焦点 | 窄屏常用操作不需横滑；低频2步内，原动作逐项迁移 |
| ED01.3 | 美图专辑/精选、Z搜索 | 分类/最近/搜索已存在；托盘搜索藏More | 将搜索可见，最近+分类快捷；保留原范围和扫选 | 空库/无结果/取消/切分类选择行为明确 |
| ED02.1 | Z顶部 Photo直接插入 | 单图先原图，Keep photo；多图已有两分支 | 将选图后“保留照片/取贴”用可视化明确表达，尊重自动记录与独立入口；不是新建重复流程 | 原图导入最少步骤；多图分流保持；导入原图可继续取贴 |
| ED03.1 | Z空框填照片 | Photo先导入再Shape；Frame为样式 | 候选A：添加空框→填图，与原有图后选形状共用框/内容模型 | 空框可移动与取消、点击填图、替换保留框；无空对象误保存 |
| ED03.2 | 形状切片 | 5 shape + 矩形圆角 | 新增花、独立圆角/椭圆、自由闭合 mask；不重做已有星邮票 | 原图保留、重进/导出一致、自定义取消 |
| ED04.1 | Z选Photo→Crop→拖图 | pan/pinch已编码，U失败 | P0：真实复现/修复；在Shape预览下给“调整取景”直达，双击可选；框不动，内部移动/缩放 | 每个mask+旋转对象、最小放大不露底、✓/×/Reset/撤销 |
| ED05.1 | 美图确认/退出语义 | shape立即提交，failed proposal锁dock | P0：记录store错误，区分边界/对象删除/IO/遮挡；正常即时保存、失败恢复不锁死 | 注入错误及用户真机步骤；Retry/Discard有效、无虚假成功 |
| ED10.1 | Z形状边数/填充/描边 | 基础宽高；kitScale；photo固定square | 外框尺寸与源裁切解耦，宽高锁/独立手柄/数字精调；矢量按能力，日期组件重排而非拉伸 | 宽独立变高、比例锁、导出、锁定回归 |
| ED13.1 | 美图主题滤镜/批量预览/收藏；轻颜强度 | 4个亮度/饱和预设在Adjust中；Art有9个色调 | 先共享 Art 颜色配方（非破坏普通照片），用户图预览、强度、长按前后对比、收藏；避免滤镜和调色重复覆盖 | recipe与手动参数分层，切滤镜保留手动项，0=原预设，100=完整效果，重入一致 |
| ED13.2 | 美图光效/色彩/细节 | 照片2参数，Art有6项 | 新增对比/色温/色调/褪色复用；高光暗部曝光作为候选后验；HSL/曲线/AI局部暂缓 | 同一色值/同一renderer，静态/动态回退，单选/批量相同；性能与色彩验证 |
| ED06.1 | 美图Live装饰动画 | 无生产动态前景 | 真实Live主体与动画装饰分开；后者是候选A低成本优先实验，内置原创星光/微浮/闪烁/描边等，不假冒真实动作 | 可预览/暂停/Reduce Motion，静态封面，参数可撤销 |
| ED06.2 | 无同类已证实真实取贴 | probe仅12样本 | 真实主体跟踪为较高风险专项，Live选主体→跟踪→确认/失败降级，不把探针发布 | 宠物/手/物品透明轮廓稳定、耗时/内存实测 |
| ED07.1 | 美图混拼照片视频Live | 背景Live有配对资源，前景缺 | Motion→Dynamic Photo，首版Live；保持与Photo同形状/框/取景 | 全路径播放、暂停、替换、静态封面、归档；GIF视频另评审 |
| ED08.1 | 美图自由拼图点背景；Z点背景取色 | Style→Paper十色/3纸材/Ocean Forest/导入Live | 快捷点背景只能指向同一Paper；加入色轮/HEX/最近配色候选（已有通用颜色组件）；背景素材库按纸/图/Live分组 | 点空白取消选中优先，二次明确背景操作；不破坏空白手势 |
| ED08.2 | Z背景可重复使用 | 已导入still/movie库 | 增加管理/重命名/删除引用保护候选B；不要因重复背景导入堆资源 | 已用页永不被库删除破坏，封面与导出一致 |
| ED09.1 | Z Studio分类/搜索/伸缩 | Decor四分类、双行小格，无搜索 | 首先重组现有素材：Shapes/Frames/Date&Calendar/Labels/Hand-drawn/Everyday/Lettering；按现有 manifest映射，不复制素材；可扩展抽屉、搜索、近期/收藏 | 已有 asset ID 可检索并放置，原分类兼容；查缺耳机/花再补原创 |
| ED09.2 | Z可改日期/清单/网格 | b-06/07日历等已实现字段 | 先完善真实日期、月切换、编辑和比例；日历/音乐/清单作为重点，不重复造日历；网格/箭头候选B | 当前页日期、可编辑、阅读/导出、无压扁文字；组件可见性实测 |
| ED14.1 | 美图素材/文案/字体收藏 | 四文字预设藏Menu，设备字体搜索 | 先展示可编辑视觉预设 Title/Caption/Date/Note；字体预览实际字符串、最近和收藏 | 中英文、字号层级、插入/替换不丢原文本 |
| ED14.2 | 美图描边/阴影/背景透明圆角边距 | 粗斜下划、高亮背景、颜色/对齐/间距 | 按真实手帐价值补文字描边/阴影、背景padding/radius/alpha；rich text、外发光暂缓 | render/read/export一致，文本测量边界、放大、撤销 |
| ED14.3 | Z行间距前置 | Letters/Lines藏菜单，字号+/- | 统一 Text 样式与排版的连续滑杆、数值、Reset；优先当前内容上下文 | 键盘不盖控件，原位编辑不跳动 |
| ED15.1 | 美图长按图层排序 | 四方向按钮+缩略图 | 候选A：直观图层拖拽排序（保留四快捷），图层锁定语义一致 | 20层排序，ID/位置/顺序正确，撤销 |
| ED15.2 | Z网格吸附/组合 | 有吸附设计及多选；无批量对齐分布证据 | 对齐左/中/右/上/中/下、横竖等距、统一宽或高；锁定对象作为参照而不移动；不足2/3禁用有提示 | 多选2/3/混合对象，边界、锁定、一事务 |
| ED15.3 | Z Group→Favorite | 可复用单贴及复制style、跨页 | 组合/取消组合、保存为可编辑素材或配方是候选B（不破坏层级），先交付批量基础 | 组内可编辑、撤销及跨页/归档验证后才批准 |
| ED15.4 | 美图贴纸擦除/混合 | 取贴有手描回退，置入后缺直接局部修复证据 | 候选A：Sticker→Refine，擦除/恢复、画笔大小、缩放、Undo/Reset，保存非破坏 mask；混合模式候选C（手帐少用） | 残背景、孔洞、细边、恢复原始mask，不改变收藏其它实例 |
| ED11.1 | 美图上下文确认；Z最近工具 | 单选/Style两套控件 | capability注册表：同一属性定义、默认、范围、preview、commit、reset；多选用交集/类型子群+Mixed，锁定排除 | 对全部已批准属性做单/批对应矩阵，禁止低标准替换 |
| ED11.2 | 自由构图 | 纸面手势、拖拽、crop、controls既有 | 统一手势所有权；普通双指纸面，裁切态双指内容；拖控点归对象；保留连续取贴 | 逐态矩阵/真实设备录屏，20次无误选、落点和撤销一致 |
| ED11.3 | 美图与轻颜视觉预设 | Art 8画风9色调，控件文字chip，历史慢/转圈 | 核心：实际素材视觉缩略图、选中与加载分离、可取消、同配方跨入口、最近/收藏、直达Art作为候选，不强制一级按钮 | 首屏可先看低分辨率真实效果、后台高清渲染；8画风、9色调全保留，失败可恢复 |
| ED11.4 | 美图海报/模板/自由及Z模板 | Layout rows/columns、6候选；历史资产仍有 | 核心：同一Layout内候选按素材数/比例展示真正不同构图：整齐Grid、主角Hero、自由Scrapbook、编辑感Editorial；密度/留白/重叠仍存在，支持选定范围、锁定/文字保护；不复活独立Template | 1/3/6/12个混合素材、真实缩略图、候选去重、空间不足时提示/拆页建议不自动丢素材，手动修改可保留 |
| ED12.1 | 竞品保存输出、Z复用 | Share图片/PDF/发送可编辑、备份 | 保持图片静态关键帧；动态作品输出为独立待评审能力；用户不能误以为动图已导出 | 封面/编辑/阅读/导出相同，近场与备份不降级旧作品 |
| ED12.2 | 竞品顺手操作与预览 | 原有预览tier、动态背景播放器 | 动态播放可见/前台/减少动态效果；低内存预览、任务取消、原图安全，不能因更丰富而回退性能 | 真机20次进退与多动态前景/背景，帧时/内存/失败率；原验收性能门禁不降低 |
### D. 最终设计原则（TO-BE 候选，非另一个空泛新 toolbar）
1) 先任务后属性：无选中时保留当前 Content/Layout/Style/Share 与顶栏；只有真机任务验证证明 Art 深藏，才把 Art 作为直接入口或页面级快捷，不挤掉 Share。选中 photo/sticker/text/decor 的常用操作固定语义，低频统一 More；保留所有旧动作与快捷路径。2) 内容库是「我的真实素材+精选原创装饰+可编辑内容组件」，不是散乱几十个矢量 ID。3) 一键好看来自真实构图候选、艺术预览、调色配方，而非几十个按钮；默认结果可用，进阶再修改。4) 统一控件、数据 recipe、手势、持久化、导出；不删现有功能，不另造编辑器。5) 重要低成本候选先复用（可见搜索、现有日历、预设预览、近期/收藏、统一颜色调节、错误可退出）；局部mask、空框、动态、Group、构图算法按真实复杂度验证，不以“易实现”概括。
用户路径验收：U1 从今日照片单/多导入到可分享的自然构图，保留 source 与贴纸；U2 同一个猫的原图/静态贴纸/动态Photo/动态主体分别可添加、编辑、重进；U3 选一个星形/邮票相框调整内部照片、宽高/取消/保存/换图；U4 同页多对象通过Art/Style/Layout制作成品且不损坏已有手工内容；U5 搜索日历/耳机/日期/装饰→预览→添加→修改→重复用；U6 复杂页面排版/层级/跨页/锁定/撤销/输出，原有全部操作仍可达；U7 失败、后台、退出、无网、低内存、资源缺失安全恢复。
商业产品验证（候选目标，不是当前数据）：使用相同真实照片对比旧/新，记录从照片到可分享作品的完成率、步骤/耗时、手工调整次数、满意度、导出率、次日/7日复用率。先用本地测试和自愿外部测试、无额外云遥测（未授权）；不虚构目标达成。核心体验门禁：真机完成U1–U7且保全全部历史有效验收项，确认质量再谈商用。
### E. 交付与证据缺口
本轮实际读取 PR HEAD、Root、Inspector、PageStylePanel、PageLayoutPanel、JournalFixedLayout、EditorV3Geometry、PersonalStore、VectorKitLibrary/Bundle、StickerArtKernel/RecipeControls、CanvasStickerArtReview、PaperObjectEditor、PaperBackgroundAsset、DynamicStickerFeasibility 与已有验收记录的相关源码/片段。外部资料为上列官方及历史操作文本；尝试直接打开美图5张教程图和轻颜1张历史截图均失败。未安装竞品/运行 iOS 真机，未验证全部菜单顺序、素材manifest实际 bundle 数量、所有历史功能和当前安装版本。不能把这些缺口标记完成。进一步产品评审前明确需要补的证据：逐入口真实录屏（版本/OS/动作/结果）、完整asset-manifest 与截图目录、实际真机故障日志、旧功能→新入口→验收用例全表；竞品无对应入口不能猜。该审计不批准新范围、不改变产品分支、不发CI/TestFlight。旧 r1/r2 留作历史，仅 r3 明确的候选可继续评审。

## 历史设计 r2（未批准，以下内容与 r3 冲突时以 r3 为准）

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
