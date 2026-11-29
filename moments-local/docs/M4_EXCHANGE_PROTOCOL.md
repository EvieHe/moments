# M4 / B · 近距离身份、共享权限与业务交换协议

> 与 [PRD V7](./PRODUCT_MVP_PRD.md)、[M4 数据模型](./M4_ARCHITECTURE_DATA_MODEL.md) 配套；不含正式实现代码。
> 目标：在**设备真实离线、重复点击、断连和丢失 ACK**条件下，发券、赠机会、分享、抽券结果与核销能够恢复。**可重试不等于跨设备绝对强一致。**

## 1. Apple API 技术选择

当前工程 iOS17+，旧通信实现使用 MCNearbyServiceBrowser / MCNearbyServiceAdvertiser / MCSession（required encryption）。目前已有**模拟器编译通过**，未有双机无线通信或身份核验的真实实验。

**默认建议**：M5 把现有 MPC 先封装为 PeerTransport 适配器用于支持 iOS17 的首版；隔离核心的 ExchangeEnvelope/UseCases，以便后续适配 Network framework。苹果 TN3213 已建议迁移 MPC，并介绍新的 Network API（其中 NetworkBrowser / NetworkListener / NetworkConnection 属较新系统 API），不能未经兼容性判断就在 iOS17 项目中直接要求其最新实现。

苹果资料对 required encryption + nil securityIdentity 存在上下文差异：TN3213 说明 required 安全模式的身份要求，官方 ARKit 多人范例又用过 nil securityIdentity + required 的构造调用。**静态审查不能断言一定无法连接，也不能断言足够安全**。真机与安全验收需核实 actual transport 加密和签名身份校验。

