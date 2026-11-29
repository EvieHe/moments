# M4 / A · 离线优先架构、数据模型与不变量

> 产品基线：[PRD V7](./PRODUCT_MVP_PRD.md)；交互：[D2](./M3_D2_ALL_SCREEN_WIREFRAMES.md)、[D4](./M3_D4_INTERACTIONS_MOTION.md)。
> **技术设计交付，不代表已开发。** 目标 iOS17+；正式 SwiftUI 业务代码仍不得修改，直到用户统一批准设计与开发门槛。

## 1. 架构选择与非目标

```mermaid
flowchart TB
  UI["SwiftUI · 时光/约会/礼物/编辑器"]
  UC["用例层 · 记录、签到、心愿、制券、赠机会、抽奖、核销"]
  Store["LocalRepository / SQLite WAL + 图片文件"]
  Out["Operation Outbox / Inbox + SyncCheckpoint"]
  Transport["PeerTransport · MPC适配器 / Network适配器"]
  Peer["TA 的同构 Moments"]
  UI --> UC
  UC --> Store
  UC --> Out
  Out --> Transport
  Transport <--> Peer
```

- **离线优先**：本地记录/今日打卡/心愿/草稿/已交付到本机的奖池券与抽奖机会不依赖互联网，抽券在本机立即完成。发送/分享/兑现涉及另一部设备，需前台临近连接及真实回执，不提供伪“云同步”。
- **明确共享**：默认不共享整本笔记。分享一条 Memory/一条 Wish、交付券/批量投池/赠机会、核销均由当前对象显式发起。统一 X0 链接层携带对象，不重复选择。
- **本地存储**：推荐 SQLite3（WAL + 外键 + 单写串行事务），结构化数据均在同一 SQLite 事务；照片继续作为受控目录中的独立文件，新增/删除采用 staging + 提交后的清理。旧版整本 notebook.json 只用于迁移，不继续作为跨领域权威账本。
- **非金融系统**：积分和机会均没有人民币/现金等值或交易渠道。需防重复点击、丢包、无意回滚；不承诺抵御越狱后本地数据库恶意修改、故意伪造时钟或攻击者拥有双方密钥的情形。
- **运输层隔离**：协议与传输接口无关。iOS17 既有 MPC 代码可以先诊断并做可控适配，未来 Network 框架替换；NearBy Interaction 只负责可能的距离/动作提示，**不能充当身份认证和事务落地**。

## 2. 领域对象与所有权

| 对象/表 | 最小字段（省略通用 created_at/updated_at） | 权威端 | 关键唯一约束 |
| --- | --- | --- | --- |
| identity | local_key_id, public_key, peer_fingerprint, pair_epoch, verified_at | 每台本机 | 本机唯一；某一时刻至多1个绑定TA |
| memory | id UUID, author_key, event_day, body, mood, revision, deleted_at | 作者设备 | id，(id,author_key,revision) |
| memory_photo | id, memory_id, file_name, sha256, bytes, sort_index | 作者设备 | 文件哈希/引用检查 |
| checkin | id, owner_key, local_day, timezone_id, is_done, revision | 本地打卡人 | (owner_key,local_day) |
| point_event | id, owner_key, event_key, delta, kind, local_day | 本地积分所有人 | event_key 不可重复，如 checkin:YYYY-MM-DD |
| wish | id, owner_key, title, city, theme, tags_json, status, fulfilled_memory_id | 创建者 | id；status∈{wanted,done} |
| voucher | id, issuer_key, receiver_key, title, text, route, state, current_op_id, redeemed_op_id | 发行权由 issuer；领取后状态部分由 recipient | id；route 交付后不可改；只能唯一兑现 |
| draw_chance_grant | grant_id, sender_key, receiver_key, qty, batch_id, signature, received_at | 发行人授权；接收人可用余额 | grant_id 唯一，qty>0 |
| draw_chance_spend | draw_op_id, receiver_key, grant_id, slot_index, voucher_id, qty=1, consumed_at | 接收人设备本地单次抽取 | draw_op_id 唯一；(grant_id,slot_index) 机会槽位唯一；voucher_id 的池中领取唯一 |
| operation | op_id, actor_key, recipient_key, action, payload_hash, state, retry_count, related_object_id, pair_epoch | 发起方本地 Outbox、接收方 Inbox | op_id 唯一；同 ID 不得有不同 payload_hash |
| exchange_receipt | op_id, ack_by_key, payload_hash, result, signed_at | 对端在真正持久化后签发 | (op_id,ack_by_key) 唯一 |
| shared_item | item_type, item_id, peer_key, shared_revision, share_op_id | 明确分享者 | (item_type,item_id,peer_key,revision) |
| sync_checkpoint | peer_key, last_seq, last_event_id, reconciled_at | 各自本机 | peer_key 唯一；只代表历史确认点 |

