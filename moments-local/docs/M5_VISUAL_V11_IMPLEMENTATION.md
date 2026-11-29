# V1.1 原生视觉实施边界

- 复用确认稿原图、背景、控件材质、丝带 App Icon 和 22 张插画；导航使用 A17/A07/A15。
- 统一 WatercolorBackdrop / WatercolorSurface / WatercolorBorder / WatercolorArt；纹理及装饰都不接收触摸，几何裁切不依赖图片原尺寸。
- 保持三 Tab、固定＋、原来的 3D 轮播、手势/定时器/导航、长按打卡、交易签名、数据库和状态机；不改 NotebookStore、SQLite、Models、Motion 及同步协议。
- 原生页面：时光/月历/图文详情、回忆编辑、约会列表/详情/编辑/筛选/随机、礼物列表/详情/编辑/投池/赠机会/抽中/收件箱、配对、设置及积分。系统照片选择器、警告、DatePicker、Stepper、Toggle 等保持原生语义。
- 设计预览在 design-assets/visual-v1.1；不把预览的模拟数据写入 App。固定默认雾粉，不增加主题切换。
- 原生实机验收仍需要检查 320–430pt、照片不被裁掉文字、滑动不触发详情、日期点按/长按区分、Tab 与＋互不遮挡、收件/重试/核销、系统 Reduce Motion 与 VoiceOver。
