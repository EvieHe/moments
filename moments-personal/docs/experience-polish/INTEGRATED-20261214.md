# 2026-12-14 三专项集成接管 — 真实源码检查点

- 单一开发/发布分支 integration/ios-v1；接管基线 5ec683ce8f5e89ded58bf5a81c678d04f385d5cd，PR #10 已合入，不重复独立专项代码。需求依据 main:docs/MF-20261213-TEXT.md、MF-20261213-LAYOUT.md、MF-20261212-REPAIR-HANDOFF.md、MF-20261211-03.md、moments-agent-runbook.md、集成分支 M04 r3。本次仅完成明确定位的部分业务缺口，不得视为全文逐项最终验收。
- 产品源码候选 645e2e7e35620aae8238cfd5a8668f8ebfa9023b；全部阶段提交 [skip ci]，更新分支均按预期旧 HEAD 快进。

| 来源 / 缺口 | 实际提交 | 验证边界 |
|---|---|---|
| TEXT A17/A29 动态取色 | f39f083、645e2e7：共享 StudioMovie.sampledInputs，动态预览时间选择、真实最长活动媒体时长、取消过期请求、未生成新帧不能采样/确认，保持静态取色和图层局部裁剪/调色/暂停 | 手动选择合成帧，不声称与编辑器实时播放时钟同步。扩展动态裁剪、暂停及新增时间范围 XCTest；iOS 未执行 |
| M04 数据/普通排版事务 | 2a137a5：geometry-only 提案白名单，其他元数据必须与 source 完全相等；非 recoverable 媒体回滚亦保留 undo/redo 引用 | 扩展 testAutoLayoutAtomicIdentityLockedAndUndo；未执行 iOS |
| F16-08 导入恢复 | 2a137a5：恢复 sidecar/媒体目录必须为预期文件类型，读取长度有界并完整，删除前预检全部候选 | Linux 独立编译执行 11/11 assertions（JournalImportRecovery.swift git blob 3eb3602a8f341629a5eabc4d760986a88444210a 与仓库一致）；新增 XCTest 待执行 |
| 交接表 B01/B02 背景手势及失败恢复 | eeb281d、223eab0：新背景和已应用纸面复用 PaperBackgroundFramingInput，物理第二指接管旧单指，系统取消不提交；已有背景取景提案失败走原 PageStylePanel 重试/放弃；新背景移动中禁用 Save | 增加真实 manifest 写入失败/重试一次/Undo/Redo/冷读 XCTest；真实触控时序、视觉与动态背景均未执行 |
| L03/U04 特殊留白及参数回环 | 223eab0：Gap 保持已创作外框；形状回环使用原槽预算，密集贴纸回到大槽恢复基准边长 | 新增 2 个几何 XCTest，未执行；保留原 320 配方覆盖检查 |

原生证据：交接版本 Run [49142323870](https://github.com/EvieHe/moments/actions/runs/49142323870) 的 Linux 151169977553 success，Native 151170035277 原始日志 TEST BUILD SUCCEEDED，ARM64 151170035237 原始日志 BUILD SUCCEEDED。该 Run 的四个 UI shard 及 Release cold-start 查询时仍 in_progress，只属于 5ec683c，不能当成新产品树验证。当前工作环境 Linux Swift，无 Xcode/iOS SDK 或 iPhone，未运行本次新增 XCTest/UI/真机视觉性能；未触发新全量 CI 或 TestFlight（本轮 P0/P1 总体尚未清零）。

仍开放：全部原始需求对照的逐条最终核验、其余手势/事务/模板冷读路径、指定字体文件和授权/预设审美/真实 IME/背景轮廓/橡皮擦像素与压力、槽内裁剪与动态混排端到端、非视频 GIF 动态提取适配、36 个近似特殊配方视觉、相机前后摄与 Live、真实黄红占位和旋转误裁、首页/日历/收藏/分享完整体验、全部新源码原生回归及真机性能。不得以新增代码、静态回读或旧版本绿灯记为关闭。继续在同一分支基于最新 HEAD 去重核验，完成全部业务后再统一回归并遵守稳定性硬门禁。

## 核心 P0 继续修复（基线 2b9a5a5）

- 761c801：统一普通拖贴、待保存拖贴、动态贴纸和批量导入的内容寻址写入校验；拒绝损坏、目录及符号链接占位，保留原文件；待保存素材在提交前重新校验原图和贴纸，失败保留同一 pending ID；普通收藏复用校验真实展示资源及原始来源；取消异步拖贴不再创建新的 pending。新增损坏素材冷启动重试测试，并扩展动态批量原电影损坏回归。
- 35cfb76：照片准备失败也保留容量允许的已读取原图；手动补救时统一核算其余重试源容量，失败恢复入口不直接丢弃；普通相册/Live/排版旧回调不得在后台或隐私锁定状态提交，进入后台取消旧读取；新增容量边界 XCTest。
- Linux Swift 隔离执行：从远端源码逐字抽取 JournalImportBudget 与 writeImmutableBytes（仅替换外围 Store 类型和错误枚举），7 条容量边界、9 条实际文件读写/损坏/符号链接断言全部通过（16/16）。不等价于 PersonalStore/iOS 全链路通过。新增 2 条 XCTest、扩展 1 条 XCTest，本轮未运行原生测试。
- 本轮未声称全部 P0/P1 清零，原生手势及模板回环、完整媒体导入端到端、文字渲染和历史体验仍须核验；沿用集中开发 [skip ci]，没有触发新 CI/TestFlight。不得把旧构建当成本轮验证。
