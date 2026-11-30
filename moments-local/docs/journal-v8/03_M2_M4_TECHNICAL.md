# M2/M4 · 可行性、架构与数据协议
设计稿，不是原生实现。基线 5ee03e6：iOS17 SwiftUI、NotebookStore @MainActor、SQLite memory/memory_photo/checkin/point_event，MemoryEntry 作者与 ID；Wish.fulfilledMemoryID 仅一个旧 ID；SecureNearbyCoordinator 使用签名 GiftPayload 与 inbox/outbox，SQLite envelope ≤3,000,000 bytes、wire frame ≤3,200,000 bytes，旧 shareMemory ≤5照片、压缩总2.5MB；备份旧 JSON 限160MB、照片15MB。不能直接沿用旧 JPEG 分享函数传 PNG/整页。

## M2 风险先证伪
Apple 官方：https://developer.apple.com/videos/play/wwdc2023/10176/ ，https://developer.apple.com/documentation/visionkit/imageanalysisinteraction/subject ，https://developer.apple.com/documentation/vision/vngenerateforegroundinstancemaskrequest 。iOS17 VisionKit ImageAnalyzer/ImageAnalysisInteraction（.imageSubject），subjects、subject(at:) 及 Subject.image / image(for:) 可取透明主体。UIKit UIImageView + UIViewRepresentable，ImageAnalyzer.isSupported 检查；在专用预览分析，不在画布每层持续运行。原生交互菜单/拖放是否可插入自定义收藏动作需实际验证：若系统长按不能可靠接续跨视图拖动，优先使用 VisionKit 程序化点位 API + 自己的持续长按识别器；若仍不能稳定控制，改 VNGenerateForegroundInstanceMaskRequest，用 tap/hold 命中 instance mask 的 label，CoreImage 合成透明 PNG。不得假定原生 Copy/系统贴纸库可直接读写。Vision 请求在后台串行、可取消，mask/图像缓存以输入图哈希为 key，imageID/sessionID 校验过期结果。EXIF orientation 归一，aspectFit 内容矩形→归一化图像点→像素，边界/透明区判断；选择失败不默认把全部主体塞进来。
M2 真机样本建议 40：人物、宠物、杯、餐食、鲜花、玻璃、相邻两物、复杂背景各5。飞行模式且原图已下载，测试正确命中、alpha、透明边界、取消、峰值内存、耗时；建议 ≥85% 清晰普通主体能获得可用结果（预先人工标注标准），典型 12MP 首次 p95≤3秒、前台帧无明显阻塞（目标待实测），复杂图允许失败。相册授权拒绝、相机权限、A12/较旧支持设备、至少 iOS17 与现有真机版本；模拟器只测布局，不能证明 AI 能力。若主要样本失败，优先修点位/姿态和分割路径，不静默改成云服务。

## M2 连续触摸专项（P0阻断）
Apple 官方 UIKit 长按是连续手势（began/changed/ended/cancelled）：https://developer.apple.com/documentation/uikit/uilongpressgesturerecognizer 。VisionKit subject(at:) 是异步按点查询：https://developer.apple.com/documentation/visionkit/imageanalysisinteraction/subject(at:) 。两者存在不代表系统主体拖拽能自动跨 SwiftUI sheet。比较 A 原生 VisionKit drag session 与 B 自有长按＋程序化提取（推荐 B 为可控候选），记录真实设备的同一次 touch/gesture ID。若 B 获取主体受系统交互限制，改 Vision instance mask，仍保留相同交互状态机。不要系统长按与自有拖动并行抢触摸。
根宿主 QuickCaptureHostController/UIHostingController 外的稳定 UIView 持有识别器与全屏 overlay，整个触摸期间不 push/present/dismiss、不中途替换触摸宿主，不依赖跨 SwiftUI view 自动交接 DragGesture；以根坐标追踪指针，转换到目标/展开画布逻辑坐标。缩略图展开是宿主内状态变化，目标模型冻结；overlay 无交互、内容层按 state 更新。预分析图片、缓存 mask/缩略图；异步结果带 imageID、sessionID，cancel/ended 后不允许恢复提交；长按前分析未就绪可显示进度，释放不提交，候选可点按恢复。若原生方案无法同一次触摸，阻断连续拖拽验收，不默默降级。
状态机：idle→preparing/pressing→lifted→dragging→targetEntered→(hoverOpening→expanded / datePicker)→dropIntent→committing→committed/failed；cancelled 从任何未提交态退出，无副作用。hover timer 绑定 session+target+generation，进入/离开及位移重置；阈值450–550ms/700ms/12pt为设计初值。expanded 必须在动画完成且用户移动至有效画布后启用精准落点，动画中释放 fallback 到原目标自动放置。新建日期未选择时 release 仅保留候选与日期选择器；选择日期后以同一 intent 提交。二指/系统中断/切后台/来电取消未提交手势，已进入 committing 的操作根据持久化结果恢复，不重新写。边缘自动滚动用 CADisplayLink，仅 expanded，松手/取消停止；坐标包含 scroll offset 和 scale。无障碍点按走相同 commit 路径。
验收：两台支持设备至少各30次清晰主体拖拽（今天快存、最近展开落点、新建日期、取消各类），记录同一手势从提取到 release、动画中release、跨目标、日期条、小屏、滚动、系统中断。目标预分析完成后的浮起反馈≤150ms（待测）；普通素材快存反馈以真实落盘为准，期望≤500ms（不虚报）。不允许二次长按、手指跳变、意外打开系统菜单、错误目标或重复落库。飞行模式测试。模拟器/网页只能证明状态机思路，不替代真机。
 
