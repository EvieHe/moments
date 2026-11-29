# Moments · watercolor-v1

## 画风基线
以已确认的 1536×1024 水彩素材总图为唯一原稿，直接拆分，不重绘。保留淡彩、自然颜料边缘、原人物比例与细节。后续新增插画应介于 B 雾粉日常与本版之间，避免电脑描边过清晰，也避免更碎、更斑驳。

## 资产结构
- `approved-watercolor-sheet.png`：原始画风基准图。
- `illustrations/`：22 张独立 RGBA PNG，按 A01–A22 命名。
- `manifest.json`：编号、中文名、用途、原图裁切范围、像素尺寸、SHA-256 和透明度信息。
- `preview-ivory.png` / `preview-mist-blue.png` / `preview-dark-check.png`：浅色主题与透明度检查预览。深色仅用于检测，不是已批准的深色主题。
- `extract_assets.py` / `preview_assets.py`：复现拆分与预览的工具。

## 使用规范
- 保持图片原始宽高比，使用 aspect-fit；不拉伸、不描边、不整体染色。
- 独立素材去底时保留浅色衣料、陶瓷及信封等实体内部；边缘保留水彩自然过渡。浅色 UI 是当前适用范围。深色主题需单独评估；不声称已通过真机视觉验收。
- 保留自然色彩，不随主题整体重染。UI 背景及控件由主题 token 控制；不要在 PNG 中烘焙文字、按钮、背景或业务状态。
- 素材原始尺寸约 154–404 px，适合约 50–120pt 的小插画（以每张实际像素和设备倍率为准）；不放大作全屏背景，也不把低分辨率插画直接当作 1024px App Icon。
- 图像是装饰性内容，不作为唯一业务状态指示。生成内容不得作为用户真实回忆。
- 目录仅供设计验证，暂不放入 Xcode Assets.xcassets，也不修改 SwiftUI 或数据模型。背景纹理、Logo、导航图标、动效分层与主题色系统待下一阶段。

## 复现
```bash
python3 -m pip install pillow numpy opencv-python-headless
python3 extract_assets.py approved-watercolor-sheet.png illustrations
python3 preview_assets.py
```

## 入库
目标分支 `feat/m5-implementation`，目录 `moments-local/design-assets/watercolor-v1/`。只有 `illustrations/` 中的 22 张 PNG、源图及预览真实存在于该分支并核对 SHA-256 后，才视为二进制资产入库完成。资产清单先入库不等于图片已入库。
