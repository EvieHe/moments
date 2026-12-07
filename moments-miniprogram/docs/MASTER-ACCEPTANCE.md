# Moments 微信小程序 — 产品与工程基线
日期：2026-12-06；iOS 参考 SHA bdfde80d9f695096ffd3d3e5fb75dbe1638693c8。独立分支 feat/moments-miniprogram，仅在 moments-miniprogram/ 与未来明确隔离的 CI 路径开发；不得更改 iOS/Android 代码、数据或工作流。
## 已读基线
根 AGENTS、MASTER-ACCEPTANCE、Notebook V1 requirements/UX/technical/acceptance/tasks/device/integration、Editor V3.1、CI policy，以及 PersonalStore/PersonalRoot/PersonalArchive/App 部分源码。未完成全仓源码审计；本地 git DNS 不通，使用 GitHub API 按 SHA 读取。iOS 仍有开放验收项，不继承其 PASS。
## 产品决策
本地优先、无强制账号、无默认上传、无公开社区；首页为日历+手帐本，底部左手帐、中间+、右贴纸。+ 默认今天，空白页只浏览不持久化；独立本允许多页同日。编辑器空纸不显示 Write here。照片为真实原色素材、轻纸感、克制留白；Coffee/Moss/Rose 为当前源代码色系，颜色、中文、标志待核对及用户审查。不得使用临时品牌资产冒充正式资产。
微信独有闭环：从分享进入可直接体验创作，完成后导出图片或透明 PNG 贴纸（实例描边线型/宽度/间距/颜色），支持好友分享小程序入口；可选分享可编辑创作包/模板接收须独立设计、主动授权与限期撤回；不将私有页面 ID 放入公开路径。不假定本地文件能跨设备访问。朋友圈卡片与图片保存分别验证，不做诱导分享。留存优先：本地回看、复用、备份。商业化候选为高级主题或模板，首版不接支付；先核对主体资格、类目、虚拟商品规则。
## 技术选型（暂定，须 spike）
原生 WXML/WXSS/JS（JSDoc 类型契约，后续可迁 TS），减少画布与跨端抽象开销。Canvas 2D 同一 scene renderer 用于编辑/预览/导出；高频手势局部绘制，持久化仅在有效松手/确认；单页 overlay 保持 touch identifier，照片缩角/悬停目标/落纸均在同一页面，不依赖跨 navigateTo 手势。两指以中心缩放旋转，取消不保存，工具栏不抢事件。长纸视口分块，导出按像素预算分段，不承诺任意尺寸。
分割：优先 wx.createInferenceSession + 小型 ONNX 候选（U2NetP、其他轻量显著性/实例分割模型），查许可证、权重体积、算子兼容、预热、内存、透明孔洞、实例区分。显著性 mask 不等同于多物件实例分割；必须证明点选主体和批量提取才支持连续取贴。无模型或设备不支持时仅可明示原照片导入，不冒充抠图。云端仅作为评估候选：明确上传提示、保留期限、删除、传输加密、按次成本及预算，默认关闭。不得把服务密钥放客户端。
资料：Taro ONNX inference https://nervjs.github.io/taro-docs/docs/3.x/apis/ai/inference/createInferenceSession/；Canvas 2D 实践 https://github.com/ChrisChan13/wxml2canvas-2d；微信官方开发文档入口 https://developers.weixin.qq.com/miniprogram/dev/framework/ 。本轮官方细页抓取未成功；API 版本、额度、包体和分享资格需在开发者工具/后台重新确认。
存储：wx.env.USER_DATA_PATH 持久文件存媒体和 manifest；wx storage 仅小型索引/设置。原图不可变；文件先写入验证再提交 manifest，双代快照及恢复；配额预检、空间不足保持草稿，引用计数和垃圾回收保守；清除小程序/换机可能丢数据，明确备份。iOS LayerPoint 归一化，PersonalLayer UUID、kind、sourcePhoto、sticker、scale、angle、edge、crop、photoShape 等字段与 PersonalNotebook/PersonalPage 逐一映射，日历采用本地 YYYY-MM-DD，独立本 UUID，原始角度单位及 Swift Date 编码需完整审计。MOMENTS3/4 是 magic+64-bit BE manifest length+JSON+count+SHA256 digest/length/raw bytes；未通过跨端 fixture 前禁止声称兼容，未知字段不静默丢弃。
## 验收台账（N未实现/I源实现待验证/P部分/PASS证据完整/BLOCKED环境）
| ID | 优先级 | 验收合同 | 状态 |
|---|---|---|---|
| WX01 | P0 | 工程隔离、开发者工具可导入、iOS diff 零 | P |
| WX02 | P0 | 首页日历同日同页、手帐本、收藏、全局+及空页无写入；三屏真机截图 | P |
| WX03 | P0 | 相册/相机、拒绝/取消、持久化原图、20次重启与配额失败无丢失 | P |
| WX04 | P0 | 20张授权真实图/三机型，真实 alpha、多个物件/透明孔洞，记录模型许可证、体积、冷/热 P50/P95、内存和失败率；候选目标热 P95 1.5s，不是实测 | P |
| WX05 | P0 | 同指长按取贴、缩角、1s悬停展开、跨日/本、有效落点、取消零写入、原图返回20次 | P |
| WX06 | P0 | 单指移动、双指焦点缩放旋转、画布平移缩放、撤销、层级、锁定；坐标误差≤2逻辑像素，真机录屏，候选目标≥50fps | P |
| WX07 | P0 | 统一读编导出、文字混排、照片形状/裁剪、真实 alpha 描边、批量贴纸、样式实例隔离 | P |
| WX08 | P0 | 一键非破坏布局，保留原作，预览/应用/取消/撤销、长纸导出图片、透明PNG无伪背景 | P |
| WX09 | P0 | 好友入口、图片保存及合法分享、接收方无本地数据时正常进入；私有内容不意外上传 | P |
| WX10 | P0 | 双代恢复、删除/恢复、版本升级、备份导入导出、跨端 fixture，损坏/未知版本拒绝且原数据不变 | P |
| WX11 | P0 | 真实 iOS/Android 微信低中高端、冷启动、内存、帧时、导出峰值、前后台/断网恢复 | N |
| WX12 | P0 | 统一图标/字体/品牌和中文审查、对照 Demo、空态/错误/键盘/安全区、无方框贴纸列表 | P |
| WX13 | P0 | 主体资质、名称/类目、备案、隐私指引与授权、域名/HTTPS（如使用）、内容审核适用性、体验版审核发布；实际后台核验 | N |
| WX14 | P1 | 可选创作交换：接收预览/复制不覆盖/撤回与到期/举报及安全审查；无隐式分享 | N |
| WX15 | P1 | 观察留存/导出/分享漏斗，匿名可选统计；支付及高级模板另行评审 | N |
## 顺序与门禁
先 WX01/04/06/10 技术 spike 并行验证，再 WX02/03/05 核心链路，再 WX07–09 创作分享，最后 WX11–13 发布。P1 不阻塞首版但不得静默删除。每项记录 SHA、设备/基础库、输入/步骤/实际结果/日志或录屏；单元通过不等于微信运行、视觉或发布。普通迭代自主推进，重大视觉/交互或隐私/成本取舍须评审。中文候选清单须用户审核；AppID、主体、备案、真实设备及发布授权为外部依赖，不虚构。不得修改其他端 CI；小程序 CI 仅路径/分支过滤。

