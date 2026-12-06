# V1.0 上线准备专项 / Release readiness
日期 2026-12-06；审计基线 497e4acbd23a1b248c672e8e44d1cad0b8187f8e。专项分支仅作暂存和审阅；feat/moments-personal 仍是唯一集成主线。合并前重新核对主线差异，保护 Bundle ID、签名、历史数据。冻结非必要扩张，不擅自删除已批准功能。无新服务端、无付费、无实名认证、无发布操作。
## 证据
已读取 AGENTS、README、HANDOFF、project.yml、主台账（重点审阅最新证据）、CI-ITERATION-OPTIMIZATION、EXPERIENCE-V31、sharing-v2/DESIGN、R01-COPY-REVIEW；抽查 PersonalRoot、PersonalStore、PersonalCapture、MomentsPersonalApp、NearbyPairing、NearbyWorkNetwork。未取得完整分支文件树，不能称全量源审计。CI 47662444028 基线：Linux、模拟器构建、unsigned iPhoneOS 编译成功；full gate 和矩阵测试在 jobs 响应为 skipped，不推断测试通过。历史 47651669468 105/105 unit、5/7 UI，日历点击及收藏菜单未关闭；分享 A 47658460836 107/107 unit、4/6 UI，仍需查最新修复证据。SH12 网络原型尚未接 UI。主台账所有未闭环项保留。
## 上线台账
DRAFT=文档/候选已写；PARTIAL=部分证据；OPEN=未完成；USER=本人决策或办理；PASS=实际满足全项。P0 未关闭不得上线。
| ID | 级别 | 交付/依赖 | 验收 | 状态 |
|---|---|---|---|---|
| REL01 | P0 | 完整隐私源/二进制审计 | 所有 SDK、API、网络、日志、文件、权限逐项追踪，实际运行证据 | PARTIAL |
| REL02 | P0 | Privacy Manifest / REL01 | 必要 API reason 正确；archive 内存在；Xcode privacy report 检查 | PARTIAL |
| REL03 | P0 | 权限中英、设置法律入口 | 权限按需，拒绝/取消/撤销可用，文案通过审核 | PARTIAL |
| REL04 | P0 | 隐私政策/条款/支持 | 准确双语，用户确认，公开 HTTPS 和 App 入口 | DRAFT |
| REL05 | P0 | 隐私标签/加密/年龄分级 | archive 和行为证据支持最终填写 | OPEN |
| REL06 | P0 中国 | APP 备案适用性/经营 | 主管部门及 Apple 明确答复或依法备案，地区决策 | PARTIAL/USER |
| REL07 | P0 | 功能冻结/SH12 | 近距交换通过安全及双机验证，或经用户同意延后 | OPEN |
| REL08 | P0 | 原生全回归 Q11/A07 | exact SHA，全量 unit/UI 和双 SDK；无必测跳过 | OPEN |
| REL09 | P0 | 持久化/备份/迁移 F17/18 N09 SH09/11 | 旧数据升级、坏包、取消、低磁盘、有效还原、增量导入、清理 | OPEN |
| REL10 | P0 | 真实照片取贴 C02–11、R05 | 20 次连续取贴/跨页/回源，失败无写入；双指缩放性能实测 | OPEN/USER |
| REL11 | P0 | 中文 R01 与视觉 | 全文案与动态参数审核，无截断，系统双语/无障碍 | OPEN/USER |
| REL12 | P0 | 1.0.0、Release 构建 | 不改变 ID/team/root；递增 build；Xcode26+iOS26 SDK；unsigned Release 后签名归档 | PARTIAL |
| REL13 | P0 | 签名/TestFlight | 会员、ASC、正式 team；旧版升级且数据保留，不卸载 | USER |
| REL14 | P0 | 中英 ASO/审核说明 | 名称/副标题<=30 字符，关键词<=100 bytes，实际功能一致 | DRAFT/USER |
| REL15 | P0 | 真实 App 截图与 icon | 实际构建、授权素材、双语尺寸、审美确认 | OPEN |
| REL16 | P1 | 宣传视频、品牌官网 | 真实录屏，公开可达、无跟踪，联系信息经确认 | DRAFT |
| REL17 | P0 | 最终发布决策 | 全量证据、回滚和数据保护，人工明确批准 | USER |
| REL18 | P1 | 收费/地区 | 用户决定免费/付费/IAP，必要协议税务银行/地区要求 | USER |
## 发布范围
核心为手帐、照片设备端取贴、连续落贴、收藏、编辑、模板、图片/PDF、备份恢复。作品文件交换仅在完整性/知情同意验证后交付。SH12 是用户已提出的功能，不默认取消；必须完成双边身份确认、传输加密、超时/拒绝/取消、错密钥拒绝及双 iPhone 离线验证，或用户明确同意延期；不可用实验功能不进入上架包或宣传。不得把普通 iteration 当 Release 门禁。最终主线累计 SHA 使用 [ci:full] 或手动 full，保留所有测试。
## 官方依据（2026-12-06 核对）
- https://developer.apple.com/support/upcoming-requirements/requirement-20260428a — 2026-04-28 起 Xcode 26+/iOS 26 SDK+ 上传，最低运行 iOS17 不需因此提高。
- https://developer.apple.com/app-store/review/guidelines/ — 5.1.1 隐私政策链接须在 App 内和 ASC，支持联系方式可达；实际功能不得与元数据不一致。
- https://developer.apple.com/app-store/app-privacy-details/ — 设备端处理不等于开发者收集；标签由实际数据流决定。
- https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype — required reason API。
- https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance — 包含加密也须判断出口合规；不盲填 ITSAppUsesNonExemptEncryption=false。
- https://developer.apple.com/help/app-store-connect/reference/app-information/app-and-compliance-information — 中国大陆部分 App 需 ICP 信息；适用时须提交。
- https://www.miit.gov.cn/zwgk/zcwj/wjfb/tz/art/2023/art_920db564162e4312916a01bed6540ad8.html — 工信部信管〔2023〕105号。
- https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications — iPhone 大屏 1320×2868 等支持尺寸；最终按 ASC 要求复核。
## 中国大陆合规
通知面向境内提供互联网信息服务的 APP 主办者。纯离线工具存在不适用的可能，但尚无针对 Moments 的正式确认。不能宣称免备案。向广东省通信管理局及 Apple 咨询：个人主体、本地照片识别/存储、无账号、无服务端、系统主动分享、可选文件交换及拟支持近距直连，询问是否备案、无网络接入商时办理路径。近距、网站和付费分别判断；网站境内托管可能单独需要备案。不复用小程序备案、不虚构域名/IP、不为备案强引入服务器。若需要备案，由用户实名提交；未明确前不擅自选择大陆发布或排除大陆。收费模式、经营资质/税务、EU trader 声明和公开联系方式需单独确认。
## 操作顺序
1. REL01–05、REL06 查询、REL14/16 草案并行；2. REL07 范围和修复、REL08–12 实证；3. REL15 真截图和用户审核；4. 会员激活后 REL13、地区/付费确认、TestFlight、全量回归、人工提交。每次更新 exact SHA、链接、用例/结果/环境、剩余缺口。所有草案不得直接发布。

