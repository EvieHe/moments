# M4 / D · 开发交接合同、测试矩阵与实施顺序（正式开发前）

> 上游：产品 [PRD V7](./PRODUCT_MVP_PRD.md)；完整 UI [D1](./M3_D1_NAVIGATION_WIREFRAMES.md)/[D2](./M3_D2_ALL_SCREEN_WIREFRAMES.md)/[D3](./M3_D3_VISUAL_SYSTEM.md)/[D4](./M3_D4_INTERACTIONS_MOTION.md)/[D5 浏览器演示](../prototypes/m3-v7/index.html)；技术 [架构](./M4_ARCHITECTURE_DATA_MODEL.md)/[协议](./M4_EXCHANGE_PROTOCOL.md)/[迁移](./M4_MIGRATION_PRIVACY_RECOVERY.md)。
> 本文是**开发批准门槛**：定义代码模块、验收与真实未验证项；不代表下面的测试已经通过。

## 1. 交接给开发的具体接口（目标，不是当前已存在的 Swift API）

```text
protocol LocalMemoryUseCases {
  saveMemory(draft, sourceContext) async throws -> MemoryID
  checkInToday() async throws -> CheckInReceipt
  saveWish(draft) async throws -> WishID
  fulfillWish(wishID, memoryID?) async throws -> Void
}
protocol GiftUseCases {
  saveVoucherDraft(draft) async throws -> VoucherID
  prepareDelivery(voucherIDs, route, optionalChanceQuantity) async throws -> OperationID
  prepareChanceGrant(quantity) async throws -> OperationID
  drawOne(operationID) async throws -> DrawReceipt  // 机会−1 + 池−1 + 原券可用
  requestRedemption(voucherID) async throws -> OperationID
  approveRedemption(operationID) async throws -> OperationID
}
protocol ExchangeUseCases {
  ensureVerifiedPairing() async throws -> PartnerFingerprint
  begin(operationID) async throws -> ExchangeState
  retrySameOperation(operationID) async throws -> ExchangeState
  receiveAndApply(envelope) async throws -> SignedReceipt
  reconcile(peerFingerprint) async throws -> ReconcileReport
}
protocol BackupUseCases {
  inspectLegacyV1() async throws -> MigrationReport
  migrateIfNeeded() async throws -> MigrationReport
  exportBackup() async throws -> URL
  restoreAndQuarantine(url) async throws -> RecoveryReport
}
```

**所有 UI 只依赖领域用例与只读 view models**，不在 SwiftUI Button 回调里直接改 voucher.state、chance count 或同步 inventory；持久化的 event key 和 operationID 都由用例生成且可注入/重试。存储仓储与 PeerTransport 都要依赖注入 mock 实现。日期/随机源须可在单元测试固定。

## 2. 当前文件→开发工作包映射

