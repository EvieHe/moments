# Moments 个人版验收记录

本记录对应整理后的项目提交 `892a9c6`。iOS 模拟器构建通过，XCTest 共通过 15 项，其中存储 6 项、手势控制器 5 项、UI 4 项。

- [构建和日志](https://github.com/EvieHe/moments/actions/runs/47051317164)
- [模拟器 App](https://github.com/EvieHe/moments/actions/runs/47051317164/artifacts/15691679665)
- [XCTest 结果包](https://github.com/EvieHe/moments/actions/runs/47051317164/artifacts/15692019044)
- [验收标准与真机步骤](ACCEPTANCE.md)

| 验收编号 | 已验证的行为 | 仍需在设备上观察 |
| --- | --- | --- |
| P01–P05、F01、F13 | 模拟器从普通入口写字保存，重启后从月历、时间轴和手帐封面打开同一页。空白页退出后不进入手帐列表。 | 月历贴纸密度、封面横滑与小屏纸面阅读。 |
| P06、F02 | 模拟器点开拍照／相册入口，选择继续写作后回到同一编辑页。存储测试验证原图和正文共存、同日重复保留同一图片去重、重启读回。 | 系统相册和相机选取、取消以及拒绝权限后的回退。 |
| P07、F03–F06 | 控制器测试验证跟手预览与落点相同、同一个结束事件只写一次、停留打开目标、转场后原地松手不写、系统取消返回原图。存储测试验证同图两枚不同贴纸的落点可重开。 | 真实照片主体轮廓、指尖偏移、抬起触感、照片退场、双指在触摸屏上同时操作。 |
| P08–P09、F07、F09–F10 | 模拟器用预置贴纸验证收藏选中、复用、旋转、白边、移除收藏后摆放仍存在，以及删除纸面摆放。存储测试验证撤销按实例、角度与白边可恢复。 | 四列收藏的视觉密度、来源打开、纸面拖动和旋转的手感。 |
| P10、F11–F12 | 模拟器验证切到 Moss 后重启保留。存储测试验证主题、纸材、正文、照片与贴纸的备份还原，损坏文件被拒绝。 | 三套主题和三种表面在小屏上的对比，系统文件导出和导入。 |
| P11、F08 | 存储故障注入验证失败无半写入，重复重试不生成重复贴纸。 | 系统弹窗和错误重试的提示位置、清晰度。 |
| P12 | 控制器测试验证点选主体、选日期、居中落贴的替代路径。 | VoiceOver 的焦点顺序、减少动态效果与大字号。 |

## Reliability increment R1 (new source; CI pending at commit time)

The 15-test successful run above remains the baseline, not a result for this increment. Added two storage tests (historical draft discovery, deletion undo) and one ordinary-entry UI test (restart and resume unfinished writing). R01–R04 are implemented; rerun the simulator suite and confirm the actual failure notice and month restoration before claiming acceptance. Real Vision, physical gestures, long-notebook performance and system photo/file flows remain device verification gaps.

## Editor V2 N1a
See docs/editor-v2/DELIVERY.md. Direct entries and collection tap-to-place regression test submitted; CI pending. R1 run 47055296894 succeeded. Real photo capture, gesture and layout remain unverified.

## Verified Editor V2 compatibility increments
Source e6a692a938fa081b7b4b40750e8aed112828093d, [CI 47059567263](https://github.com/EvieHe/moments/actions/runs/47059567263) successful. XCTest logs: 15 unit tests (10 store, 5 capture controller), 6 UI tests, zero failures. UI test verifies collection tap-to-place, style cancel/apply; storage verifies legacy decode, new scale/style cold read and backup. Physical touch, native photo library/camera, contour and performance still require device evidence. [Full V2 status](docs/editor-v2/STATUS.md). Browser prototype separately validated, not an iOS simulator result.
