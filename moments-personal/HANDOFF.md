# Moments 个人版接手 prompt

请接手 `EvieHe/moments` 的 `feat/moments-personal`，在现有原生 iOS 工程上推进到真机验收。项目入口是 `moments-personal/project.yml`，Xcode scheme 为 `MomentsPersonal`。开始前读取本目录的 `ACCEPTANCE.md` 和 `VERIFICATION.md`，核对最新分支、GitHub Actions 结果与实际代码。

产品范围为一个本地个人手帐。时光内包含月历和时间轴，另有手帐封面、全屏纸面、固定四列的贴纸收藏和三套配色。加号默认打开今天。继续使用已确认的 UI 和交互。其他产品方向由用户决策。

首要工作是用实体 iPhone 验收 F03–F06，再验 F02、F09 和 P12。

1. 从加号进入今天，拍照或选含两个分离主体的照片。长按第一个主体取贴，主指保持按下。拖出照片后落在今天纸面，松手即保存。点纸角原图继续取第二枚。冷启动后比较落点、角度和收藏。
2. 同一次拖动继续上移至导航栏进入日期选择。分别测试悬停约一秒和另一指换月并点击日期，主指继续带着贴纸进入纸面。覆盖已有页、空白历史日、转场后原地松手、无效区域松手和系统中断。
3. 验证相机授权和拒绝后的回退、相册取消、同日书写与原图共存，以及纸面移动、转角度、删摆放、删收藏、撤销、备份导入导出。检查小屏、大字号、VoiceOver 和减少动态效果。
4. 使用验收编号记录设备、iOS 版本、操作步骤、预期和实际结果。复现问题后在正常入口修复、补必要回归、重跑 CI，并把设备结论和新构建链接写到 `VERIFICATION.md`。如果环境没有可签名的 Mac 和实体 iPhone，先做完可做的检查，再明确列出被阻塞的项目。

阅读代码时优先看 `App/PersonalCapture.swift`、`App/Capture/CaptureTouchHost.swift`、`App/Capture/JournalSubjectLiftService.swift` 和 `App/PersonalStore.swift`。主指由窗口级 recognizer 持有，Vision 在本地识别；贴纸松手后以一次事务更新手帐和收藏。空白页在成功写入后创建。普通启动默认启用整条取贴路径。旧情侣工程以 `feat/m5-implementation` 为历史参考，当前实现范围为个人版分支。

交付经验证的提交、构建链接、逐项实测证据和仍待真机确认的事项。
