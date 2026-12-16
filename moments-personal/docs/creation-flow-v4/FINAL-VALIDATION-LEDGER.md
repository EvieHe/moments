# V4 最终候选复验台账（2026-12-16）

**NO-GO：尚未取得当前候选的全量原生通过及独立复验。禁止合并、发布。**
冻结设计 28928c7；主分支复查仍为 961bcff；业务及测试候选 [d62da33](https://github.com/EvieHe/moments/commit/d62da33625d186883445f23aa086b3f56fae574f)。本文仅记录证据，不改变 Swift、测试、CI 或发布门禁。
独立审查原文：[FINAL-INDEPENDENT-ACCEPTANCE.md](FINAL-INDEPENDENT-ACCEPTANCE.md)，审查快照 2748ce9（不是最新修复版）。以下“修复提交”表示代码修改已入分支，并非独立复验已关闭。

## 1. 独立审查整改
|问题|处理及证据|关闭状态|
|---|---|---|
|P0-01 原生证据|全量 run 49798740080 pending；尚无该 SHA 原生测试证据|开放，发布阻断|
|P0-02 输入竞争|d100ff1 输入统一门禁、epoch；aeb0725 maker 保存恢复；相机、后台、连点真实复现仍需|修复提交，待复验|
|P0-03 冻结计划|94c9a3d reference snapshot、目标比例、slot plan 比较、提交前拒绝变更；aeb0725 几何比较断言|修复提交，动态及视觉待复验|
|P1-01 月历目标|d100ff1 空月模板预览复用目标控制；非空月模板列表目标控制保留|待真实新本/已有页/取消复验|
|P1-02 容量|d100ff1 统一混选上限与零容量处理；aeb0725 保留先前合法溢出且确认受有效容量限制|待 12/13、30+1、100 真实边界复验|
|P1-03 重选目标|94c9a3d 重建失败计划并保留用户选择，不自动提交|待实际保存失败/归档复验|
|P1-04 性能|c09761e 后台可取消布局准备、复用缩略图、月历槽位一次计算；冻结版本后仍需核查最终耐久事务的主线程 IO|部分整改；无实测数值，不关闭|
|P1-05 每日追加|ab8fe62 恢复每日自由追加的原 arrangedBatch 空位求解、失败原子回滚及既有 paperOverflow 错误恢复；新增原生空位与身份持久化断言|修复提交，待原生/独立复验|
|P1-06 布局/模板预览|ab8fe62 已有页 gallery 复用实际求解 placementBounds，新建页及原编辑器 glyph 不改；新增已有页预览→提交几何和 stale baseline 测试；空模板退出仍待实测|修复提交，待原生/独立复验|
|P1-07 返回/选择|aeb0725 maker 保存目标、顺序、记录快照、错误与缺项；d52ed50/d62da33 用实际 sweep.visitOrder 同步维护有序选择，保留容量和取消 baseline，切来源先同步顺序；新增反向滑选顺序/限量断言|修复提交，待原生/独立复验|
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
- 同轮 arm64 153414903342 最后查询仍 in_progress；Native build [153414986660](https://github.com/EvieHe/moments/actions/runs/49795828658/job/153414986660) 已 success。实际日志：xcresult exact_pass=true，executed=expected=626，missing/unexpected/duplicates/non_pass 均空；其中 7 个 V4 Store/顺序/容量测试明确通过。仅是 d100ff1 的历史原生结果，不转记给 d62da33。旧 a6922ae 49792185530、c09761e 49796124990、94c9a3d 49796444101 查询无 job。禁止以旧候选结果替代最新。
- [49791489441](https://github.com/EvieHe/moments/actions/runs/49791489441) 对 ae75f9b：arm64 SDK build success，native iteration job [153400346122](https://github.com/EvieHe/moments/actions/runs/49791489441/job/153400346122) failure。实际原生 XCTest 623 单测及 1 UI 冷启动均零失败；xcresult exact_pass=true，executed=expected=624，missing/unexpected/duplicates/non_pass 均空。控制台校验只识别 622/623 单测，唯一缺失 ID 为 EditorR6Tests/testEmptyFramePersistsWithoutFakeMediaAndFillsInPlace，其 passed 字符串被 app stderr 截断。ab8fe62 将 focus 校验改为现有全量 ci-run-tests.sh 的同一严格 structured proof：非零 XCTest、结构化缺项/重复/非通过一律阻断；仅结构化不可用时使用原严格 console verifier。未改变 workflow、测试清单或发布门禁。此修复需新 run 验证。
- 历史业务候选 aeb0725 run [49796861958](https://github.com/EvieHe/moments/actions/runs/49796861958)、ab8fe62 run [49798400723](https://github.com/EvieHe/moments/actions/runs/49798400723)、d52ed50 run [49798602084](https://github.com/EvieHe/moments/actions/runs/49798602084) 最后查询尚无可用原生 job 结果。最终业务候选 d62da33 全量 [49798740080](https://github.com/EvieHe/moments/actions/runs/49798740080)，查询 pending；没有可核验的当前候选 native build/XCTest/全量 gate 结果、实际截图或性能数值。
- 新测试：testV4MixedSourceCapacityDoesNotPermitThirteenthItem；testV4BackgroundStylePreparationMatchesCommitAndNeverWrites；testV4FrozenDailyReferenceAndTargetCannotSilentlyChange；testV4MixedPhotoStickerSourceSwitchAndExplicitLayout。新增 testV4ExistingPagePreviewMatchesAppendGeometryAndPreservesOriginal、testV4DailyFreeAppendPreservesLegacyVacantPaperPlacement、testV4StickerSweepSelectionUsesPhysicalOrderAndCapacity；新增 geometry、独立 UUID、stale baseline 与重开断言；新增 mixed-style-prepare timing 日志及混选截图附件采集。以上均是测试源码而不是已运行结果。
- 仍需冷/热缓存、31 日、30 贴纸、12 照片、动态提取、已有页、提交/返回实测，记录耗时/帧耗时/峰值内存及同条件 baseline 对比。最终持久化仍同步，真实提交性能待测。
- 本轮无独立复验最新 SHA 的报告；保留独立原报告，必须重新复验所有 P0/P1。没有 Xcode 或可安装设备可在本会话完成真机测量。未合并 integration/ios-v1，未发 TestFlight，未更改发布门禁。只有全量 native CI、所有验收证据、独立关闭 P0/P1、集成回归满足后才放行。

## 6. 二次独立复验输入（冻结业务 d62da33）
- 比较独立审查快照 2748ce9 至 d62da33，逐条核查全部 P0/P1；尤其验证本轮 P1-05 每日追加不移动旧物、空间不足原子拒绝、错误后改本/减少选择；P1-06 目标已有页实际 geometry 与 gallery、原编辑器空模板明确应用；P1-07 反向/连续滑选、取消恢复、跨源物理顺序；P0-02 真机权限及晚回调、P0-03 记录与目标版本变更拒绝。
- d62da33 之后本次仅文档提交，不改变候选业务或测试。以 49798740080 的准确 head_sha 为准。真实截图必须同设备/同 fixture/同 OS 对比主分支，真实设备性能测量需附原始 trace/日志。不可将历史 624 或 626 精确通过冒充最终 full gate。
- 所有 R/A/M 的最终候选动态状态仍 U；P0-01 开放，独立二次复验未执行。本轮无合并、无发布。若最终 run 出现失败，记录实际 test ID、日志及修复 SHA，重新固定最终候选。不能仅凭代码整改关闭问题。