## 架构
QuickCaptureCoordinator + DropSession（稳定 UIKit 宿主、只负责手势和目标）、AutoPlacementEngine（纯函数）、JournalRepository + JournalEditorModel（主 actor、临时画布与 command stack）、MediaAssetStore（串行 actor 文件/哈希/引用）、SubjectLiftService（可注入 fake）、JournalRenderer（同一 document → 阅读/缩略图/导出，编辑手柄另层）、JournalExchangeAdapter（复用安全身份、配对、outbox/inbox）、BackupV3Adapter。现有 NotebookStore 作为公开协调入口，不平行再建一套积分/日期/心愿。SwiftUI Canvas 可用于绘制/导出但可编辑元素用可命中 View 或 UIKit bridge；统一文档坐标。优先 iOS17 API（MagnifyGesture/RotateGesture），手势会话聚合。媒体后台处理，UI 只消费状态/缓存。
 
## 实体与约束
|实体|核心字段|
|---|---|
|JournalPage|pageID UUID, ownerID, dayKey 固定公历字符串, originZoneID, revision, documentVersion, logicalWidth=360, height=480*n(1..6), mood?, createdAt/updatedAt, tombstone; UNIQUE(ownerID, dayKey)。自己的权威页单写，接收页独立存储，不能以对方 ID 写自己的页。|
|JournalElement|elementID UUID, pageID, kind photo/sticker/text, assetID?, text/style?, centerX/Y, baseWidth/Height, scale, rotation, zIndex, crop?, borderStyle, legacyMemoryID?, originAuthor?, wishID?（关联表更合适）；有限数值、坐标与大小限域；text 5000字、每页≤200元素建议值；稳定 z 排序。|
|MediaAsset|assetID UUID, sha256, byteCount, mediaType, pixelW/H, safe relative path, owner/origin, createdAt；照片 JPEG/HEIC规范化导入，贴纸 PNG alpha；同内容物理去重，逻辑对象身份分离，按引用 GC；源原图可选保存，贴纸分享不带源图。|
|Sticker|stickerID, assetID, ownerID, originalCreatorID, sourceAssetID?（本地）、outlinePreference, createdAt, lastUsedAt, isArchived；同收藏重试去重；复制为新元素ID而非新二进制。|
|LegacyMemoryLink|memoryID PK → pageID + element IDs/锚点，旧 ID 保留用于心愿与历史路由；归属固定；旧记录迁移完成后冻结旧编辑入口。|
|JournalWishLink|wishID UNIQUE → pageID，保留 fulfilledMemoryID 兼容旧关联，新增可选 fulfilledJournalPageID（不能伪造 MemoryEntry）。一个日页可对应多个已实现心愿。|
|QuickDropOperation|opID unique, owner/day, targetKind, elementID?, stickerID?, sourceSessionID, intentHash, status committed/undone, resultingRevision, createdAt；用于重试与撤销；提交成功记录与页同事务，重复ID不同内容拒绝。|
|JournalDraft|owner/day unique, baseRevision, draftDoc, sessionID, updatedAt；仅本机、可恢复、不纳入首页/积分/外发；自动保存防抖约500ms并在切后台/离开尽力 flush。|
|ReceivedPageVersion|senderID, sourcePageID, revision, manifestHash, document, receivedAt, latest marker；UNIQUE(senderID,sourcePageID,revision)，相同版本不同 hash 拒绝，旧版本保留但不覆盖最新。|
|MediaTransfer|transferID=operationID, recipientID, manifestHash, chunk hashes/sizes, received bitmap, expiresAt, state；仅暂存区；接收完成一次原子导入+回执。|
 
