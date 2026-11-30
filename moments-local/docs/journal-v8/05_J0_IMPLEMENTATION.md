# V8.1 J0 原生技术验证 · 开发记录
用户已批准 V8.1 开发。J0 原生实验实现，真机 gate 未通过；未切换正式记录入口/数据模型。
## 实现
- JournalInteractionCore: 连续状态机、0.7s停留、12pt容差、动画中松手、精准落点和确定性空白搜索。Linux Swift 6.2.1 实际编译并跑通20项测试；仓库 blob 与本地测试文件 hash 完全一致。复跑 bash Spikes/JournalCore/verify.sh。
- JournalSubjectLiftService: iOS17 Vision 实例蒙版，ImageIO方向归一与1600长边限幅，后台串行、按像素标签命中、最多8个主体预生成1024长边透明图。实验先走可控低层路径，不使用两个识别器竞争。VisionKit 对照独立启用。
- JournalLiftLab: DEBUG 设置→手帐技术验证（J0）。系统相册真图、本地识别、同根 UIView 长按识别器、持续 overlay、快速松手、0.7s展开、日期目标、边缘滚动、PNG分享、系统对照、点按备用。实验页/收藏只存内存，不写业务DB、不发积分、不迁移、不发送给TA。
- 修正旧 CI 的 CFBundleDisplayName 校验（Info.plist 已是 memo），并加入可移植核心测试。此修正并不保证 GitHub runner 能启动。
## 使用
Mac 原有仓库 git pull --ff-only，cd moments-local，xcodegen generate，打开 MomentsLocal.xcodeproj，Debug scheme Moments，保持原 Bundle ID 与签名，⌘R 真机。打开设置→手帐技术验证（J0），照片→导入→等待主体识别→长按杯子等→拖到今天直接松手；再拖到最近日期停留→展开→移动到具体位置松手→查看。新建在实验只展示最近5个日期，非正式日期选择器；收藏为实验内存；PNG 分享用于检查透明度。对照按钮仅比较 VisionKit 系统长按，不宣称原生系统 drag 已与目标条接通。关闭实验所有试放内容清空。
## 证据与限制
当前 Linux 无 iOS SDK/Xcode，未原生编译或运行；Core 测试不证明 Vision mask 方向/alpha、真机手势或响应性能。需40样本、每台30次真实触摸、飞行模式，记录设备/iOS/成功/失败/耗时。当前只实现相册导入（相机后续），无真实日页缩略图/持久化、无限日期、撤销、备份及分享TA。分割失败暂提示重选，正式版本必须保留原图继续添加。下一阶段 J1 在 J0 核心真机 gate 验证后进行真实SQLite迁移、快存事务。不要在用户未验收前把 DEBUG lab 当成正式产品。