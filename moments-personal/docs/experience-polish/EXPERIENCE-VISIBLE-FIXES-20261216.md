# 2026-12-16 · 用户可感知体验修复候选
以原始 19 项录屏 + X01、上一轮 EXPERIENCE-VIDEO-REGRESSION-20261216.md 为准。当前用户要求直接实现并看到效果，暂缓 S3 大架构专项。基于 S2 及其现有性能成果；未合主开发分支，无 TestFlight 可装证明。

## 本轮实际产品代码
- 28b074f：D01 每张日记录均可独立到中心，首尾均可吸附，按 recorded 降序（时间相同按原保存顺序反向）作为贴纸条焦点，日历代表图和详情存储顺序不变；跨日预览及 pinch content extent 用同一中心几何，空日仍可加，跨日仍跳过空日。D02 有日记录的日期直接进入该日详情，不改变空日、日期拖放、手帐入口。E01 选图入口单项铺满、多项两列、取消普通文字大小限高裁切，胶囊材质；大字单列可滚。V04 More 放在常用工具之后且功能保留，UI 测试改为滚动至完整可点击，不降低能力断言。V02 书名和页数下置，自动及自定义封面不再压书名。B02 固定纸张查看圆角 4pt，与卡片 8→4 的飞行终点一致；B01 书架飞行纸边 5→8 对齐现有卡片。V01 分区标题及书名层级局部修改。
- f447db7：E02 仅已填充、解锁、带 studioSlotIndex 的显式模板照片框，单指拖动及双指同槽调整内容取景，不更改槽位、邻近装饰、模板结构或已应用普通排版。双指从一指切换时承接同对象暂态 crop，普通画布/群组手势所有权保持；显式角点仍可改对象几何；保留预览/提交/取消的现有机制。E04 自由裁剪边缘热区 32→44pt，短边阈值 68→88 避免角点重合；未实现原快捷裁剪角直接拖动。D03 新建页/追加路径成功提取的新记录以 day+asset+source 去重，保存与页面同事务；原始照片/复用贴纸不自动记录；不强制收藏，独立 daily-only retained record 保留动图及编辑元数据，显式 Collect 可晋升；取消/失败不另写。新页按明确传入日期；追加按有效旧日或日期形式页名，否则当天（此细节为本轮实现决策，不以拍摄时间推断归属）。B05 当日详情延续首页背景，编辑器纸外区域静态柔和保留原背景，减少透明度时保持原不透明工作台，纸面和导出不改。B03 自由照片动效幅度适度增加，模板固定结构仍按原规则禁动。X01 日详情背景覆盖安全区；其他页面仍需实际核验。V03 选图胶囊只是部分统一，不宣称分类/dock 全量完成。

## 实际验证
Linux Swift 6.2.1，无 Xcode/iOS simulator/真机。当前 source 中 DailyRibbonGeometry 的 cellWidth/contentWidth/centeredInset/snap 数值方法提取执行，560 布局组合、25,280 项断言通过（5 屏宽×4密度×7数量×4间距；含首尾及每项可达/吸附）。再次执行上一轮已校验的 decode ticket 5,500 项和 page journal 6,009 项断言，全通过。以上不是 Native App 测试，不提供假截图或假帧率。新添 native store 用例 testNewExtractionCreatesDailyRecordWithoutImplicitCollectionOrDuplicate、testStudioPhotoReframePreservesAuthoredFrame；修订已存在的短列表、详情、30记录、性能场景及 More 可达用例。未执行 native XCTest/UI/Release，待精确候选执行；B0 benchmark 的日期点击与回退额外动作在计时区外，产品路径变化后需明确 A/B 口径。

## 仍未闭环
C01 闪退未有真实栈且未在 iOS 重现；本轮模板取景与裁剪热区改造不等于闪退修复。E03 控件实时几何及命中、E04 一步直接拖裁剪角、E05 全场景吸附、B01 全转场、B03 播放相位、B04 实机性能、V01 标题体系、V03 分类/dock 统一、X01 其他页面白条仍有验证或实现缺口；V05 遵守暂缓。D01/D02/D03/E01/E02/V04/V02/B02/B05 等针对性代码已经提交，不可提前标真机 PASS。没有新增必选步骤或解释文案；有记录日期少一次进入操作。未改动主分支或 workflow。Dot 为现有交付 owner；专项分支不在 push CI allowlist，当前 connector 无 dispatch；应由交付协调者用最新精确候选跑 native build/Release/全量回归并依现有 strict diagnostic gate 提供个人 TestFlight，不允许旧证据替代。风险涉及 PersonalRoot/持久化/路由/导入，不允许先发未经安全门禁的包。
