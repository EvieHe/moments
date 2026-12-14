# 材质技术设计 r1
基线 3a8a6874ccbcd3c17c4beeddfde5d9a805b66147，产品 MF-20261214-MATERIAL.md。
## 现有架构和接入点
- PersonalPage 自定义 Codable 增 paperMaterial，PersonalLayer 增 material；可选参数、preset + 0...1 strength，nil 为原始。Store 热更新/归档验证，Editor reader 标记，calendarMedia 源属性继承；不修改原媒体，不强制迁移。
- 背景 PageStyleDraft/Panel paper 分类复用 publish/knob；照片 EditorV3Section.material、贴纸 effect 内复用预设横条和 knob；现有 preview/change/finish 合并事务。保留原工具及默认路径。
- 实际 Python proof（render.py）用多尺度噪声、纤维/织纹、独立 albedo/height/roughness、法线方向光照、强度和 alpha 保留。iOS 原型移植上述结构，生成周期性高度/纹理图并将光照与纹理合并为缓存的轻量阴影/高光图；以 Porter–Duff source-atop 在对象局部合成，保持目标 alpha。与 Python 线性 RGB 乘法不是逐像素相同；需在真实 iOS 中对比效果。选该方案避免仅预览支持的 shader 导致 ImageRenderer 导出失效、避免逐帧重写图片。预设生成一次，强度只改合成 opacity，光面额外宽高光。真实 CC0 扫描图可替换图谱，不依赖网络。原始路径不挂合成器。
- PersonalCutout 仅图像内部材质，描边与背板独立；PaperPhotoArt 在裁剪后、形状裁切前；PaperBackgroundSurface/StudioArtwork/CompositionPaperSurface/底色分别仅背景内部。全部位于对象旋转之前，使用逻辑尺度；JournalStaticCanvas 与编辑页同组件，StudioMovie sampledInputs 保留参数。未动原始旋转和裁剪容器。
- 测试：参数 Codable/valid、零强度 identity、源 alpha/像素回归、六种地图确定性差异、原图/背景/贴纸预览/导出、动图和持久化/撤销。原生及真实设备视觉/性能必须独立验证，不宣称未执行通过。
