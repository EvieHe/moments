# Moments 两步创作 · 设计交接

**中途存档，交互尚未接通。** 基于 `integration/ios-v1` 的 `961bcffca60478a076a3948be2eae968cbb6221e`，只涉及设计原型。没有修改 iOS 产品或真实用户数据。以下为待验证方案。

## 为什么要改

从首页按现有模板优先路径操作，点「＋ → 新建手帐 → 从模板 → 选款 → 从相册或相机填充」，进相册前已点五次。选完还会经过「使用已选素材」和「使用模板和已选素材」。同时有从相册先选素材的其他路径。核查入口可看 `moments-personal/App/PersonalRoot.swift` 的 navigation、beginCreation、commitCreation，以及 `JournalNewPageImportFlow.swift` 的 creationMenu、creationPage、creationAction、creationTemplateCard、templatePreview。

## 候选方案

从首页第一次点按算起，第二次结束时已有一页自己的作品。进入空编辑器、套用示例照片或仍需确认都不算完成。

| 场景 | 第一次 | 第二次 |
| --- | --- | --- |
| 当月有每日记录 | 月份旁点「做月历」，按正在浏览的月份生成带内容的款式 | 点一款，直接成页 |
| 当前有贴纸 | 焦点贴纸旁点「用模板」，展示套好这张贴纸的款式 | 点一款，直接成页 |
| 首次没有记录 | 在原贴纸空态点单图月历或单图手帐样张 | 点一张自己的照片，替换示例并成页 |

＋ 改为直接选材，保留相机、相册、贴纸、空白和原有制作能力。不要在主页增加常驻模板商城。月份、日期、贴纸、目标本沿用上下文。生成前取消不写入，生成后能撤销、换款、换图，同一页不重复创建。按日期定位，缺失日期留白，不能把 16 日的素材压到 1 日。多贴纸的代表选择检查 `JournalCalendarRecipe.resolveDailyRepresentative`，不猜测、不改每日记录。单图照片月历是设计提案，原生能力需再核实。多图选择、系统授权及外部文件选择器单独计步。

## 从这里继续

在仓库根目录运行 `python3 design-tools/two-step-creation/pack.py`。只依赖 Python 标准库。输出在同目录的 `Moments-Two-Steps.html`。不要直接打开未打包的 source.html。assets.json 引用仓库内已有的 27 份素材，fonts 目录保留原型所用的拉丁字形子集与许可证。

- source.html 已有手机外壳、样式、外置场景切换按钮和占位节点。logic.js 已有示例状态、图标、动效辅助函数和画布绘制函数 renderPaper。画面用于测试创作路径，部分样式是简化草图。
- **断点在 logic.js 的 renderPaper 结束处。** 打包后尚未挂载首页。先从 files 解码图片到 G，加载字体，设置背景，渲染首页并绑定 data-do。再补齐两个场景、款式抽屉、选材、成页、撤销和换款。外置场景切换不应进入真实 App。
- 用浏览器从首页分别验证已有记录和首次使用两类用户的月历与手帐，检查取消、日历空档、换款不重复、窄屏和减少动态效果。当前尚无交互验收或 iOS 验收。后续原生工作复用现有模板和 PersonalStore，禁止嵌入 WebView。
