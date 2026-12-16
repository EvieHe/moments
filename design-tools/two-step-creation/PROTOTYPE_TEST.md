# V4 原型测试记录
在连接器 JS 执行环境对与原型相同的 v4Engine 直接运行以下断言：
- ordered mixed selection and cancel · PASS
- explicit selection, overflow and duplicate guard · PASS
- empty template · PASS
- date snapshot · PASS
- failed commit retry · PASS
- explicit append and correct target · PASS
- collect only · PASS
- invalid target no fallback · PASS

这是状态逻辑测试，不是完整浏览器 UI 测试或真机测试。原型复用旧 HTML 外壳/真实仓库素材；布局缩略图、多素材、模板容量为路径示例，不代表原生 recipe 的精确视觉/容量；提取、动态媒体、权限、完整编辑器为模拟或边界。日期/收藏/页面是临时测试状态，不写入真实数据。初次状态测试时尚未运行打包和浏览器；实际运行记录见下文。独立 Review 未执行。

## Browser suite
Added test-browser.py: exercises actual clickable packed HTML in Chromium. Run pack.py then python3 test-browser.py. Browser suite: tests A10/A13 use deliberate simulated inputs, not native APIs. Self-review fixed scenario data leakage, subject deselection reselect, and duplicate style return stack. No independent reviewer executed.

## 实际浏览器证据 · b346a8a
GitHub Actions run 49777961551 / job 153353429403，结论 success。pack.py、Node 测试和 Chromium 实际点击均成功。日志确认 A01–A13 与 A15（仅窄屏 smoke）14 项通过；A10 失败重试、A13 抠图使用模拟数据；A14 未运行（原生原功能回归）。产物 16987952548，含独立 HTML 与窄屏截图。链接：https://github.com/EvieHe/moments/actions/runs/49777961551
截图自查发现首层返回/关闭重复、跨会话残留 toast、重复分享和日期文字失去原点击，已在后续修订处理；并修正布局最后一行示意留空。修订后的最终代码需重新执行同一浏览器套件。