日页存 SQLite 元数据/文档 JSON 与索引化 asset references（不只一张图片），采用独立表，不插进当前每次 save 都 DELETE/reinsert 的 memory 表；所有写入同一数据库事务管理器，禁止内嵌 BEGIN；原有 save 改为内部事务原语。旧文件在迁移与升级验证期不删除。页面 save 与 point_event 和 wish 更新必须共用 SQLite 事务；先以临时文件写入、校验、原子 rename 到内容地址，DB 提交后 publish；崩溃留下孤儿文件可通过延迟 GC 回收，绝不能先删仍被 DB 引用的文件。磁盘满或 DB 失败回滚页/积分/wish，草稿保留。每编辑会话 baseRevision compare-and-swap，冲突不覆盖；同一 commitID 幂等；状态有效后后台生成封面缓存，以 pageID+revision+rendererVersion key；缓存不是事实源，旧结果不能覆盖新版本。
快存事务：以 operationID 唯一约束，目标 dayKey 在进入/选择时固定（跨午夜不变；积分仍以提交日判断）；BEGIN IMMEDIATE 后检查目标草稿/读最新 revision，调用确定性 AutoPlacementEngine。候选矩形按阅读顺序扫描（16边距、12间距），用旋转/缩放后保守 AABB 与现有文本/图片框检测；按源宽高比、默认长边和可用尺寸生成候选，不修改原元素。空间不足增加480逻辑单位直到6段/200元素，限制失败不创建空页。手动点以 root→canvas transform/scroll offset 保存，视觉默认尺寸与落点一致；在页发生并发变更时自动重算自动位置，精准落点若布局坐标/基准revision变化则保留候选请重放置，不能静默移位。写入媒体引用、收藏、元素、页 revision、QuickDropOperation、适用积分/wish，原子提交后 publish。已存在未完成草稿时不合并/发布，提示进入原草稿或其他日期；编辑器内 drop 只执行一个可撤销 draft command。撤销快存：按 opID 删除未被后续编辑的对应元素，必要时清理新建空页；不删除收藏、不冲销或重复授予已获首次奖励，不回滚后续其他元素；失效则进入编辑。撤销本身幂等。文件暂存直到确认，失败/取消安全 GC；retry 复用同 intent。收到同一操作已提交可直接回结果而非再次添加。

有效内容：至少一项非空文本、有效媒体或已有迁移内容；情绪本身不奖励；接收/整页复制不奖励，主动新增内容判定由命令 provenance 持久化，不凭 UI bool；今日 first_memory:day insert-or-ignore，保留旧流水。旧同日记录即使未发分，后续不补发旧迁移奖励；新日自主首次有效记录一次 +3。Wish 关联必须校验本人、保存成功，已完成不重复创建记录。
 
