# M2 技术可行性记录（阶段性评估通过；真机实测后移）

> **历史研究提醒：此文件的隔离 Swift 测试针对 PRD V6「抽券消耗15积分」旧方案。现在产品基线是 PRD V7，已改成「TA赠送抽奖机会，每抽消耗1次，积分不变」。V6 的 8 项测试不能作为 V7 的机会账本、赠予回执或新版抽奖规则的验证证据；这些需按 M4 实施计划重新测试。**

> M1 产品基线已确认。M2 的公开技术路线与本地事务 Spike 足以**允许开始 M3 UI 设计**；用户选择不让真实设备测试阻塞当前阶段。仍须明确标注证据等级：此处是阶段性技术评估通过，**不是已经验证两台真实 iPhone 的碰触和业务传输**。独立实验不接入正式 App UI。
> 现行产品：[PRD V7](./PRODUCT_MVP_PRD.md) · [Milestones](./MILESTONES.md) · [先前可行性研究](./NEARBY_FEASIBILITY.md)

## 1. 验证证据

| 项目 | 结果 | 可核验来源 |
| --- | --- | --- |
| 原 iOS App 模拟器编译 | **通过**，不代表两机发现/互传已通过 | [Build CI](https://github.com/EvieHe/moments/actions/runs/46215640999) |
| 原有附近发现、邀请、库存、资源交换和 ACK | **代码存在，真机链路未验证** | [NearbySyncCoordinator](../Moments/NearbySyncCoordinator.swift)、[NotebookStore](../Moments/NotebookStore.swift) |
| 直送券、奖池、离线抽取、积分与核销事务模型 | **8/8 Swift 测试通过**；仅限隔离模拟模型 | [事务 Spike 源码](../Spikes/M2Transaction/) · [通过的 CI](https://github.com/EvieHe/moments/actions/runs/46215790830) |
| 手机物理轻碰触发消息交换 | **尚未在 Moments 实现或真机验证**；公开有第三方产品案例 | [DoubleBump 开发者描述](https://www.doublebump.com/) |

## 2. 实际源码审查发现的阻断

1. **当前并非选择内容发送。** 连接后自动发送整本笔记的增量清单，差量同步记录、照片、打卡、删除标记。新 PRD 的“选择一张券/一条心愿交给 TA”需要新的按对象传输语义及用户授权，不能直接把券加入旧的全量同步包。
2. **当前尚无业务交易协议。** 不能只依赖笔记数据版本合并就支持券的唯一归属、抽券机会原子消耗、双端核销和断线恢复。（该处原实验扣的是15积分。）需要独立 Voucher、PointEvent、Operation ID 与回执。
3. **弱身份绑定需要整改。** 现有界面用设备 ID 的前四位作昵称；第一次交换后把远端设备 ID 标记为伙伴，缺少带公钥/证书验证的可靠身份绑定。
4. **现有会话安全参数需在集成验收前核实。** 当前 MCSession 使用 required 加密且 securityIdentity 为空；[TN3213](https://developer.apple.com/documentation/technotes/tn3213-moving-from-multipeer-connectivity-to-network-framework.md) 对数字身份提出明确要求，但苹果的 [ARKit 多人示例](https://developer.apple.com/documentation/ARKit/creating-a-multiuser-ar-experience) 也展示了空 securityIdentity + required 的初始化代码。**资料存在上下文差异，不能仅凭静态审查断言当前代码连接必然失败**；真实加密与伙伴身份绑定效果均未验证。
5. **传输框架演进需关注。** 苹果 TN3213 表示 Multipeer Connectivity 在 Xcode 27 中弃用，建议迁移至 Network framework；不等于现有 iOS 17 应用马上不能运行。技术方案先将传输层与业务协议分离，再根据设备支持与真机表现选型。
6. **尚无碰触检测。** 当前没有 Core Motion 双端动作相关性判定或 Nearby Interaction 的 UWB 会话；现有页面的“靠近一点”只是文案。

## 3. 已落地的隔离 Swift Spike

路径：moments-local/Spikes/M2Transaction。没有改 App 的 SwiftUI 页面或旧数据存储。

Swift 单元测试在独立的 A/B 钱包中覆盖：
- 制作并保存未送出的券；直送和投池两条路径互斥。
- B 已收到交付，但 A 没收到 ACK 时，用**同一个操作 ID**重试不会重复生成券。
- 券预先进入 B 的奖池后，B 可在 A 不在线时抽取；每次成功花 15 分并获一张，重复操作不再次扣费。
- A 收到领取结果后更新；若 B 直接携领取凭证申请核销，A 也可以在核销时收敛状态；已核销不可再次使用。
- 连续打卡每满七天升级 +1，最多 +10，断签恢复 +5；当日首次记录 +3，重复奖励去重。
- 本地原子 JSON 文件写入的故障测试，异常不保存半笔积分交易；真实文件持久化后重新打开仍同时保留抽中奖品与扣除的 15 分，同一抽奖 ID 重试不重复扣分。

**自动化证据：8 tests / 0 failures**：[GitHub Actions](https://github.com/EvieHe/moments/actions/runs/46215790830)。第一版测试曾误把已经打卡的历史日期当成应拒绝的补签，修正测试日期后全部通过。

**范围限制：** 这是可运行的本地状态机实验，不是已集成的券功能；未使用无线网络、未证明双设备分布式原子性、未做密码学签名或备份回滚安全保证。手机时钟伪造、恢复旧备份等情况仍须 M4 规定信任边界。

## 4. M2 剩余实验关卡

| 关卡 | 操作 | 最低通过条件 | 进度 |
| --- | --- | --- | --- |
| **T1 真机 P2P** | 两台 iPhone 前台发现、手动邀请/确认、互传文字照片、断开后重连 | 两端确实收到内容；不重复；第三台不能冒充原伙伴；确认通道安全配置 | 待两台真机 |
| **T2 物理触碰探针** | 双端同时检测轻微共同动作，结合附近设备信号（可评估 BLE、兼容机型的 UWB） | 能分辨单机晃动、仅靠近、双方共同动作；记录误触发/漏触发 | 待制作探针及真机 |
| **T3 券交易上设备** | 交付唯一券 → 双方确认 → 请求核销 → 确认，断连后恢复 | 不提前显示送达/已核销，不重复交付或核销 | 隔离模型通过；真机未测 |
| **T4 离线奖池上设备** | A 投池并交付，B 离线积分快照抽取，再见面同步核销 | 扣 15 分与领取原子完成；同券唯一；结果可对账 | 隔离模型通过；真机未测 |

**候选分层：** 业务动作 → 物理触发（可替换）→ 传输（MPC 或 Network）→ 券/积分事务回执 → 本地持久化与 UI。物理接触仅用于触发，不替代身份认证和领取确认。

**当前决策：历史调研允许进入 M3；V7 的新增机会机制另有 M4 技术设计，但尚未在正式 App 中验证。** 真机发现/传输、身份核验、物理碰触触发误报率与跨设备券交易已列为 M5/M6 必测项，不阻塞 UI 原型。若最终检测效果无法达标，MVP 保留附近发现与双方确认的可用交换流程；将物理轻碰视为需额外真实设备证据的增强能力，不得将其表述为已支持的功能。

## 参考

- [Apple Multipeer Connectivity](https://developer.apple.com/documentation/multipeerconnectivity)
- [Apple Nearby Interaction](https://developer.apple.com/documentation/nearbyinteraction)
- [Apple TN3213](https://developer.apple.com/documentation/technotes/tn3213-moving-from-multipeer-connectivity-to-network-framework.md)
- [DoubleBump](https://www.doublebump.com/)