## 2026-12-06 技术验证第一轮
- WX01 P: project.config.json、原生 app、Canvas spike、README 已提交；使用 touristappid 临时配置，不是正式 AppID。未运行微信开发者工具，尚不能宣称可编译。
- WX06 P: 单指位移、双指焦点变换、触点 ID、缩放上/下限、退化触点及 rebase 的纯 JS 函数已编写并执行 1300 个断言，源码序列化提交 76b2137eee6f096aafddd3bd191d97da768f448b，复现测试 a97371bd56a022d96292db77c32acef4d18d4a5c。仅孤立数学测试；触摸坐标、渲染、物件命中、连续性、帧率和持久化均未通过微信运行验证。
- WX03/WX08 保持 N: 临时照片选择/PNG导出预览的调用已编写，但无运行证据，不保存照片，不构成正式链路。
- WX04/WX10 保持 N: 模型、存储、跨端协议尚未实现，待 spike。
- 中文候选仅用于工程验证页：选择照片、预览导出、照片导入成功（仅本次会话）、照片解码失败、未导入照片、导出失败；正式产品文案独立审核。

## 第二轮：基础设施与真机技术 spike
- WX03/WX10: 原图复制前后 MD5/大小校验，隔离 USER_DATA_PATH，双槽 manifest 及回读、损坏/未知版本拒绝；20 次模拟 reopen、模拟部分写入/配额故障通过。真实文件系统、媒体完整性重启检查、垃圾回收、备份及 iOS 协议仍未完成。MD5 只作本地工程验证标识，不承诺密码学安全或 iOS SHA256 互通。
- WX06/WX07: 360×480 逻辑 scene、统一 render、旋转命中、按层次选中、有效手势结束才保存、取消还原；离屏导出不含选框。当前只支持矩形命中、基础文字渲染和位图对象，不是完整编辑器。真实 Canvas、手势及 PNG 待设备验证。
- WX04: U2NETP 上游 https://github.com/xuebinqin/U-2-Net (Apache-2.0 仓库许可证，正式权重再核许可)；ONNX rembg fixture https://github.com/danielgatis/rembg/releases/download/v0.0.0/u2netp.onnx，MD5 8e83ca70e441ab06c318d82300c84806。输入 input.1 [1,3,320,320]，输出 1959 [1,1,320,320]，依 https://huggingface.co/skillsafe-ai/u2netp 与 rembg preprocessing https://github.com/danielgatis/rembg/blob/main/rembg/sessions/u2netp.py。运行接口参考 https://nervjs.github.io/taro-docs/docs/3.x/apis/ai/inference/createInferenceSession/ 与 https://www.jsudo.com/m/news/60775.html 。预处理、真实 session 生命周期/超时/输出校验、蒙版双线性缩放、alpha PNG 路径已接入；GitHub 文件下载在本地容器 DNS 失败（curl 6），未取得权重，未运行真实模型，不能声称实际抠图成功。提供显式获取脚本和手动模型加载按钮；无默认联网。该模型仅显著性分割，多物件实例选取仍 open。
- 可重复测试：第一轮 1300；第二轮 1558 独立断言在 authored functions 上执行通过，对应 78a8759/05bc7f8/6420542，随后 scene 新增 sourceAsset 校验需重新运行。另有 adapters.test.js 模拟微信文件和 Canvas/session 契约，待 CI；没有真实微信执行。导出 API 的平台兼容仍待验证（参考 https://github.com/ChrisChan13/wxml2canvas-2d）。
- WX08 仍 N：只有导出技术调用，没有自动布局、透明贴纸正式分享或真实 PNG 验证。所有中文工程文案未审定。下轮先完成模型/设备端运行、真实截图及日志，再进首页和统一编辑器；未验证项保持开放。

