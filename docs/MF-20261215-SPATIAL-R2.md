# MF-20261215-SPATIAL-R2 — 空间连续性与性能

用户已批准开发；基线 integration/ios-v1 @ db1c98f1447cbef7a41c2929ff15ce304c4ccc6f。承接 HOME-MATERIALS、DAILY-RIBBON 最新取消叠放决策、NOTEBOOK-BROWSE；不覆盖其他在途任务。以本轮录屏和 R2 交互原型为视觉依据，实际 App 路径为业务权威。不要把录屏中的私人素材放入仓库。

| ID | 功能/用户路径 | 可观察验收 |
|---|---|---|
| S01 | 首页背景清亮，日历降低视觉权重，贴纸突出，留白 | 首屏不露书架，非空日素材突出，小屏/大字号不裁内容 |
| S02 | 全屏背景与上下边缘连续，导航悬浮 | 滚动、翻阅与退出无背景断层；不把目标命中区域扩至导航 |
| S03 | Settings > Appearance 调日历底板/日期格透明度，圆/圆角/方格有分隔 | 仅首页，不影响目标选择器/日历模板；日期文字、代表素材、Today 和选中状态保持可辨；重启恢复 |
| S04 | 性能 P0：隔离滚动状态，缓存静态资源，排查跨空日、开合及翻阅卡顿 | Instruments 真机记录帧时间、主线程、解码、合成；不以数学/CI 代替真机；保持动效语义 |
| S05 | 现有外观入口上传并自动收藏背景，后续复用 | 原资源通过稳定 ID 持久化，重启、重复选择、取消/失败无数据损失，不重复解码/写盘 |
| S06 | 手帐书架景深入场：原生滚动位置驱动，近处正常尺寸，远处轻缩放、轻位移、渐显；无独立动画队列或强制吸附 | 慢拖/快甩/反向/返回原位置均连续；位置不重排；Reduce Motion 关闭装饰动效；原封面打开和新增路径保持 |
| S07 | 贴纸页独立背景与柔焦，玻璃导航/搜索适度应用，共享资产库 | 切 tab、滚动、搜索、返回全屏连续，背景与首页分别保存，不干扰贴纸命中 |
| S08 | 设置实时预览与真实页面同渲染参数 | 改一项即时生效，退出自动保存、重启一致；不新增 Apply |

设计依据：Apple WWDC23 Beyond scroll views、WWDC24 Create custom visual effects with SwiftUI、HIG Motion。用原生 scrollTransition/visualEffect 表达可逆景深，不做每帧根状态发布；只借鉴设计原则，未声称运行竞品实证。实现细节：先低风险展示层，再独立资产事务与全局背景，原有 target/编辑器/拖放/日历模板保持。滚动位置不进入 Store；Reduce Motion/Transparency 优先。原生实际编译、体验、自测、合规发布分别记录；中间 checkpoint [skip ci]，协调者冻结精确候选后全量 CI，不抢发。三维：所有原入口和返回保留；仅现有 Settings 内增加必要参数；无新增首页按钮/确认/提示，视觉强调素材而非容器。当前文档为设计，不是完成回执。

## 实施检查点（未交付）
主开发分支 41cb02a：首屏按 viewport 最小高度留白、原生 scrollTransition 以 smoothstep 驱动书架轻缩放/渐显/12pt位移，日历底板/单元透明度与三种形状 AppStorage，设置预览复用实际 calendarGrid；50afeea：方格无间距分隔、目标网格不变。93f0a6e：跨日期邻居在手势中缓存（含无邻居），最近日期单次扫描不分配中间数组，释放时重新核对；保留原跨日提交/取消语义。Linux Swift 等价算法与曲线实际运行 5,516 个采样通过，不是 iOS 编译或真机验证。

重要集成差异：录屏中的背景、材质、玻璃 dock 等实现实际位于尚未合入的 feat/home-materials-motion @ 956f7b55（与当时 integration 相比 ahead 75/behind 12，含 PersonalRoot/PersonalStore/DailyHomeRibbon 同文件并行修改）。该分支已有 HomeAppearance、HomeScrollMotion、HomeShelfPerspective、背景资产与设置编辑器。合入时必须保留其业务、安全、材质及背景资产持久化，在现有 HomeAppearance 增加 S03 参数（迁移/兼容本检查点 AppStorage，避免双配置），用统一滚动景深替换重复入场，不同时挂载两种 shelf modifier；S04 缓存需在合并后的轨道保留并回归。S02/S05/S07 及每日贴纸放大、全路径真实性能、设置预览最终统一尚未闭环。不得盲合覆盖其他 Agent 或将检查点当成已交付。当前未触发独立 CI/TestFlight，由协调者统一冻结与验证；Xcode SDK 不可用，原生编译及产品符合度无实证。