## 迁移/恢复
1. 备份原 SQLite 与媒体目录；旧记录读取 DB event_day、作者、ID、照片顺序、revision；分 owner/day 归组，同日按 createdAt/id 排序，确定性垂直布局，心情选最后非空为页 mood，原每条 mood/date/text 保留在元素元数据；超长超过编辑限制的历史日进入只读完整 legacy 内容区，按段显示，不截断/丢弃，后续可手动整理成可编辑元素（仅历史极端降级）。缺图占位并保留原引用。旧映射记录一条一次，迁移可重跑、回滚，历史积分不增。
2. 新读模型成功后切换时光/全局＋/约会详情旧链接；单条旧 shareMemory 接收保持旧作者，映射到对方历史只读区，不覆盖已收到的 V8 页；过渡期同日同时收到旧单条与新页，若 manifest 包含 legacy IDs 去重展示，否则分来源标记。避免双份可编辑事实源。备份升级 V3：页/图层/草稿（显式备份选项）、库、引用、收件版本、旧映射、原有积分/愿望/礼物归档；不导出私钥、不解冻旧权益。旧 v1/v2 先原路径恢复再迁移。V3 需采用版本化文件包流式读写（不把几百 MB 媒体拼成 base64 JSON），总空间预检、清单哈希、原子导入；旧版不能打开 V3 时明确提示保留旧备份。恢复到新设备的自己日页以当前已授权本机身份恢复为可编辑，保留 originOwnerID 与 lineage，冲突同日不得覆盖；受赠版本仍只读。原权益继续冻结/对账规则。回滚只支持迁移前备份，不允旧 App 静默写入新日页格式。
 
## 分享协议（新增，旧券协议不改）
系统导出：JournalRenderer 在画布逻辑单位固定输出 2–3× 像素，长页按段渲染，原色/白边按当前显示；导出图片不含隐藏图层与 EXIF/GPS；PNG 贴纸保留 alpha，share sheet 接收平台可能转码，不承诺透明度由对方平台保留。文件分享后清理临时文件。
TA：协商 journalTransferV1 capability（通过新增兼容握手字段/签名 transcript；旧版未知字段兼容需真机验证）。旧版不发未知 GiftWireKind；提示「TA 更新后可接收可编辑手帐」，仍可系统图片分享。
新增专门 signed journal transfer manifest：协议版本、transferID、kind=journalPage/sticker、sourceOwnerID、sourcePageID/stickerID、revision、dayKey、document/schema、assets[{id,sha256,bytes,dimensions,mime,chunkCount,chunkHashes}]、recipientID/pairEpoch/identity fingerprints、payloadHash、签名。只发送画布实际可见资源（照片裁切版而非隐藏完整原图；复制后只能编辑可见裁切内容），按需压缩到≤2048长边照片和≤1024长边贴纸，保持 alpha；大图原件本地保留。每块建议≤256KiB raw，签名 envelope 或 signed manifest 验证 + 块 hash，实际 encoded bytes 严格低于现有3MB/3.2MB；不将整页 JSON base64 塞入现有 GiftPayload，新增独立 wire frame kind + 独立 transfer store，保留现有签名/配对基础。传输状态：准备→等待同意→分块→校验→接收者原子写→签名ACK→发送方 delivered。接收摘要/缩略图也必须限额并确认，不自动加载远程任意路径。每次传输建议上限 25MB/80资源/200元素（超限提供选照片质量或系统导出，不静默删素材）；超限与内存风险在 M2/M5 压测调整。manifest 分配前验证数量/长度/尺寸/路径/hash/signature/recipient/capability；拒绝无效 mime/像素炸弹/非有限 transform/嵌套巨大 JSON；不信任文件名。
重复同 transferID+hash 只恢复 missing chunks 或返回原ACK，冲突同 ID 不同 hash 拒绝；断开保留 bitmap 和签名 snapshot 及文件 pin，重新配对身份变更要求新授权；部分文件永不在库显示，失败/拒绝清理 staging（未送达状态不假成功）。接收资产引用、received snapshot、inbox accepted、receipt 持久化在同 SQLite 事务内；图片文件先验证落盘，失败回滚；ACK 丢失可由已提交 receipt 重新发送。快照不可变；新 revision 需要新 operationID。独立 TA 页可复制，不自动覆盖，远端删除不撤销已接收副本。
 
## 实施顺序与可行性关卡
S0 端侧抠图/连续拖拽与展开 spike + 编译恢复（真机）；S1 数据 schema、迁移、草稿、积分/wish 事务；S2 自动排版/快存事务、原生画布编辑、渲染与保存，固定 fixture 与真实原生截图；S3 贴纸库、相册/相机/提取、编辑集成；S4 系统导出与 TA 传输/备份；S5 全量回归/双机。各阶段必须构建可用，不先生成一套独立视觉 App。S0 未通过不宣称 VisionKit 已可用。