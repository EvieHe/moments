# V4 最终候选复验台账（2026-12-16）

**NO-GO：尚未取得当前候选的全量原生通过及独立复验。禁止合并、发布。**
冻结设计 28928c7；主分支复查仍为 961bcff；业务及测试候选 [aeb0725](https://github.com/EvieHe/moments/commit/aeb0725bcd6d1bdcd78fab17720f8f554f1a6080)。本文仅记录证据，不改变 Swift、测试、CI 或发布门禁。
独立审查原文：[FINAL-INDEPENDENT-ACCEPTANCE.md](FINAL-INDEPENDENT-ACCEPTANCE.md)，审查快照 2748ce9（不是最新修复版）。以下“修复提交”表示代码修改已入分支，并非独立复验已关闭。

## 1. 独立审查整改
|问题|处理及证据|关闭状态|
|---|---|---|
|P0-01 原生证据|全量 run 49796861958 pending；jobs/artifacts 空|开放，发布阻断|
|P0-02 输入竞争|d100ff1 输入统一门禁、epoch；aeb0725 maker 保存恢复；相机、后台、连点真实复现仍需|修复提交，待复验|
|P0-03 冻结计划|94c9a3d reference snapshot、目标比例、slot plan 比较、提交前拒绝变更；aeb0725 几何比较断言|修复提交，动态及视觉待复验|
|P1-01 月历目标|d100ff1 空月模板预览复用目标控制；非空月模板列表目标控制保留|待真实新本/已有页/取消复验|
|P1-02 容量|d100ff1 统一混选上限与零容量处理；aeb0725 保留先前合法溢出且确认受有效容量限制|待 12/13、30+1、100 真实边界复验|
|P1-03 重选目标|94c9a3d 重建失败计划并保留用户选择，不自动提交|待实际保存失败/归档复验|
|P1-04 性能|c09761e 后台可取消布局准备、复用缩略图、月历槽位一次计算；冻结版本后仍需核查最终耐久事务的主线程 IO|部分整改；无实测数值，不关闭|
|P1-05 每日追加|已有页 baseline/record 校验继续保留；原生追加、空间不足、恢复语义未取得证据|开放|
|P1-06 布局/模板预览|aeb0725 新几何比较断言、真实混合选款用例；已有页渲染及空模板退出仍需核查|部分整改，开放|
|P1-07 返回/选择|aeb0725 maker 保存目标、顺序、记录快照、错误与缺项；混选 UI 回归；滑选真实顺序仍待|修复提交，待复验|
|P1-08 UI|d100ff1 辅助字号列数与目标计数；aeb0725 进入款式的语义校正|待截图及无障碍复验|
|P2-01/02|不扩大重构范围；新增针对性原生用例，未删除原测试|继续记录，非通过|

## 2. R01–R10
实际状态 U=未验证；S 仅代码审查。通过 0/10，动态失败未报告；不等于无问题。
|ID|整改后复验重点|实际|
|---|---|---|
|R01|已有页空白/空模板 staging，Done/退出、保存故障|U|
|R02|choice ID、冻结比例/slot、单事务，几何断言|U|
|R03|prepared subject、alsoCollect、maker 恢复、零副作用|U|
|R04|月份映射、缺日、冻结每日版本、代表不回写|U|
|R05|每日 UUID、保留资产、删除/变更拒绝、追加|U|
|R06|统一容量计算、超额不能确认、合法 overflow|U|
|R07|epoch、token、maker 及真实跨 Tab 选择|U|
|R08|空/非空月目标控制，重选重建、baseline 冲突|U|
|R09|独立首页月历图标、原周视图/首页控件不变、截图|U|
|R10|每日、date、collection、透明、原编辑器入口|U|

## 3. A01–A25 实际验收
沿用 [原验收索引](ACCEPTANCE-AND-HANDOFF.md) 的完整断言，以下不是缩减版。原生通过 0/25；动态失败尚无报告；未验证 25/25。
|ID|最新补充或必须取得的证据|结果|
|---|---|---|
|A01|月份真实记录预填与两次操作，snapshot、代表不回写|U|
|A02|空月目标、手填/换月/取消|U|
|A03|每日选中 UUID、追加、溢出恢复|U|
|A04|空模板实际预览与 Done|U|
|A05|真实相册/贴纸跨 Tab、顺序和单提交|U|
|A06|真实布局选择，几何与原生 choice 比较|U|
|A07|自由创作不套布局、实际媒体|U|
|A08|贴纸到模板，空槽/overflow|U|
|A09|取消、maker 返回，manifest 零副作用|U|
|A10|部分失败、权限、相机、原位置重试|U|
|A11|重复确认及实际保存失败/恢复|U|
|A12|本内目标、已有页、空白打开与追加|U|
|A13|三种用途、透明、收藏与取消|U|
|A14|旧全量原生回归|U|
|A15|窄屏、Reduce Motion、真实长列表/性能|U|
|A16|草稿退出、Done、空本及保存错误|U|
|A17|提取后选款、动态、alsoCollect、取消|U|
|A18|跨年、闰年、时区、日期缺口及手填|U|
|A19|冻结每日记录与展示版本，retained/删除|U|
|A20|12/13、30+1、100、合法 overflow|U|
|A21|真实来源切换、后台、旧回调、重试|U|
|A22|目标归档/删除、stale baseline、连点|U|
|A23|同设备同 fixture 前后逐屏截图、无障碍|U|
|A24|专用入口与全部原功能|U|
|A25|冻结 choice/slot，已有页、取消、撤销|U|

## 4. M01–M16 实际回归
通过 0/16，未验证 16/16。所有原断言继续有效。
|ID|回归重点|结果|
|---|---|---|
|M01|PHPicker/Camera/Live/视频、权限|U|
|M02|布局库、实际几何、裁切|U|
|M03|完整模板、分类、我的、周期|U|
|M04|跨源选择、顺序、tray|U|
|M05|主体及动态追踪/透明/失败恢复|U|
|M06|独立收藏、去重及取消|U|
|M07|贴纸选择、搜索、收藏夹、滑选|U|
|M08|原管理/描边/艺术化/分享/移动/删除|U|
|M09|每日记录、代表、日期、删除|U|
|M10|每日成页、已有页追加与溢出|U|
|M11|周/月/年、真实日槽及锁格|U|
|M12|草稿、已有页、新本、目标失败|U|
|M13|原编辑器资源、动态贴纸与手势|U|
|M14|模板双向转换和复用|U|
|M15|阅读、翻页、全屏、分享与动效|U|
|M16|错误、容量、预算、重试与后台|U|

## 5. 实际 CI 与性能证据
- [49795828658](https://github.com/EvieHe/moments/actions/runs/49795828658) 对 d100ff1：Linux fast [153414902274](https://github.com/EvieHe/moments/actions/runs/49795828658/job/153414902274) success，native scope 153414902834 success。实际读取日志：3 文件 syntax check；portable capture 3944 assertions，batch/density 2672350 assertions，CI checkpoint checks passed。日志明确原生 SwiftUI/UIKit type checking、build、XCTest、设备验收未覆盖；不是最新候选原生通过。
- 同轮 arm64 153414903342、Native build 153414986660 查询时 in_progress，无实际失败输出可供定位。旧 a6922ae 49792185530、c09761e 49796124990、94c9a3d 49796444101 查询无 job。禁止以旧候选结果替代最新。
- [49796861958](https://github.com/EvieHe/moments/actions/runs/49796861958) 对 aeb0725，[ci:full]：pending，jobs=[]，artifacts=[]。因此没有可核验的当前候选 native build/XCTest/全量 gate 结果、实际截图或性能数值。
- 新测试：testV4MixedSourceCapacityDoesNotPermitThirteenthItem；testV4BackgroundStylePreparationMatchesCommitAndNeverWrites；testV4FrozenDailyReferenceAndTargetCannotSilentlyChange；testV4MixedPhotoStickerSourceSwitchAndExplicitLayout。新增 geometry 对比断言；新增 mixed-style-prepare timing 日志及混选截图附件采集。以上均是测试源码而不是已运行结果。
- 仍需冷/热缓存、31 日、30 贴纸、12 照片、动态提取、已有页、提交/返回实测，记录耗时/帧耗时/峰值内存及同条件 baseline 对比。最终持久化仍同步，真实提交性能待测。
- 本轮无独立复验最新 SHA 的报告；保留独立原报告，必须重新复验所有 P0/P1。没有 Xcode 或可安装设备可在本会话完成真机测量。未合并 integration/ios-v1，未发 TestFlight，未更改发布门禁。只有全量 native CI、所有验收证据、独立关闭 P0/P1、集成回归满足后才放行。
