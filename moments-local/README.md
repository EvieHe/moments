# Moments · 本地优先 iOS App

独立的原生 SwiftUI 版本，位于 moments 仓库的 moments-local 目录，不连接 CloudBase。与 ios/Moments 里的旧云端客户端互不影响。

## 功能
- 文字、照片、心情、日期记录，支持编辑和删除
- 日历：圆形照片预览、每日手动打卡、双方打卡标记
- 时光：按时间翻阅全部记录
- 离线保存：Application Support/Moments 里的 notebook.json 与 Photos/*.jpg
- 备份：将整本笔记打包为 .moments 文件，通过系统分享或文件选择恢复
- 靠近同步：两台 iPhone 手动发现、邀请、确认，双向交换记录、照片、打卡与删除标记

## 运行

需要 macOS、Xcode 16+ 和 XcodeGen：

~~~bash
git checkout feat/moments-nearby-sync
cd moments-local
xcodegen generate
open MomentsLocal.xcodeproj
~~~

选择 Moments scheme，在 iOS 17+ 模拟器运行。iPhone 真机测试必须允许「本地网络」权限；双方进入「靠近同步」并保持应用前台。无需账号、后端、CloudBase 或网络服务器。

## 同步规则

- 两台设备需要人工确认连接，MCSession 使用 required encryption。
- 首次同步后，笔记本绑定此设备作为唯一伙伴，防止误将回忆发送给新设备。
- 记录以 UUID + 作者设备 + 本地递增版本标识；只能编辑自己创建的记录，解决并发写入冲突。
- 删除标记会同步且不让旧数据复活；打卡以每台设备分别记录。第二个人的打卡在日历中以空心点表示。
- 只打包对端缺少的记录版本和照片；支持重复同步及断线重试的幂等合并。
- 单次包最多 60MB 缺失照片、85MB 总资源。较大的图库以后改为分块文件传输。
- 无自动后台同步、无服务器、无云端备份。身份识别仅基于首次人工确认和持久设备标识，不包含独立的公钥签名验证，不能用于强安全信任场景。
- 恢复备份会重置配对与本地作者归属；不要在仍有未同步数据时进行恢复。
- 原旧工程恋恋笔记本与此版本使用不同 Bundle ID，需要通过旧版备份导入而不是自动继承数据。

## 测试

~~~bash
xcodebuild -project MomentsLocal.xcodeproj -scheme Moments \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
~~~

CI 覆盖存储、删除、去重、图片增量同步和打卡合并。蓝牙 / Wi-Fi 实际发现、授权以及弱网场景仍须用两台真实 iPhone 验收。
