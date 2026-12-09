# Moments · iOS 本地优先应用（V7）

> 当前正式开发分支：`feat/m5-implementation`。请打开 **`moments-local/`** 下的原生 SwiftUI 工程，**不要误用** `ios/` 下的历史云端版本。

## 当前状态

- SwiftUI 原生三空间：**时光 / 约会 / 礼物**，中置 **＋** 用来记录回忆。
- 本机 SQLite 存储：文字、照片、打卡、积分流水、心愿、礼券、抽奖机会及操作日志。
- 抽奖机会只由绑定的 TA 主动赠予；同时有真实奖池券和机会才能抽，**不消耗积分**。
- 数据与业务层通过 GitHub 的 iOS 模拟器构建和单测；两台真实 iPhone 的近距离交换、实际配对与断线恢复仍需真机验收。
- 升级时保留旧 `notebook.json` 及照片作为迁移来源；**旧版“连接即整本自动同步”已停用**，改为明确选择具体回忆/心愿分享。

## 安装到自己的 iPhone（无需先上架）

需要 Mac、可支持你手机 iOS 版本的 Xcode、USB 数据线，以及 XcodeGen。最低目标系统为 iOS 17。

在已经克隆的 Moments 仓库根目录执行：

```bash
git fetch origin
git switch feat/m5-implementation
git pull --ff-only

cd moments-local
brew install xcodegen   # 如果已安装，可以跳过
xcodegen generate
open MomentsLocal.xcodeproj
```

**如果尚未克隆仓库**，先通过自己的 GitHub 权限克隆 `EvieHe/moments`，并切换到上述分支。注意：`project.yml` 是生成 Xcode 工程的来源，不能只打开历史工程。

在 Xcode 中操作：

1. 菜单 **Xcode → Settings → Apple Accounts**，登录可以用于开发签名的 Apple Account。
2. 左侧项目导航选择蓝色的 **MomentsLocal** 项目 → **TARGETS → Moments → Signing & Capabilities**，勾选 **Automatically manage signing**，**Team** 选择自己的团队（免费个人账户通常是 Personal Team）。如提示 Bundle Identifier 已被占用，需改为自己的唯一 ID；**已经有本地真实数据后，不要随意再改 ID**。
3. 用数据线连接并解锁 iPhone；首次出现“信任此电脑”选择信任。Xcode 顶部运行设备选择自己的 iPhone，Scheme 选择 **Moments**。
4. iPhone 上在 **设置 → 隐私与安全性 → 开发者模式** 打开开关，按照系统提示重启和确认。如果一开始看不到这一项，可先连接 Xcode 并尝试运行。
5. 在 Xcode 按 **⌘R**。Xcode 会编译、签名并直接安装和启动手机上的 **Moments**。如首次出现信任开发者提示，按手机系统设置完成信任。

不需要把 iPhone 的 iCloud 账号退出，也不必为了个人真机调试而先购买付费的 Apple Developer Program。免费 **Personal Team** 的开发签名存在约 7 天的配置有效期，需要届时用 Xcode 重新签名安装；发布 App Store / TestFlight 则另需符合 Apple 的开发者资格与分发流程。

**不要直接下载 GitHub CI 的模拟器构建产物安装到 iPhone**：当前模拟器 CI 是无真机签名的构建，并非可安装的真机 IPA。

官方参考：[Apple · 在真机运行 App](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices) · [Apple · 开启开发者模式](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)。

## 验收顺序

先用一台 iPhone 检查时光轮播（包括旧照片和纯文字记录）、新建与重启后数据持久化、日历长按打卡、积分、约会心愿、礼物草稿和整体视觉与手势。再按仓库根目录的 [双 iPhone 清单](../M5_TWO_IPHONE_ACCEPTANCE.md) 测试真实配对、赠券、机会、抽奖、核销和断线恢复。

原 App 的图标、启动画面以及最终的逐机型视觉打磨仍属于 **M5-5 体验精修**，不能把“Swift 单测通过”等同于“外观已定稿”。