**PointEvent 与 DrawChanceGrant/Spend 绝对不可合并**：积分在 MVP 只增加/合法撤销，抽券永不扣积分；一次抽券只扣 1 条机会消费，不能接受“15分+1次机会”双重消费。

**明确区分数据拥有权与查看权：**
- Memory/Wish：默认只有作者拥有与读取，只有 ShareItem 显式成功才允许伙伴收到指定修订内容；伙伴只读，不可修改作者事实。
- Voucher：创建即本人草稿；送出或投池后才绑定接收者。直送券接收端可用；池券在抽中前内容**在 UI 上不可见**，本地数据库能存真实券面但必须限制上层查询 API，不可将池券误当可使用。
- DrawChance：赠送者有发行权；接收者一旦收到经校验的 grant 有**本机消费权**；赠送者可以查看已签发且最近已同步的消费结果，但不可以离线擅改接收者余额。
- CheckIn/Points：积分与个人打卡归属明确；若 UI 展示双方打卡点，需要有单项分享同意，不因为首次配对默认自动共享整本旧笔记。

## 3. 事务边界与必须验证的不变量

### 3.1 积分生成

- 打卡：local_day 在本人当前本地日历完成一次；累计第1–7日 +5，第8–14日 +6，……最高+10；断一天重置奖励档，但历史 PointEvent 不丢。唯一事件 key=checkin + owner + local_day；并发重复请求只有一条。
- 每个自然日首条**新建当天**回忆成功才发记录 +3；历史补记、编辑、导入、他人分享不追分。同日删除/再建不允许重新领。
- 日历时区：记录原始 timezone_id 和 local_day，在同一次设备本地事务中决定。跨时区出差可能影响连续计算；规范按**提交动作时系统日历当地日期**记录，唯一 YYYY-MM-DD 防止重复；故意修改时间不是可保证防御。
- 严格本地写入：插入 checkin、point_event、内部 revision，在一个 SQLite transaction 完成；反馈必须在 commit 成功后显示。

### 3.2 发券与捆绑送机会

- 草稿 voucher 可多次编辑，正式交付 route 单选 direct/pool；同 voucher_id 成功交付后不可再走另一条路线。
- 机会 grant.qty 为正整数、发送方 fingerprint 等于已绑定伙伴、接收方 fingerprint 等于自己，且 grant_id 唯一。**不可自己给自己发**，已确认交付的机会不能单方撤回。
- 单独赠送的 GrantEnvelope 与投池送券的 VoucherEnvelope 可分开；若用户**显式勾选同时赠 N 次机会**，创建一个 CompoundBatch Envelope，接收方一个本地事务插入全部新券+一个 grant，失败则全部回滚；签回执之后才能显示两者均到达。
- 只有机会无券、只有券无机会都合法，不催另一方；两者不在业务上强制数量一致。

### 3.3 离线抽券

一次 DrawUseCase 中：
1. 确认当前配对身份和本机账本可消费状态；检查尚未消费的机会余额≥1，当前接收人的真实池内券数≥1。
2. 固定 draw_op_id。重试同一 ID 时先查已有 draw_chance_spend 并直接返回原 voucher_id，不二次变更。
3. 用 SystemRandomNumberGenerator 在当前符合条件且按 ID 固定排序的真实券列表中均匀选一张；没有券时报错、不扣机会。要明确池内只会存在来自**已确认的同一 TA**的券。
4. 同一 SQLite transaction 插入 spend(draw_op_id,qty=1,voucher_id)，并将选中的券 state=usable、记录 claim_op_id，更新本机事件日志与待同步 outbox。依靠 UNIQUE 索引和串行写入，禁止同券重复领取/同次机会重复扣除。
5. commit 成功才展示封套开启动效；失败全部回滚。积分表**不出现扣减事件**。

### 3.4 双端核销（不能声称严格同步提交）

