# R01–R08 体验完善与自动排版（2026-12-06）

## 目标与边界
以低门槛记录、自由创作、一键生成优美作品为主线。保留单指连续取贴、现有手帐本、编辑器、数据和签名；不引入在线 AI、第三方依赖、新数据格式或静默重排历史手帐。一次交付，按阶段独立验证。中文逐条审核，未批准前保持英文默认，中文预览可选。标题固定仅指应用编辑/阅读导航；导出作品可有独立日期/标题，不参与编辑画布变换。

| ID | 需求和设计 | 验收条件 | 风险 |
|---|---|---|---|
| R01 | 简体中文与英文，语言设置；逐条候选见 R01-COPY-REVIEW.md；静态字符串与动态格式均用资源；原始用户文字、枚举、日期键、ID 不变。 | 全页面中文/英文走查，日期、数量、权限、错误提示、无障碍，零截断；用户审核为独立 gate。 | 中：SwiftUI 动态 String 不自动本地化。 |
| R02 | Journal/Stickers 首屏标题+搜索+更多；同动作同 MomentIcon；44pt hit area；设置在更多；不增加常驻文案。 | 搜索直接可达且保持筛选、导航状态；所有同义 icon 审计。 | 低 |
| R03 | 日常记录、照片集、自由手帐三种本地确定性排版；按文字长度、媒体比例、数量分组；未锁定物件保留身份和样式，锁定物件保持原位；预览确认后原子提交，一次撤销；自由编辑仍可继续。 | 文字、图片、贴纸、装饰混合；长文/极端比例/大量贴纸；无重叠、无丢失、幂等、撤销/重做/重启/备份；预览取消不改数据。 | 中高 |
| R04 | 阅读页直接分享，原有 PNG/PDF 复用；相册保存；长图可预览和分图，系统分享可用，不承诺微信直接朋友圈。 | 预览与导出像素一致，完整内容、清晰度、隐私和授权拒绝，超长图可用。 | 中 |
| R05 | 将高频 pinch 画面变换和低频模型/布局分离；优先使用 UIScrollView 原生缩放原型，若无法安全维持坐标、焦点及连续取贴，不替换现有滚动容器；必须保留物件缩放/旋转、扩展、拖拽和键盘。 | 同一真机 20/100/300 物件对比，记录帧率/卡顿和锚点漂移；两指与物件/取贴互斥，20 次连续缩放/拖放不丢状态。无设备证据不能宣称丝滑。 | 高 |
| R06 | 应用编辑/阅读顶部固定日期或页名；移除画布内重复标题。 | 平移、缩放、旋转时标题不动，导出及封面不受影响。 | 中 |
| R07 | 阅读投影使用保存内容边界与适应宽度的居中布局；长文纵向滚动；不继承编辑留白/缩放，恢复编辑不改坐标。 | 极宽、极长、负坐标、空页；无多余右侧空白，原图可打开，阅读不写数据。 | 中 |
| R08 | 轮播使用统一 viewport、页宽、中心边距/吸附、稳定页键；等真实布局完成再定焦，不靠固定 sleep。 | 首次、中间/末页、跳转、缩放与编辑返回都中心对齐，误差≤2pt，保持页键。 | 中 |

## 实现阶段
1 文案与导航；2 固定标题/阅读/轮播；3 模板/分享；4 缩放性能；5 原生与实际体验验收。各 ID 记录代码证据与未通过项。R01 用户审核待办；R05 性能及视觉真机待办。

## 基线
328d342：模拟器与 iPhoneOS arm64 构建成功，101 单测通过；UI 29/33（四个失败：Diary 入口、月浏览恢复、收藏列切换测试、贴纸详情关闭后再次点击），不能隐去。R02/R08 修复时重点覆盖这些路径。全部原生测试保留，失败不标记完成。


## Implementation checkpoint (2026-12-06)
R01 draft language catalog/resources and selectable Chinese preview, default English; some runtime dynamic copy and visual coverage still require audit/user approval. R02 direct search in both tabs, shared MomentIcon header. R06 duplicate paper header removed; R07 saved content uses width projection and resets reading zoom; R08 horizontal content margins and actual frame-based initial focus. R03 deterministic template preview/apply using existing history and atomic manifest; locked objects kept; three modes, rejects stale proposal, no schema change. R04 direct share, existing PNG/PDF, save to Photos, raster long-image slices (not semantic page breaks). R05 high-frequency visual pinch isolated to local view, stable committed layout until release; NOT yet native UIScrollView replacement, no measured physical-device performance claim. Existing four UI failures remain until actual rerun. Tests added for template undo/restart and long-image slicing; no tests removed. Pending native builds, regression and user copy approval. Preserve existing signing and data.
