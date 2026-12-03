# Moments 个人版

Moments 是一个本地优先的 iPhone 手帐。用时光里的月历或时间轴回看记录，用手帐阅读和编辑，用收藏管理贴纸。加号打开今天。

## 在 Mac 上运行

需要 Xcode、XcodeGen 和可用的 iOS 模拟器。项目最低支持 iOS 17。

已有本地仓库时，先在仓库根目录更新个人版分支，再生成工程。

```sh
git fetch origin
git switch feat/moments-personal
git pull --ff-only
cd moments-personal
xcodegen generate
open MomentsPersonal.xcodeproj
```

选择 `MomentsPersonal` scheme。真机安装时，在 Xcode 的 Signing & Capabilities 里选择自己的 Apple Developer Team。

- [页面标准与真机步骤](moments-personal/ACCEPTANCE.md)
- [已跑测试与模拟器安装包](moments-personal/VERIFICATION.md)
- [产品原则与长期维护交接](moments-personal/HANDOFF.md)

历史情侣版工程和部署配置位于 [feat/m5-implementation](https://github.com/EvieHe/moments/tree/feat/m5-implementation)。

- [Approved Editor V2 design and delivery matrix](moments-personal/docs/editor-v2/README.md)

- **[下一轮完整交付与验收主台账（1–6）](moments-personal/docs/experience-polish/MASTER-ACCEPTANCE.md)**：开发、验证和交接统一入口。
