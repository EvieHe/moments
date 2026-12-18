# 真实实景背景候选与素材交付门禁

用户要求至少12套真实高清自然背景，优先真实自然微动态，不允许程序化生成景色。本表是已定位到原始摄影作品页面的候选，不是已交付素材。公开仓库不得直接放入未经再分发许可核查的原始库存图片/视频。

| 主题 | 摄影来源 |
|---|---|
| 海浪 | https://www.pexels.com/photo/ocean-waves-6390690/ |
| 海平面 | https://www.pexels.com/photo/28654104/ |
| 森林 | https://www.pexels.com/photo/4827/ |
| 雾林 | https://www.pexels.com/photo/16795675/ |
| 雪山 | https://www.pexels.com/photo/14692585/ |
| 雪地 | https://www.pexels.com/photo/6397461/ |
| 粉蓝海面 | https://www.pexels.com/photo/7541128/ |
| 粉色海景 | https://www.pexels.com/photo/4784249/ |
| 山间云雾 | https://www.pexels.com/photo/11417538/ |
| 天空 | https://www.pexels.com/photo/23109872/ |
| 月亮 | https://www.pexels.com/photo/7762158/ |
| 星空山景 | https://www.pexels.com/photo/4552688/ |

许可： https://www.pexels.com/license/ ；https://www.pexels.com/terms-of-service/ 。商业用途的一般许可不等于将原始素材独立再分发或提供壁纸服务的许可。候选必须逐项核查在最终 App 的组合背景用法、可再分发方式、肖像/商标等第三方权利。不得将以上候选写成已许可的生产资源。

每套最终成品必须记录：主题 ID、原作者及原作 URL、获取时间、许可条款与核查结果、原始分辨率、成品裁切分辨率、文件哈希、静态封面、真实循环视频（如有）、色调适配、缓存与离线策略。候选如无法达到高分辨率竖屏裁切或构图要求，必须换源而不是降低验收标准。

当前：12条真实摄影候选来源已记录；0套已下载并入库验收的成品，0套已验收真实动态素材。未完成内置选择器与端到端素材校验。不计为用户要求的12套交付。

## 2026-12-15 用户确认：全部候选进入体验版，不预先淘汰

`App/AppearanceScene.swift` 为当前候选权威清单（22 张：海洋4、森林4、雪山湖泊4、云海天空4、晚霞4、月夜2）。逐张记录原始照片页、作者、来源平台与 CDN 地址。与上面早期候选不同，本轮仅保留用户确认的这一批，不使用程序化景色替代。来源：16 张 Pexels、6 张 Unsplash 免费照片；正式商业分发前重新核验许可及作品状态，不将原图作为独立素材导出或作为素材库销售。

原生入口：设置→首页外观→实景背景；长按任一手帐→封面→经典封面/实景封面。封面12款含原稿林间、素笺、酒红、深海、苔绿，以及燕麦、陶土、雾蓝、藤灰、墨灰、月下、霞光。照片封面可用全部22张，可切满版/相框，已有自选照片、纯色、HEX、材质及强度保留；按原 notebook ID 保存。复用同一个物理封面渲染器预览、首页和转场。未改用户创作路径或页面数据。

预览取360px CDN 缩略图，选中取2400px并解码/缩小、JPEG编码，走已有原子媒体导入，成功后使用本地媒体；失败保留原外观并支持重新点选。未把第三方原图提交到公开仓库；尚未下载或验证全部 CDN 实际响应。容器 DNS 无法连接 images.pexels.com，无法确认图片视觉/下载成功；必须在 iPhone 联网测试。当前为静态照片候选，不是自然视频，未完成动态实景背景专项。新增 XCTest 检查完整候选集合和封面映射，未执行 iOS 编译或测试。独立 HTML demo 已生成且 JS 语法检查通过；远端图片加载和实际 UI 尚待验证。

代码检查点 `386d7e1473e21e6a043ad024db36a65c18c4fb85`。

### December · 原生首页组合界面

2026-12-16 核对 F3，Joey Cedé 的 [Misty Forest with Tall Trees in Dense Fog](https://www.pexels.com/photo/misty-forest-with-tall-trees-in-dense-fog-35898950/) 及 [Pexels 使用规则](https://help.pexels.com/hc/en-us/articles/360042332714-What-are-the-rules-for-using-Pexels-photos-or-videos)。页面列为免费摄影。画面是雾、天空和树木，未见人物、商标或可识别的私人信息。用途限于本应用组合界面的衬底，不设壁纸下载、导出或独立素材分享。公开仓库未加入原始库存文件。正式分发前仍按本文件复核届时的授权与来源状态。

使用当日取得的 2400 × 3600 CDN 版本，按已确认原型的竖版视口、缩放、裁切、饱和度和雾面渐变预合成，在 DecemberScenery.xcassets 存储两张静态界面底图。首页 DecemberMist 为 1290 × 2796，SHA-256 为 75dd417e80637c3e1e1a3fcef5d7f336503257cac81179334afe2df6e61616fb。翻阅层 DecemberFocus 为 215 × 466，SHA-256 为 198e621fbfb42f921563a6cb09be867d89ecc1c2f6d2d310d5195dc45e649a05。后者只用于失焦背景，开合过程中按同一时钟改变透明度。两者全部离线可用，不请求网络，不追加用户相册、主题或手帐记录。已有自选照片、实景主题、纯色和动态背景仍从原入口读取。