## 本轮真实交付记录
- 9ed316a 建立主台账；15c0365 隐私初审；7f2e6df 双语隐私/协议/支持草案；10f8f03 ASO、截图、视频、官网方案。均非最终发布文本。
- a62e063 实际添加 App/PrivacyInfo.xcprivacy 候选，声明已识别的 App 私有 defaults CA92.1、应用内手势时间 35F9.1；Apple 官方原因已核对（https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype）。空 collected/tracking 声明仍需完整审计，禁止据此提交标签。
- 371a90c project.yml 明确 resources 打包（避免双份），仅 Release marketing version 1.0.0，Debug 0.1.0、build 1、最低 iOS17、Bundle ID、自动签名保持原样。build 号须核对 ASC 历史后递增。回读 remote manifest 和提交成功；查询 371a90c 的 push workflow runs 返回空列表，不能判断 CI 已启动或通过，可能分支过滤或索引尚未出现。
- a1be536 新增 scripts/check-release-unsigned.sh：隔离临时目录，从提交快照生成工程，检查 SDK 和 Xcode、无签名 Release iPhoneOS 编译、manifest 在 bundle 的存在及语义一致性、版本/ID/最低系统/权限键。尚未在 macOS 执行；不等同全量回归。后续在当前主线整合后执行完整 CI；禁止改低门禁或覆盖用户数据。
- 用户审核仍需：中英文文案、正式主体/联系邮箱、隐私政策与使用条款、品牌真实截图方案、地域和收费策略。没有发布网站或改动 Apple 账户、签名、主线。未修复业务缺陷，未完成完整代码审计和真机验证。
