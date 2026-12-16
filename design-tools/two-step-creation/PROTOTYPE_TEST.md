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

这是状态逻辑测试，不是完整浏览器 UI 测试或真机测试。原型复用旧 HTML 外壳/真实仓库素材；布局缩略图、多素材、模板容量为路径示例，不代表原生 recipe 的精确视觉/容量；提取、动态媒体、权限、完整编辑器为模拟或边界。日期/收藏/页面是临时测试状态，不写入真实数据。未运行打包和浏览器全路径，待补充；独立 Review 未执行。

## Browser suite
Added test-browser.py: exercises actual clickable packed HTML in Chromium. Run pack.py then python3 test-browser.py. Browser run remains pending until actual execution; tests A10/A13 use deliberate simulated inputs, not native APIs. Self-review fixed scenario data leakage, subject deselection reselect, and duplicate style return stack. No independent reviewer executed.
