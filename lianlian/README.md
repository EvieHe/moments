# 恋恋笔记本 · Lianlian

独立的原生 iOS SwiftUI 本地记录与打卡 MVP。位于 moments 仓库的独立目录与独立开发分支中，不读取 CloudBase、不需要登录。

## 功能

- 日历：照片圆形日期、有记录的日子、独立每日打卡
- 时光：按时间倒序浏览照片与文字
- 记录：文字、日期、心情、最多 5 张照片；支持编辑和删除
- 本地持久化：Application Support/Lianlian/notebook.json 和 Photos/*.jpg
- 备份：将全部文字、打卡和照片打包成 .lianlian 文件；支持导入恢复（覆盖当前数据）

设计遵循 theo-garden 中的 Diary 规范：奶油纸、宋体大标题、胶片照片、克制留白、无卡片仪表盘和无多余说明。

## 运行

需要 macOS、Xcode 16+、XcodeGen：

~~~bash
brew install xcodegen
cd lianlian
xcodegen generate
open Lianlian.xcodeproj
~~~

在 Xcode 中选择 iOS 17+ 模拟器运行。模拟器不需要 Developer Program 会员。真机运行时按 Xcode 的 Signing & Capabilities 选择自己的开发团队。

纯本地模式无需配置账号、服务器、API Key 或 CloudBase 环境变量。

## 边界与数据

- 首版是单设备个人笔记本；没有跨设备自动同步，也没有情侣双方实时共写
- 手动打卡独立于记录，允许同一天多条记录
- 删除 App 会丢失 App 私有目录数据；请在设置中定期导出备份
- 图片压缩为最长边 1800px 的 JPEG，因此原始 Live Photo/原图元数据不会原样保留
- 本地文件没有做额外端到端加密，设备访问保护依赖 iOS 系统

## 验证

~~~bash
xcodebuild -project Lianlian.xcodeproj -scheme Lianlian -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
~~~

单元测试覆盖保存重启、编辑删除、打卡持久化及照片备份恢复。