| 当前仓库 | 后续职责 | 迁移说明 |
| --- | --- | --- |
| Moments/RootView.swift | 三主 Tab、固定＋、导航栈/来源返回契约 | D1/D2 审批后才重构；不加欢迎演示壳 |
| Moments/CalendarScreen.swift | T0/T1 同页月历；今日长按 | 保留已有效的日历显示/手势逻辑，历史只能补写回忆 |
| Moments/MemoryCoverCarousel.swift | 轮播：0/1/多条、可阅读、Reduce Motion | 复用已有真实照片轮播，不另造第二个首页 |
| Moments/EntryEditor.swift + MemoryViews.swift | E0/T2；照片、文字、心情、来源上下文 | 从心愿进入应携 wishID 并成功后关联 |
| Moments/NotebookStore.swift + Models.swift | legacy v1只读迁移、Memory/Wish/Point/Grant/Voucher新仓储 | 不直接在旧 JSON 中追加复杂权益交易 |
| Moments/NearbySyncCoordinator.swift + SyncModels.swift | PeerTransport adapter 与新版 ExchangeCoordinator | **必须禁止“连接即全本自动同步”的旧行为**，改用户明确选择内容的信封 |
| Moments/NotebookSettings.swift | S0/S1/S2、备份风险提示、积分明细 | 积分只读，机会显示在礼物，不混账 |
| MomentsTests/NotebookStoreTests.swift | 保留 legacy 回归 + 新仓储/协议独立测试 | 测试对比迁移前后原照片/记录；确认隐私不倒退 |
| Spikes/M2Transaction/** | 旧 V6 逻辑历史技术证据 | **不能直接把15积分 draw 代码当 V7 生产实现**，M5 需新版 chance grant/spend 测试 |
| prototypes/m3-v7/index.html | 只供人类 UI 评审 | 不作为 iOS 产品代码、后端或真实身份凭据 |

## 3. M5 建议实现顺序：必须逐层验收，不按页面拆碎

1. **M5-0 安全迁移与存储基座**：SQLite schema/事务抽象、PhotoStore staging、legacy v1迁移和回滚；跑旧数据样本回归。没有用户资料可靠性就不开发券交易。
2. **M5-1 单机生活主线**：PRD V7 的时光、日历、E0、W0–W3、个人 PointEvent。复用/替换旧 UI，仅一个 Moments 主入口；确认打卡/日记积分不再连接抽券。
3. **M5-2 单机礼物与机会事务**：完整券草稿、券状态、OpportunityGrant Inbox、机会 slot spend、奖池池内抽券，单设备多角色模拟。所有单机库存/余额变更以 SQLite 原子事务完成。
4. **M5-3 加密身份+按项交换**：在 iOS17+ 的 PeerTransport 适配上完成握手、签名 Envelope、Inbox/Outbox、重复 ACK、回执查询、分享逐项授权。先证明文字/小券交换，再加大图片传输。
5. **M5-4 双人礼物闭环**：单独赠机会、单独投池、同批两者、抽券后异步对账、兑换 request/approval/ACK、第三机冒名阻断和恢复对账。
6. **M5-5 全量 UI/动效统一**：D3 token 与 D4微交互落到同一个 App，不建立另一个预览 App 或“进入 Moments”按钮；按 D2所有空/错态打磨。
7. **M6 双机与恢复验收**：两台 iPhone 实测前台发现、双方确认、照片/券/机会互发、身份核验、断连重试、备份/升级；物理碰触触发属于条件性增强，不能以模拟器测试通过作交付声明。

**每一阶段都应先保住上一阶段的资料、测试和用户路径。** 不允许为了让 UI 看起来完成而跳过底层事务和对账。正式开发开始前必须有用户批准。

## 4. 单元/集成测试：最小 P0 集合

| ID | 测试行为 | 必须观察 |
| --- | --- | --- |
| P01 | 今日第一次打卡 | 成功 +5；同一日第二次请求 0 分 |
| P02 | 连续7/8/14/15/35/36天及断签 | +5→+6…+10；断签次日从 +5，历史积分不清零 |
| P03 | 当天首次新日记、编辑、删除再建 | 首次 +3，后续0；取消/失败不发分 |
| P04 | 在昨天日历补写回忆 | 可保存历史事实、无历史打卡及积分追发 |
| P05 | 只靠自己积分快速累计、但没有机会 | **不能抽券**，积分可查且不变 |
| P06 | A创建券草稿但没有配对 | 保存、退出、重开仍可找到，TA看不到 |
| P07 | 一张券直送或投池二选一 | 同券不能重新交付另一途径 |
| P08 | A只投券给B，B没有机会 | B封套数>0，按钮不可抽，积分余额无关 |
| P09 | A只送2次机会给B，B池空 | B次数=2，无法抽但次数不失效 |
| P10 | A同批投2券+1机会成功 | B原子获得2张封套+1次；双方回执真实 |
| P11 | 同批发生签名错误、部分附件缺失、SQLite出错 | **整批0对象落地**，A不可称送达 |
| P12 | grantId重复交付十次 | B只增加一次qty |
| P13 | grantId相同但payloadHash不同 | B拒绝冲突，不多增加机会 |
| P14 | B有1次机会+1池券，抽一次 | 机会−1、池−1、可用+1，**PointEvent完全不动** |
| P15 | B有2次机会+3池券，抽1次后重播同drawOp | 再调用不会再次随机/扣一次机会 |
| P16 | B机会余额=0或池为空 | 抽拒绝且所有表保持原状 |
| P17 | B在两次并发点击抽奖、仅有1次机会 | 仅一个draw提交，其余正确拒绝，不出现负机会 |
| P18 | 本机抽奖写盘失败/强退恢复 | 不允许积分/机会/券状态部分更改 |
| P19 | B脱网抽券，A之后收到DrawResult | 签名/slot/券ID去重、双方收敛 |
| P20 | 核销尚未请求且券保存半年 | 可用且无有效期/延后按钮 |
| P21 | 发起核销、A确认、Approval回包丢失 | A显示“已确认待回执”，B仍等待；重发同op后最终两端已兑 |
| P22 | 已兑券重复请求核销/重复ACK | 不能产生第二次兑现或新券 |
| P23 | A→B消息落地成功但ACK丢失 | A同op查询/重发，B只写一次并返回旧ACK |
| P24 | 未绑定设备C伪造B昵称/签名 | 不得读到/收到任何 private Memory或Voucher |
| P25 | 首次配对双方校验码不同 | 拒绝绑定，不写受保护资料 |
| P26 | A分享1条日记时B还有其它未分享日记 | 只能发送被明确选的修订，绝不全本同步 |
| P27 | v1含照片、打卡、同步过的TA回忆的资料迁移 | 所有历史资料保留；不自动外发；不批量追发积分 |
| P28 | 从旧v1备份恢复 | 只能恢复可读历史资料，不生成chance/voucher历史权益 |
| P29 | 恢复旧v2权益备份且对端离线 | 风险操作冻结，恢复本机时光仍可正常阅读 |
| P30 | 断开网络/后台/退出编辑器并重新打开 | 草稿、未完成任务、回执可恢复，没重复对象 |

## 5. UI 评审任务与验收（在 D5 原型和 M6 真机双层执行）

| 任务 | 观察准则 |
| --- | --- |
| 第一次打开0条回忆 | 不用假数据或教程，找到“记录第一刻” |
| 0/1/多条回忆 | 1条不假轮播，多条真实卡可切，纵滑日历顺畅 |
| 只点日历今天 vs 长按今天 | 点仅查看，长按才完成积分事件 |
| 约会搜索/筛选/随机、实现关联日记 | 未保存不改心愿，保存后回原对象 |
| 只制券先保存、退出再回来 | 未送出库存中的同券可编辑/继续送 |
| 赠一次机会与只投池的两种空态 | 不出现“积分不足”“请TA补券”等错误词 |
| 投券同时主动勾选赠机会 | 两种物品的确认画面准确，默认关闭 |
| 抽中一张券 | 机会−1、池−1、积分不变；真实券面而非伪随机 |
| 角色A/B两边断连、确认核销 | 发行者已批准待回执与收券者最终已兑分别准确 |
| 恢复备份后的权益冻结 | 不丢本机回忆，也不出现可重复领取的券 |
| iPhone 320/375/393/430pt、VoiceOver、ReduceMotion | 中置＋和中间Tab点按分离、键盘避让、必要操作有无障碍替代 |

**D5 限制：** 浏览器原型允许模拟A/B/ACK，但不能模拟真实本机 SQLite、CryptoKit 加密、iPhone Nearby 或真实照片丢失；只有 M5/M6 真实测试可改变这些结论。

## 6. CI / 验收证据

- M5-0：每次提交跑 Swift 单元测试、迁移 fixture、SQLite in-memory与文件磁盘恢复。
- M5-2：跑 grant/slot/spend/draw 业务测试，其中随机源可注入；故障注入包括写盘失败、崩溃后再次打开、同operationID重放。
- M5-3：用可控 FakePeerTransport 模拟丢包、延迟、乱序、重复签名报文、第三方设备与不兼容版本。
- M5-4/M6：两真实 iPhone 同时运行，证据记录设备/OS版本、网络状态、权限、双方操作时间线、回执、最终券ID/机会余额；需遮蔽私人照片/消息内容，不能把个人数据进公开 CI 日志。
- CI 成功只是代码/模拟器层证据；正式碰一碰触发、Nearby加密身份、AirDrop/NameDrop兼容性**不能直接由编译绿灯证明**。

## 7. 必须由用户最终确认的发布边界

1. **首版积分只是累计与流水展示，没有消费用途。** 默认保留原 +5～10 / +3，不新设积分商城。
2. **已送达的机会和券不自动撤回/失效。** 送机会独立入口，投池时明确勾选同时送（默认关闭），本机同时有券和机会才抽。
3. **首次配对需要双方核验身份。** 不允许以“旧设备名同名”或“在附近”取代可信绑定。
4. **旧笔记默认私有，逐项显式分享。** 过去已交换的回忆仍保留在本机，但升级后不再暗中整本同步。
5. **恢复旧权益备份需要先对账。** 用户可随时看本机回忆，不能在未可信恢复机会账本时继续消费。
6. **物理碰一碰未实测，MVP 允许保底附近发现+确认；** 真正的物理触发需要 M6 证据才可宣传。
7. **高保真视觉与 D5 原型需在用户批准后进入 M5。** 未批准不改正式 Moments SwiftUI 业务代码。

## 8. 当前交接状态

**完成的是开发前的设计文档、原型和测试计划，尚未开始正式 App 开发。** 用户认可后，才能进入 M5-0。M4 不把设计稿中的模拟成功标注为实际安装包功能已可用。
