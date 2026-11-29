# Moments · 两部 iPhone「碰一碰」可行性调研

> 研究日期：2026-11-29 · 结论等级：公开资料验证 + 官方 API 文档；**尚未经过 Moments 两台真机实测**  
> 目的：判断“选券 → 碰一碰交付 → 对方碰一碰核销”能否作为真实产品交互，而不是依赖想象。

## 结论先行

1. **已有第三方 App 做出手机共同动作触发连接的实际产品。** DoubleBump 宣称“双机轻碰两下”连接双方档案；ContactMe 宣称“两人同时摇动手机”交换联系人。这证明此类**交互模式有现成产品案例**，不证明对方使用了苹果私有 NameDrop API，也不证明我们的发券/核销协议已可用。
2. **可用公开 API 支持“发现设备 + 传数据”，不等于直接调用系统 NameDrop。** MultipeerConnectivity 可发现附近设备并交换数据；Nearby Interaction 可在兼容 UWB 设备上获得距离与方向；Core NFC 公开文档主要面向 NFC 标签，不能视为任意 iPhone 对 iPhone 的通用 NFC 传输接口。
3. **MVP 可以先确保交换业务链路可靠，再验证物理触发是否可用。** 券/愿望/日记共用传输及回执协议；触发层可由“附近发现 + 双方确认”升级成“识别近距离/共同动作 + 双方确认”，不改变数据模型与业务页面。
4. **任何版本都不能声称物理接触必然 100% 被识别、无需启动 App 或解锁、系统级 NameDrop 同等体验。** 此类说法需设备级实验支持。

## 已有产品对比（实际链接）

| 参考 | 已有体验 | 证据边界 | 对 Moments 的启发 |
| --- | --- | --- | --- |
| [DoubleBump 官方站](https://www.doublebump.com/) / [App Store](https://apps.apple.com/us/app/doublebump-bump-twice/id6770075271) | 官方称双方打开 App、两机双击接触，使用 BLE 近距离与两端同时运动数据确认；交换个人资料并建立连接 | **是公开在售第三方 App 的具体“碰手机”案例**；未亲自安装实测；其用途是资料交换不是任意券核销 | 借鉴“用户双方准备就绪 + 双重动作确认 + 连接反馈”，不要照搬其社交业务 |
| [ContactMe – Shake to Connect](https://apps.apple.com/us/app/contactme-shake-to-connect/id6828567870) | App Store 描述双方同时摇手机，Bluetooth 辅助近距离匹配，双方接受后交换联系人 | 触发方式是“摇”不是碰；官方自述未独立复现 | 验证近场 + 共同动作 + 双方确认可做成第三方产品 |
| [NearBeam](https://apps.apple.com/dk/app/nearbeam-local-file-transfer/id6777431459) | 用户在 App 中**点选附近设备**，使用 Wi-Fi Aware 离线传文件（iOS 26+） | 英文“tap a nearby device”指点击屏幕上的设备条目，**不是两部手机物理相碰** | 证明新系统存在其他 P2P 传输能力，但 iOS 26 最低要求不适合当前 iOS 17 兼容线 |
| [苹果 AirDrop 官方说明](https://support.apple.com/en-mide/guide/iphone/iphcd8b9f0af/27/ios/27) | 支持兼容设备靠近启动系统 AirDrop 分享 | 属于 Apple 原生系统体验，不是 Moments 可直接复制的公开第三方 API | 用户感知与交互参考，不能据此承诺直接调用 |
| [Bump（历史 App，已关闭）](https://arstechnica.com/gadgets/2014/01/googles-bump-to-shut-down-this-month-team-will-focus-on-google-products/) | 曾通过手机碰触动作匹配双方、交换资料/照片 | 2014 年停止服务，依赖自己的服务器匹配，不是当前的离线实现参考 | 证明思路曾被产品验证，但不可作为当前 SDK 方案 |

## 苹果公开技术对应关系

| 能力 | API | 能做到 | 做不到 / 依赖条件 |
| --- | --- | --- | --- |
| 发现与数据交换 | [MultipeerConnectivity](https://developer.apple.com/documentation/multipeerconnectivity) | 发现附近运行同 App 的设备；加密会话、消息/资源传输 | 本身不提供“两个手机碰到才触发”的物理判定，不能假设后台长期可运行 |
| 设备距离/方向 | [Nearby Interaction](https://developer.apple.com/documentation/nearbyinteraction) | 与兼容 UWB 设备交互，报告距离/方向 | 需要发现并交换 token；设备/系统能力不统一，不能替代传输协议 |
| 同时动作识别 | Core Motion（需进一步原型验证） | 利用加速度时间序列作为用户有意动作信号 | 不能单靠某一台手机的动作判定“对方就在旁边”；必须关联近场设备和双端时序 |
| NFC | [Core NFC](https://developer.apple.com/documentation/corenfc/) | 扫描/写入支持的 NFC 标签等 | 公开接口不能直接当作一般第三方 App 的任意手机对手机券数据通道 |
| 近场设备配对（新系统可研究） | [DeviceDiscoveryUI](https://developer.apple.com/documentation/devicediscoveryui) | 提供近场配对 UI 和安全连接框架 | 是否适用于目标设备与最低系统版本需另行验证；不自动提供碰撞识别 |

## 建议的实验路线：必须用两台真机

**技术 Spike T1 — 最小 P2P 数据交换：**
- 两台不同设备，均装同版本 Moments、前台运行，完成发现、身份确认、传送小 JSON、接收回执。
- 断线/重试/重复包不得导致“完成两次”；传输失败必须可识别。
- 这是体验与数据可信度的基础，当前自动化单元测试不能替代。

**技术 Spike T2 — 物理动作识别：**
- 在 T1 的已发现设备之间验证 UWB 距离（兼容设备）和双端 Core Motion 共同动作两种路径。
- 记录误触发、漏触发、权限与设备差异；**仅做轻柔靠近与模拟共同动作，禁止用力撞击手机。**
- 目标事件不是“碰到就直接发”，而是“双方进入待交付状态 → 识别共同操作 → 双方确认 → 传输”。

**技术 Spike T3 — 业务交易：**
- 单张券 ID：A 创建 → A 向 B 发出 → B 确认 → B 请求核销 → A 确认 → 双端核销完成。
- 断开连接、重复接收、设备重装、恢复备份等情况不能出现双份可用券或单端错误成功。
- 失败显示“待确认”，允许恢复交换并按操作 ID 幂等继续。

**Go/No-Go：**
- T1 失败：先修基础传输，不进入跨设备交互开发。
- T1 通过、T2 失败：可发布靠近发现与明确确认方案，**不能宣传已支持物理碰触自动识别**；若用户坚持物理碰触必须首发，MVP 暂停直到解决。
- T1/T2 通过、T3 失败：不能发布券功能，继续做状态一致性。
- T1/T2/T3 通过：再做正式 UI 和业务集成。

## 对现有代码的判断

当前 moments-local 使用 MultipeerConnectivity：具备手动寻找、邀请与笔记数据同步代码，相关存储有删除标记、版本等处理。但尚未实测两台真机；没有物理距离检测或 Core Motion 双端动作匹配；没有券状态机、发券/核销的事务回执。不能把编译通过当成“碰一碰已实现”。

## 资料与证据等级

- 苹果官方 API 文档：支持 API 能力边界（较高可信）。
- App Store、第三方产品官网：确认实际发布与开发者公开自述（中等可信，尚未独立上手验证）。
- 物理碰触识别的可靠性、无网传输与券交易一致性：**待本产品两台真机实测**，不做无证据承诺。