### 实际 CI 复验
[47662221225](https://github.com/EvieHe/moments/actions/runs/47662221225)，代码 SHA `49c3f2e0be8ee7b6c7470418bac4c0e577ddaaaa`，job 146122111302 成功；日志逐项确认 PASS 1300 assertions、PASS 1558 assertions、PASS mock adapter and renderer contract；JS syntax 和两个 JSON 检查所在 step 成功。覆盖本轮最终源码及新增 sourceAsset 约束。不涉及微信开发者工具、真机、真实模型或真实磁盘，全部 WX 行仍按上表开放。独立 CI 只匹配小程序分支及目录；无其他端代码/CI 修改。此证据提交仅文档。

## 第三轮：Product V1 候选页面
设计与中文候选：[PRODUCT-V1.md](PRODUCT-V1.md)。WX02/03/06/07/10/12：产品默认首页、日历+本、四列收藏、书内浏览、统一编辑器已接入；本地日期唯一、显式独立页、空日记浏览零写入；照片/文字/贴纸、位移/双指、撤销重做、图层、锁定、导出源码。抠图工程入口保留真实模型校验，贴纸收藏与落纸同一次 manifest 提交。共享 scene/snapshot/wx-storage，产品 namespace 独立于旧 spike。候选 UX 使用临时符号、系统文字弹窗、第一真实素材作为缩略图，未实现完整纸面缩略图、原位编辑、无限画布、真正 alpha 描边和完整品牌视觉，中文未批准；不声明视觉完成。WX05 仍 N（连续取贴未接入）；WX04 模型和多实例未验证；WX08 自动排版未实现；WX09 仅无私人参数的好友入口声明，未验收，保持 N。
### 实际 CI
[47662890099](https://github.com/EvieHe/moments/actions/runs/47662890099)，代码 SHA 4caa7933c15feb4133ca4dad8eec0477632e0e2d；job 146124210309 成功，日志 PASS 1300 + 1558 + 413（共 3271 独立断言），mock adapter and renderer contract PASS，JS syntax/JSON 同一步成功。413 覆盖日期日历、独立本页、素材引用、模拟文件/快照；不是 UI/真机、实际微信编译或持久化可靠性验收。此轮 P 保持开放。下一批优先画布视口、真实取贴状态机、同源回访、自动布局及统一缩略图；并行补真机和模型权重。无自动上传、无支付、无发布。

## 第四轮：创作体验 V2
实施合同：[CREATION-V2.md](CREATION-V2.md)。WX05/06/08 P：空白单指 pan、双指焦点 zoom、fit、纵向纸面内容扩展（上限32768逻辑像素；非无限二维）、原画布 object transform 和取消回滚。照片长按450ms、同触点8px阈值、真实模型就绪后异步蒙版、同 Canvas held overlay/原图缩角/目标栏；1s dwell 打开目标纸面，展开后主动移动才允许落点，收藏+目标写入一次 manifest；过期 token、取消、静止松手无作品写入，可能保留孤立暂存媒体。当前/今天/最多4个最近独立页，非完整目标列表。跨页保存不改原页，返回原页，原图快捷入口可查看；当前页 undo/redo，跨页撤销未实现。显著性模型需先手动加载，真实微信推理未验证，尚非多主体实例识别；原图缩角为叠层预览，未完整复刻 iOS 过渡。自动布局保留锁定、单/双列、预览/取消/应用一次 undo；批量导入附加在旧内容后，不覆盖已有对象。文字真实排版、完整缩略图、透明轮廓及分享仍未完成。画布触点坐标、实际性能/长纸渲染、模型、触感和视觉全部待设备验证；新增中文候选在 CREATION-V2，未审批。
### 实际 CI
[47668814175](https://github.com/EvieHe/moments/actions/runs/47668814175) SHA ee041052aaaf3eae5109c99869dd0aff75a4e288 通过初次 V2 逻辑测试；[47668976194](https://github.com/EvieHe/moments/actions/runs/47668976194) SHA 1c0f1559dc68245b55f9951b2e7e954908dfc41d，job 146143395491 成功且日志确认 PASS 1300+1558+413+1332=4603 断言、adapter/renderer mock PASS、editor page mock integration PASS（pan/cancel/undo/redo/layout preview/cross-page atomic drop）；JS语法、JSON同一步成功。不是微信原生编译、真实抠图或真机验收。新增测试模拟 Page 与存储，不证明平台 touch/Canvas API。WX05/08 由 N 升为 P，所有完整验收项仍开放。后续优先真实模型权重与设备运行、完整目标日历/手帐本、原图连续回访、原位文字、统一纸面缩略图与分享。此提交仅文档。

## 正式 AppID 配置
用户提供的小程序 AppID 已写入 project.config.json，项目名 Moments；配置提交 bfa18fac489bb1520ce9f8e9bbb22ee587b3f203，回读 JSON 确认。WX01/WX13 仍为开放项：账号关联权限、备案/名称/类目审核状态、微信原生编译、体验版上传、真机与发布尚未验证。未使用 AppSecret、上传密钥或提交审核。

## 微信开发版远程交付
用户已配置 repository secret WECHAT_UPLOAD_PRIVATE_KEY（用户确认；不读取密钥）。新增 upload-wechat.cjs 与独立 WeChat development upload 工作流，固定 AppID/分支/机器人1，仅开发版，先执行全部软件测试再安装固定版本 miniprogram-ci@2.1.31；密钥仅注入上传步骤，临时文件不进入包，结束删除。首次运行 [47673140978](https://github.com/EvieHe/moments/actions/runs/47673140978)，代码 SHA 630bc149fe8117f40948661d1d474230322d9f41；已确认 portable regression 与编译器安装步骤 success，实际微信上传结果尚待日志确认。操作与风险见 [WECHAT-RELEASE.md](WECHAT-RELEASE.md)。不自动提审或发布。WX01/WX13仍开放。

## V3 creation checkpoint (2026-12-07)
WX02/04/05/07/08/09/12 partial: calendar/timeline same day; local model SHA256 pinned 309c8469258dda742793dce0ebea8e6dd393174f89934733ecc8b14c76f4ddd8, 4,574,861 bytes; 4 build-only base64 subpackages, license staged, local assembly verifies MD5, lazy load/cache; crop alpha bounds, disconnected mask candidate point selection and all regions (not true instance segmentation), multi-image batch atomic manifest, source revisit, text input sheet, photo shape masks, solid alpha shadow outline/color/width, image preview/save/share and public homepage share. User images stay local until explicit native share. Old data schema remains 1, no destructive migration. No device acceptance. Model packages compile/require.async/run, shadow output, actual sharing APIs, performance and multi-subject quality still need verification. No dashed outline, unrestricted target browsing, backup or editable exchanges. Chinese copy not approved.
Evidence: 0.1.1 retry 47673140978 success; V3 initial 3410e70ff4ca626c8e392fa0567ed490f6b622a1 run 47728900193 all portable tests/model staging passed, native compiler failed escaped WXML quotes; repaired home and editor and added literal/handler tests. Corrected source SHA 6317c1feaa2eb3d60ffd520d07976de4779a43d8; run 47729163828 portable regression and model staging passed, upload still pending. WX09 now P source candidate; all WX04/05/07/08 still P, WX11 N. Keep prior working experience version until new upload succeeds and device test passes.

## V4 continuous lift checkpoint — WX04/WX05 (2026-12-07)
- Prior corrected V3 run 47729163828 completed success; explicit log WECHAT_DEV_UPLOAD_SUCCESS version=0.1.3 sha=6317c1f robot=1. No device evidence inherited.
- Source SHA 46dfd3db49aaa042d12c5372a08b68d73d56857b: single-photo picker displays original in same Canvas, explicit original save; hold tracks touch ID, prewarms and caches model mask, rejects background, draws live offscreen cutout before PNG/import, reveals paper only after crossing photo edge, 180ms corner shrink, paginated complete existing notebook pages plus current-month dates, 1s dwell preview, direct rail release append layout, precise paper drop, source return and cross-page display. PNG fallback, no manifest writes for cancelled lift; staged original/failed post-release media may remain. Cross-page preview data changes atomic with catalog; no cross-page undo implemented.
- V4 run [47730717772](https://github.com/EvieHe/moments/actions/runs/47730717772): all portable tests incl new lifecycle and PNG fallback passed; model staging passed; actual ONNX CPU smoke and WeChat upload pending at this observation. No native device test or visual/fps evidence. U2NetP disconnected salient regions, not semantic instance segmentation, may merge adjacent objects or miss subjects. Need test 20 varied real images, iOS/Android phones, repeat source 20 times, backdrop/multitouch/early release/target race/album refusal and reentry. All WX04/05 remain P; no final acceptance. Design contract LIFT-V4.md; user Chinese copy remains candidate.
