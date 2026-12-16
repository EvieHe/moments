# Moments 创作路径 V4 · 设计验收
本轮收敛为功能路径优化。基线 integration/ios-v1 @ 961bcff，保留每日贴纸、个人贴纸库、原生视觉/编辑器；不引入照片库或每日照片记录。设计分支不改 Swift。
阅读 PRODUCT_SPEC.md → USER_FLOWS.md → STATE_MATRIX.md → FEATURE_MAPPING.md → UI_CHANGE_SCOPE.md → ACCEPTANCE.md。旧版“自动套模板”及素材库扩展已废止。素材先选后由用户选择布局、模板或自由；模板可留空。
运行（仓库根目录）：`python3 design-tools/two-step-creation/pack.py`，打开生成的 `Moments-Two-Steps.html`。外置测试场景不属于产品 UI。后续原型代码、测试证据以同目录文件为准。原生开发必须等产品确认，禁止 WebView。

首页最终收敛：仅月份标题右侧小导出图标；无首页做手帐或每日贴纸新操作栏。手帐本内沿用原加号；每日集合原有生成入口保留。全局加号内容不增加预填推荐区。

独立审查（2026-12-16）：先阅读 INDEPENDENT_REVIEW.md（R01–R10、M01–M16、H01–H09），规范性修订已加入契约/状态/映射/UI/验收。原型及最新浏览器测试仍需按审查缺口核验，原生未开工。禁止拿旧浏览器通过记录替代本次审查门禁。
