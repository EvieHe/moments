# CI 迭代效率优化（2026-12-06）
关联 Q11/A07；产品负责人要求优先优化反馈速度。本方案替代 AGENTS.md 中每次 push 必须执行受影响或完整 UI 回归的规则；不替代产品验收、数据保护或正式交付标准。

## 基线
47634144893: 两种 SDK 编译成功；103/103 unit，32/36 UI。UI 三分片执行时间 514.1 / 633.7 / 489.1 秒，单位测试 42.8 秒。最长 UI 约 10.6 分钟（未含 runner 排队、编译及 artifact 传输）。分片权重仍使用旧串行运行 47472595870。47648752075 正在验证 UI 修复，已完成两种 SDK 编译；不能取消，也不能把它视为通过基线。PersonalRoot.swift 为共享代码，旧策略无已通过基线时每次都跑全量；大量 UI 重启与循环测试不适合每次小改动。

## 优先级与验收
| ID | 优先级 | 内容 | 验收 |
|---|---|---|---|
| CI01 | P0 | 三层门禁：普通 push iteration（Linux、模拟器编译、iPhoneOS 编译、全部原生单测、启动 smoke）；显式 [ci:focus] + CI-Tests: 选择功能回归（同样保留上述必跑项）；[ci:full] 或手动 full 执行全量并发布 verified artifact。手动 auto 仍为严格受影响基线策略；fast/build/focus 仅诊断。 | 普通 push 不因 PersonalRoot 或缺失完整基线触发全量；指定的 UI 一项不漏、错误/缺失指定 fail wide；全量门禁不变；未执行测试不宣称通过；iteration/checkpoint 不能作为严格自动影响分析基线。 |
| CI02 | P0 | 隔离迭代、功能检查点、交付、诊断的并发组；新迭代不得取消全量交付或旧在途运行。 | 现有 47648752075 不被优化 push 取消；同组过时提交可取消；无周期任务。 |
| CI03 | P0 | 基于 47634144893 实测更新 UI 分片权重，完整回归增加至四个并行分片；单次构建复用；动态矩阵与覆盖校验一致。 | 36 项全量 UI 不遗漏、不重复；分片结果需全部通过才发 verified artifact；在 runner 并发充分的前提下减小最长估算分片，记录实际时间，不保证排队时间。 |
| CI04 | P1 | 按明确模块补全测试映射；将长循环、重复重启与相同路径断言拆解/下沉；先审计后去冗余。 | 覆盖语义不减少；全量历史缺陷、跨手帐、备份、冷启动保留；记录前后耗时与失败检测能力。 |
| CI05 | P1 | 构建缓存原型、Xcode/SDK/架构指纹、命中率和冷/热时间对比。 | 只有可复现且不跨 SDK/错误 SHA 复用的方案才能启用；不得复用未经验证的二进制作为本次产物。 |
| CI06 | P2 | 按产品域拆分 PersonalRoot，收窄依赖与受影响回归范围。 | 设计评审、无数据迁移、无交互回退，分片重构，不与本轮 CI 变更捆绑。 |

## 门禁语义
Iteration 是开发反馈，不是功能验收；提交修复缺陷或声称某项完成前必须显式列出相关 UI 回归和仍未通过的相关测试，执行 checkpoint。若共享行为未知、触及持久化/迁移/全局路由，或正式交付，执行 full。不能利用普通 push 的绿色隐藏之前失败；已知失败持续留在 master 台账。CI01–03 先做；CI04–06 等当前失败回归修复后按基线推进，避免大规模重构与缓存误命中。开发反馈目标 1–3 分钟，功能回归目标 3–5 分钟；实际受编译、排队和选中测试影响，须测量。

## 验证方法
以精确 SHA 记录运行链接、单测/UI 实际覆盖和每组时间；检查无错误或跳过、没有候选包冒充 verified release。对计划分片使用真实测试清单，核验唯一性和覆盖；验证默认、显式 focus、full、空/非法 focus、诊断、并发隔离。保留两种 SDK 构建，无签名或数据修改，不创建定时任务。状态：设计已提交，实施及验证待进行。

## 实施记录
CI01–03 已修改 workflow、分片规划、脚本与 AGENTS；实际 CI 运行未验证。当前旧并发组保持原样运行，优化版本使用 v2 独立组。分片权重基于 36 个实测用例；4 个分片仅为在 runner 可并发情况下的优化。CI04–06 保持待办。新普通 push 不会成为完整/严格 affected 基线，正式交付仍验证全部测试与两种 SDK。无缓存和测试删除。