- 接收方仅在自己已获得的可用券上创建 RedemptionRequest(opID,voucherID,claimProof)；收到同操作重试不得创建新核销权。
- 发行方核验身份、券唯一性、领券/直送凭证与当前状态后**明确主动确认**，签发 RedemptionApproval 并持久化自己已批准记录，暂记 pendingReceiverAck。
- 接收方获得有效签名 Approval 后，自己持久化 redeemed 并发 ReceiptAck；发行方收到 ACK 后可显示最终 confirmedRedeemed。
- **网络无法保证两端物理原子提交**：发行方已批准而对端断连时，发行方只能显示“已确认，等待 TA 接收结果”，接收方未拿到 Approval 时显示“待确认”；不能两端同时凭本端点击称“已兑现”。
- 对端重试发送同一 Approval/ACK 可恢复；恢复后两边最终已兑。未发起核销的可用券一直可使用，没有“稍后兑现”业务动作。

## 4. SQLite 物理约束（关键索引草案）

| 表 | 推荐约束与索引 | 目的 |
| --- | --- | --- |
| memory | PRIMARY KEY(id), INDEX(event_day DESC), INDEX(author_key,event_day) | 日历/回忆列表 |
| checkin | UNIQUE(owner_key,local_day) | 每天最多1打卡 |
| point_event | UNIQUE(owner_key,event_key), INDEX(owner_key,local_day) | 积分事件去重 |
| voucher | PRIMARY KEY(id), INDEX(receiver_key,state), INDEX(issuer_key,state), UNIQUE(redeemed_op_id) WHERE NOT NULL | 单券状态、已兑判重 |
| draw_chance_grant | PRIMARY KEY(grant_id), CHECK(qty>0), INDEX(receiver_key) | 重复授予不多加 |
| draw_chance_spend | PRIMARY KEY(draw_op_id), UNIQUE(grant_id,slot_index), UNIQUE(voucher_id), CHECK(qty=1) | 单次机会消耗与券唯一领取 |
| operation | PRIMARY KEY(op_id), INDEX(recipient_key,state), payload_hash | 重放一致 |
| exchange_receipt | UNIQUE(op_id,ack_by_key) | 回执落地去重 |
| shared_item | UNIQUE(item_type,item_id,peer_key,shared_revision) | 避免旧整本同步和单项分享冲突 |

**一致性策略**：所有结构化对象与 Outbox 使用同一 SQLite 数据库，提交临时文件图像采用 staged file + hash 验证 + 完成后定期 GC。SQLite WAL 只解决**本机**并发原子性；不承诺双机分布式强一致。

## 5. 最少模块边界（供 M5 开发）

- Views：TimeHome/Calendar/DiaryEditor/WishList/WishEditor/GiftInbox/GiftPrepared/VoucherDetail/ChanceGrantSheet/ExchangeSheet/Settings/PointsLedger。
- UseCases：SaveMemory、ToggleTodayCheckIn、SaveWish、DeliverVoucher、GrantDrawChances、DrawVoucher、RequestRedemption、ApproveRedemption、ExplicitShareItem、RestoreBackup。
- Repositories：MemoryRepository、WishRepository、VoucherRepository、PointLedger、ChanceLedger、OperationJournal、PhotoStore。
- Services：PeerIdentity/PairingVerifier、PeerTransport、ExchangeCoordinator、BackupRecovery、Clock/RandomProvider（必须可注入便于测试）。
- **依赖方向**：UI只调用用例，用例通过事务仓储和Outbox完成，Transport 不直接写 UI 或跳过鉴权修改数据库；本地抽券不需要 Transport 在线。

## 6. M4 技术评审风险

1. 没有服务器且可离线抽时，重装旧备份后可能“重复消费”机会；必须按 [M4 / C 恢复策略](./M4_MIGRATION_PRIVACY_RECOVERY.md) 限制风险性操作，无法保证恶意攻击绝对防护。
2. 为身份安全需要配对指纹和显式核验；旧的 deviceID UUID/短昵称不够。
3. 大照片/长期事件流水会超过旧全文件 JSON 快照的有效范围，数据库和照片目录分离才能降低整个文件重写风险。
4. 双向核销必须容许 pendingReceiverAck，中断恢复时状态文字不能违背真实账本。
5. 投池与机会打包的独立来源必须满足**同批落地或均不落地**，不能为了 UI 简洁跳过实际事务层。
