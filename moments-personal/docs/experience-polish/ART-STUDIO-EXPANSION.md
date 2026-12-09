# Art Studio — 画风扩展与独立调色专项
基线 ecae63c，独立分支 feat/art-style-color-expansion；继承 SA01–07 及 F02/F04/F05/F06/F07/F11/A07/A14/Q 全部门禁。当前仅内核及 portable tests 已实现，不是完整产品交付。

| ID | 需求和验收 | 状态 |
|---|---|---|
| AS01 | 保留油粉彩、软蜡笔、复古水粉；新增铅笔速写、彩铅、钢笔淡彩、手帐插画；真实贴纸 alpha/尺寸/视觉 | 内核实现，接入及审美待验收 |
| AS02 | 原有三色调，扩展自然、奶油亚麻、灰粉玫瑰、橄榄薄雾、蓝调时刻、黑白；亮度、对比度、饱和度、色温、色偏、褪色，调色与画风独立 | 六参数内核完成；预设、持久配方及 UI 未完成 |
| AS03 | 单贴纸、收藏批量、画布全选/多选、自动排版及矢量模板/Atlas 共用 Art controls；原有选择、取消、撤销、锁定、模板切换及几何保留 | 待接入 |
| AS04 | 仅调色按各自当前艺术底稿渲染，同原始 digest 的不同画风不能合并；重复调整从同一底稿开始，恢复色彩和恢复原图分开；备份、GC、Work 分享与旧配方兼容 | 待实现、验证 |
| AS05 | portable、iOS 双 SDK、全量 unit/UI、真实素材及设备性能/视觉 | portable 部分通过，其他未执行 |
| AS06 | 独立分支，不改主线；与并行模板/UI Agent 合入前核对 HEAD、解决共享文件冲突并全量 CI | 待完整开发和集成 |

## 技术决策
参考 Apple Core Image custom kernels、GPUImage3 (BSD)、OpenCV Non-Photorealistic Rendering pencilSketch/stylization；不引入大型 SDK、不复制第三方源码。复用现有 StickerArtKernel/Renderer 及 Art 事务；四种新画风采用 alpha-aware 局部保边平滑、轮廓提取、排线、纸纹和色块简化。独立调色处理 premultiplied RGBA，整数参数范围防溢出，保留 alpha。旧 v2 风格和三色调必须保持像素/缓存兼容，新增配方使用单独版本和完整参数 key。预览 480、高清现有 1600 上限，沿用现有取消与缓存策略。

## 本地真实验证
Linux Swift -O 编译执行 exact blobs 5fb693dd6efca066d670582c3ee0862d354d7e4e（内核）与 029d607b5a14b15ec699cd9829427c34d4203dcb（测试）：4 种不同确定性输出、24 组调色参数、尺寸/alpha/预乘、恒等、Codable、极端参数、非法输入及 1×1 通过。真实全照片示例 coffee/chelsea/astronaut 共 12 种输出，480px 内核约 18–29ms，仅 Linux 优化后的算法时间，不含 ImageIO、PNG、缓存、磁盘或设备时间。铅笔较明显，彩铅/淡彩/插画仍有照片滤镜感；不能声称与参考图等价。无 Vision 原生 cutout、不同 30 张高清或设备证据。新增 portable checks 加入既有 fast 验证脚本，不删除旧测试。

## 后续集成边界
现有 ArtRecipe 仅 style+tone；三面板各自实现选择。新增一个共用 controls，原画风选择和颜色选择独立，保留现有三处 presentation 与模板复用。给 recipe 增加可选调整参数和版本化缓存；仅调色走独立渲染输入，分别记录原始 digest 与当前颜色底稿 digest，持久引用纳入 media retention/backup/validation，Work v1 保持只传渲染外观。对同源不同画风、取消、重做、备份、恢复原图/调色、模板切换、真实设备大批量内存等逐项新增回归。不要把源码或 portable pass 当作 iOS 可体验版本。完整实现前不得合入主线或发布。