## 实测与 P1 第二轮（2026-12-06）
- 47649966388 / e393215: 普通 iteration 真实通过；Linux 14.2s；两种 SDK、105 native units、1 startup UI 通过，完整计划 36 个用例均分 9/9/9/9，权重 411/408/411/409；错误 scope 拒绝测试通过，旧 47648752075 未被取消。总耗时 13m16s（12:33:46–12:47:02 UTC）；模拟器 build-for-testing 约 8m32s；unit 33.4s，重复冷启动 UI 82.6s。原定 1–3 分钟目标未达到，编译是当前最大瓶颈；并发旧全量可能影响实测，不能确认因果。
- 47648752075 / 8999a0b: 105/105 unit、34/36 UI；Diary 返回及封面横滑返回通过；月份日期节点和收藏菜单仍失败。第二轮修复仅普通首页日历采用有界 eager 42-cell 网格与日期键；目标取贴网格不改；详情关闭时重建首页菜单锚点、筛选用稳定 ID 或可见文案定位。保留严格日期、菜单、20 次循环断言。
- CI04 P1: 日常 smoke 使用真实旧数据的单次冷重启与内容校验；原三次冷启动压力用例保留于 full/strict auto。20 次封面循环减少不必要的 XCUI 等待，但次数、断言不减少。新增 smoke 后完整清单为 37；新测试尚待执行。
- CI05 P1 pilot: SDK module cache 仅 ModuleCache.noindex，按 Xcode/SDK/arch/image/path/project 指纹严格匹配，无 fallback、不缓存 App、测试包、DerivedData Products 或构建数据库；缓存失败不阻塞编译，每次重新 build，增加 Xcode build timing summary；需对比冷/热实际时间和命中率，不能先宣称提速。CI06 待办，不同时大规模拆分公共文件。

## 第二轮实测及第三轮优化
47651669468 / e04e70e: Linux 10.1s; 双 SDK 编译成功；105/105 unit、5/7 selected UI。日历原日期节点现已存在且月份值保持，但向上浏览后的可点击性断言失败；收藏菜单仍失败。不得关闭这两项。单次重启 smoke 62.147s，原重复冷启动压力测试未删除。7 UI 在同一个 runner 串行 353.342s，暴露 CI01 checkpoint 实际执行仍串行的问题。模拟器 SwiftCompile 224.949s（任务累计）、asset catalog 54.275s；设备 SwiftCompile 135.944s、asset catalog 61.149s。两种缓存首次均 miss，device cache 保存成功；simulator cache 因后续 UI fail 未保存。第三轮: 4+ checkpoint UI 分为 1–4 有界组（7 项为 2 组）+独立 unit，沿用同 SHA 编译包及精确覆盖校验；仅完整模式发布 verified artifact。SDK cache restore/save 分离，成功编译立即保存，不受后续测试影响；按最新两个真实运行更新 37 项权重。当前未修改产品代码或降低测试断言；CI04/05 部分完成，CI06 暂未重构。需要验证并发收益与 warm cache 命中率，不宣称完成。

## 2026-12-07 — CI07/08 runner utilization and repair loop (candidate)
47751418620 measured wall 27m26s; native builds 148s; five Mac test jobs, only four started initially. 47755684640 unit XCTest duration 82.43s but job 454s, transfer/boot/host contention materially affects latency; 135/135 units and 43/44 UI; both date regressions and TLS tests now pass, remaining placement regression. Keep current 949a0ae focused repair running. This isolated CI branch does not supersede it.
CI07: four full test lanes, combine unit and smaller UI lane 0 with 110s reserved weight; update all 44 method weights using recent actual passing timings, maintain conservative estimate for failed placement. Exact XCTest inventory and verification for both targets retained. Full/fallback full use same four lanes, normal iteration and checkpoint unchanged. Portable check asserts lane shape; verify coverage and real wall clock on native full before claiming speedup. CI08: machine-readable per-shard failure report with actual failed/skipped IDs, preserve logs and xcresults; classification is diagnostic only, not a waiver. Do not repeat full on each defect: fix and checkpoint exact failed+adjacent UI plus all native units; only run full once focus passes. Infrastructure-only rerun unchanged failed jobs; never automatically convert assertion failures to success. CI09 event-driven independent Codex patch agent requires default main workflow and scoped API credentials; current conversation cannot be awakened by CI; not activated. No scheduled task, no main change. No tests deleted, no unverified artifact promoted.

CI10 (2026-12-07 candidate): explicit [ci:repair] + CI-Tests: 1–8 exact failed/affected UI names; same SHA build once, early startup + priority UI + all units on build runner, remaining exact UI complement fans out only if first stage passed. Never reruns covered UI or units in second stage. Verified artifact still requires both SDKs, Linux, exact first-stage and remaining successes. Invalid repair scope falls back to full. This is an event-driven progression within one CI run, no API key or scheduling; it eliminates manual promotion after focused pass and redundant native compilation. A failed priority stage remains a red gate; external agent repair still requires separate authorized event integration. Native full/repair timing and coverage pending. No tests removed.