- [Apple TN3213](https://developer.apple.com/documentation/technotes/tn3213-moving-from-multipeer-connectivity-to-network-framework)
- [Apple Multipeer Connectivity](https://developer.apple.com/documentation/multipeerconnectivity)
- [Apple Nearby Interaction](https://developer.apple.com/documentation/nearbyinteraction)
- [Apple ARKit 多人范例](https://developer.apple.com/documentation/ARKit/creating-a-multiuser-ar-experience)

**物理触碰本阶段不是可靠通信承诺。** UWB/NI 可在兼容机型提供距离/方向信息，还需交换 discovery token；并不直接提供通用“碰一下完成券交易”API。可将轻触/靠近识别作为触发层增强，**不负责认证或交易提交**。MVP 基础交付路径是前台附近发现 + 双方明确确认；实体“碰一碰”成功率和权限需在 M5/M6 真机实测。

## 2. 设备身份与首次绑定

- 每次安装生成 P-256 应用签名密钥对（CryptoKit），私钥保存在 Keychain、标记为本机访问控制；**不得把私钥作为普通 JSON/Moments 备份导出**。对应 publicKey 指纹用于识别，设备显示名称只用来帮助人工分辨，不是授权依据。
- 初次连接：A、B 交换各自 publicKey、freshNonce、protocolMinMax；各自对 handshake transcript 做签名确认拥有私钥；双方基于排序后的公钥和 nonce 显示一致的 6 位短校验码，让两人当面核对并**分别点“确认是 TA”**，核验后持久化 peerFingerprint 与 pairEpoch。
- 如果校验码不相同、nonce 不匹配、签名无效或第三台设备冒用昵称，必须阻止写入任何共享/券/机会数据。重连只信任相同 partner publicKey + pairEpoch；新设备更换/失去 Keychain 需显式重新配对与对账，不允许静默替换。
- 真实 UI 保留简洁，但首次设备身份确认是安全必要步骤，不应被极简主义隐藏。6位码只是现场人工核对的辅助，不抵御所有社会工程或物理攻击。
- 未配对可本地记录、打卡、心愿、做券；一旦明确要分享/送机会/送券/核销才启动配对。

## 3. 业务信封定义（技术层，不展示为 UI 标签）

```text
ExchangeEnvelope {
  protocolVersion: 1,
  messageId: UUID,
  operationId: UUID,           // 用户发起的逻辑动作，跨重试恒定
  pairEpoch: Int,
  senderFingerprint: String,
  recipientFingerprint: String,
  senderSequence: UInt64,
  operationType: enum,
  payloadBytes: Data,          // 确定性编码，签名覆盖原始bytes
  payloadHash: SHA256,
  signature: ECDSA_P256,       // 签名覆盖版本、两端、epoch、opID、hash
  createdAt: ISO8601
}

Receipt {
  operationId: UUID,
  recipientFingerprint: String,
  payloadHash: SHA256,
  result: accepted/rejected/conflict,
  appliedSequence: UInt64,
  signature: ECDSA_P256
}
```

- 严格验证签名、pairEpoch、目标方、schemaVersion、payloadHash、字段大小/深度、单对象数量上限。接收方先在 SQLite inbox 唯一约束上查 operationId；相同 ID + 相同 hash 返回原 ACK，不重新写；**相同 ID 不同 hash 视冲突拒绝**。
- 收到未知类型/高于可读 schema 版本，不落地、不静默忽略成已完成；应保留错误与前台兼容提示。
- 只发送这次具体授权选中的对象（及其必要照片），不能在 connect 成功时偷传完整 inventory。
- 传输数据应保持 transport 加密且应用级签名；相片/文字用内容哈希校验，过大附件切块（候选每片≤1MiB），断点安全续发；实际 size 上限在 M5 根据设备验证确认，旧版一次资源包不能作为永久协议限制。

## 4. 操作类型与协议结果

| 类型 | 发送方必须持有 | 对端接收后的原子处理 | 回执后发送方 |
| --- | --- | --- | --- |
| ShareMemoryRevision | 明确选中的本人的 Memory ID + 修订 | 校验作者与签名，插入/更新只读分享副本及照片引用；不得覆盖本人原记忆 | 记录本次修订已共享，**不继续自动共享以后更新** |
| ShareWishRevision | 明确选中的本人的 Wish ID + 修订 | 保存只读副本，不把对方的心愿混到自己的未共享本地心愿里 | 标记指定版本已送达 |
| DeliverVoucherDirect | issuer 未交付且无正在冲突的 route | 插入唯一 Voucher ID，接收人立刻可用 | 对应原券标“已送达” |
| DeliverVoucherPool | issuer 未交付且路线锁定 pool | 插入唯一 Voucher ID 与封套池状态，**尚不可用** | 对应原券标“已投入奖池” |
| GrantDrawChances | issuer 是绑定 TA，qty>0、grantId 唯一 | 记录 grant，机会余额增加 qty；不可自己发给自己 | 已确认送达 N 次 |
| CompoundPoolAndGrant | 同批列出待投池券IDs+明确赠送 qty；独立 grantId | **单个数据库事务全部插入券和 grant，或全部不插入** | 同批 ACK 后整体显示完成 |
| DrawResult | 接收方离线抽中后的 consumeSlot 与 voucherID | 发行方对账：更新该券在自己设备最近确认的领取状态，检查 slot 和券是否已被不同事件使用 | 仅保留已同步事实，不修改接收方积分 |
| RedemptionRequest | 持有人持有原券及必要 claim 凭证 | 发行方核验唯一性，等待**人主动确认** | 发行方还没批准时双方都不能宣称已兑 |
| RedemptionApproval | issuer 人工确认；签发同一 redemption op | 接收方收到批准证据并在本地置已兑现，回 ReceiptAck | 发行方在收到 ACK 后转最终已兑 |
| ReceiptAck / QueryOperation | 双端引用已知 op ID | 查询或重发相同回执，不重复应用 | 恢复收发双方最后已确认状态 |

**券发行人不能在线下自己选择哪个奖品已经被对方抽中**：抽取由接收方本地合格池的随机结果决定，发行方稍后收到 DrawResult 才得知该事实。

## 5. 赠机会与本机消费的粒度

- Grant 代表一条授予 N 次机会的授权事件，唯一 grantId 与发送方数字签名；接收人收到并验证后在本地用它进行 N 次消费。
- **推荐精细消费证据**：每个 Spend 持有独立 drawOpID，并引用 (grantId, slotIndex) 一对唯一机会槽位，slotIndex 在 0..qty−1。SQLite UNIQUE(grantId,slotIndex) 限制单槽位一次，UNIQUE(voucherId) 保证同券不会被两次抽走。跨多个 grant 时按已收到顺序消耗未用槽位即可，UI 不展示这些细节。
- 一次抽奖的原子事务：ClaimAndSpend(drawOpID, grantId, slotIndex, voucherId)；在同一 SQLite commit 插入 spend、把 pool voucher 变 usable、加入待发送 DrawResult。**积分流水既不参与读门槛，也没有扣费。**
- 同一 drawOpID 重试永远返回首次抽中的同一 voucherId；不可再次随机。发券人离线时接收方可按本地已验证且未冻结的机会槽位抽券。
- 恢复旧备份后本地旧机会账本可能与已发给发行方的 DrawResult 不一致；恢复前或对账前**冻结机会消费/新核销**，对账完成后才解除。无服务器下不能承诺抵御恶意克隆后双倍花费。

## 6. 4 个完整消息流程

### F1：只送 N 次抽奖机会

```mermaid
sequenceDiagram
    participant A as 赠送者 A
    participant B as 接收者 B
    A->>A: 创建 grantId + qty N，持久化 Outbox
    A->>B: 签名 GrantDrawChances(opId,grantId,N)
    B->>B: 验证身份；唯一grantId入账（原子）
    B-->>A: 签名ACK(opId, accepted)
    A->>A: 记录真实已送达
    Note over A,B: ACK 丢失则用同一 opId 重试，B返回同一 ACK
```

### F2：投池时主动同批赠机会

```mermaid
sequenceDiagram
    participant A as 制券者 A
    participant B as 接收者 B
    A->>A: 锁定待投券IDs + grantId；用户明确勾选赠N次
    A->>B: 签名 CompoundPoolAndGrant(batchOpId,券集合,N)
    B->>B: 验证全部券、唯一性、机会grant
    alt 全部合法
        B->>B: 同一 SQLite transaction 插入券+grant+Inbox
        B-->>A: accepted ACK
        A->>A: 原券/赠机会批次一并确认送达
    else 任一冲突或数据库失败
        B-->>A: rejected/conflict，不入任何对象
        A->>A: 原批次保持失败待处理
    end
```

### F3：接收方独立离线抽奖、之后对账

```mermaid
sequenceDiagram
    participant B as 接收者 B
    participant A as 发行方 A
    B->>B: 查有效机会槽位和真实封套池
    B->>B: 本地原子提交 slot -1 + 券状态 usable
    B->>B: 持久化后才展示开封
    Note over A,B: 此时 A 可离线；A 不能显示“TA还没抽”
    B->>A: 以后发送签名 DrawResult(drawOp,slot,voucherId)
    A->>A: 校验来源和未冲突的槽位/券
    A-->>B: ACK；双方记录已同步事实
```

### F4：双方核销，不能假装分布式原子

```mermaid
sequenceDiagram
    participant B as 券持有人 B
    participant A as 发行人 A
    B->>A: RedemptionRequest(opId,券id,领取证明)
    A->>A: 等人确认；持久化已批准/待接收方ACK
    A-->>B: 签名 RedemptionApproval
    B->>B: 验证签名后 commit 已兑现
    B-->>A: ReceiptAck
    A->>A: 最终已兑
    Note over A,B: 任一步断线重发同一 opId；A等待ACK时只显示“已批准待回执”
```

## 7. 失败恢复与冲突收敛

| 故障 | 源端可见 | 恢复动作 | 防重复机制 |
| --- | --- | --- | --- |
| 搜不到TA或拒绝连接 | 原券/赠予意图“等待交付”，不改变对端 | 回原对象重新发现 | 未发送不产生新的已交付状态 |
| B已持久化券或机会但 ACK 丢失 | A仍“回执未知”，B已拥有 | A用同 opId QueryOperation/重发信封 | B inbox 幂等返回先前ACK |
| 投池同时赠机会数据不全 | A原批次失败 | 同 batchID 重试，B重新整体验证 | B只允许全部提交或全部回滚 |
| B 离线连续抽多次 | A显示“上次同步时池中” | 下次连接B汇报签名 DrawResult 列表 | slotIndex和券ID双唯一 |
| 两个 draw 同时点 | 本机只提交一笔，另一笔等串行锁后重新验条件 | 保留已成功结果 | drawOpID与机会槽位唯一 |
| 发行人批准核销后断连 | A显示已确认待回执，B可能待批准 | 重发相同 RedemptionApproval | 以签名批准事件为依据 |
| 两机重装或恢复 | 风险操作冻结且保留本机资料 | 重配对→双方对账 | 不离线导入可再次消费的旧机会 |
| 协议版本不兼容 | 清楚显示无法本次交换 | 更新或使用兼容协议，不悄悄降级隐私 | 严格 schemaVersion 和签名校验 |
| 恶意第三方设备冒用 | 阻断并报告“不是已绑定TA” | 重新走显式身份核验 | 钥匙指纹+配对 epoch |

## 8. 可验收的安全与隐私限制

- 应用层身份和传输层安全是两层：已加密的无线会话不代表已绑定正确的 TA；必须验证 peer publicKey 的持有权及现场确认。
- 未经单项分享许可，自动 inventory 差量包不得包含用户全部 Memory/照片/CheckIn/私有愿望；历史代码此行为必须停用或迁移。
- **不具备云服务器的恶意备份回滚绝对防御**。对有冲突的 voucher/spend 进入 quarantine，并拒绝额外消费或重复兑现，待双方重新连接对账；不要删除真实历史回忆掩盖冲突。
- 每次 Exchange 的操作意图和物品保持在原 UI，用户取消时不会把已真实收下的券/机会单方撤回。成功与否以对端可验证回执为依据。
