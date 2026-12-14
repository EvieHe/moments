# C08-r2 · 公共主体提取预览（技术）
- 产品：MF-20261214-CREATION-C08.md；源码基线 integration/ios-v1 @ 2ef90edeaa35184135d14b67c995bae276bb4e32。实施前再次锁 HEAD，保留并行提交，仅唯一产品分支开发。
- 根因（已读实际源码）：JournalNewPageImportFlow.swift:221/867–1050 按原照片索引存单结果、纵向列表且整批提交；DynamicStickerEditor.swift:214–288 的 JournalLayoutPreparedSticker.extract 静态只留最大主体、近面积报错，动态同样按最大主体自动挑选；PersonalRoot.swift:7738/7817/7948/9767 多路提取直写或转旧 startBatch。Capture/JournalSubjectLiftService.swift:221–246/287–361 已有磁盘多主体结果及整图拒绝门槛，继续复用。SharedStickerGrid 含浏览密度/缩放/滑选/锚点，StickerPreviewDrawer 为单贴详情分享，均不整套复用。

## 1. 最小架构
T01 服务：复用 extractAll 的 Vision 分离、mask 门槛及取消；适配为按源输出有序候选集（稳定 sourceID+subjectID、透明/动态类型、bounds、thumbnail、真实资源引用）。不修改既有手动取物/拖放接口的语义；动态复用 DynamicStickerSession 候选及跟踪，避免自动选最大。透明 PNG 直导保留独立校验。不要引入第二套抠图算法或全局单例。
T02 会话：源表、候选表、selectedIDs、源失败/进度、operation token、target/baseline、提交冻结快照。按原素材顺序和稳定候选顺序显示；默认选中新成功项，重试保留已明确选择；改选仅失效变化源，旧异步结果不能进入新会话。原图及派生分离、同源资源只存一次；优先沿用磁盘工作区和既有 budget，缩略图异步小尺寸缓存，限制并发与峰值，不预解码所有高分图。临时目录生命周期跨预览/重试/提交，结束清理，不因原 task defer 提前删除。
T03 UI：新增轻量公共 SubjectSelectionDrawer/固定四列选择网格（命名可调整），复用贴纸基础 cell/主题/JournalMotion/抽屉容器，不改变 SharedStickerGrid 的浏览手势。UI 只接收候选状态、选择与动作；视图不识别、不保存。处理与结果同容器、固定 footer、零选/处理中/提交中禁用、可取消；已完成结果渐进出现，错误就地恢复。纸面入口复用视口和 overlay，非编辑器复用现有创作容器，禁止堆叠 modal。独立小型 SwiftUI leaf view，防 Release 编译复杂度。
T04 提交：所有自动批量入口先 prepare→review→commit，统一输出选中候选（源索引元数据随候选展开）；按目标适配现有 store API 和原子 manifest/历史事务，不复制存储。现有 startBatch 的 JournalBatchSource.cutouts/sourceBounds 必须同索引过滤；临时目录不可在预览期间清除。现有页/组/槽校验 baseline、epoch、目标及容量；重复点击和迟到回调拒绝。动态跟踪失败保留选择，提交失败保留资源可重试。原图回退必须显式且有类型区分。
T05 接入矩阵：JournalNewPageImportFlow 的 collect/extract/daily/readySticker（直导按既定意图）及 PersonalRoot existingMediaImportView、paperLayoutImport、startBatch 自动分支；相机、模板槽、替换及 DynamicStickerBatchEditor 做实际调用链盘点。单槽/替换仅一项；已有贴纸和明确主体操作不得经过新选择抽屉。按场景传主 CTA、选数限制及目标，不按素材数量推断意图。

## 2. 验证与交付
- 单测：一源多主体、稳定排序、默认全选/反选/全选、部分失败重试、容量、单选、取消/旧 token、日记录 metadata 对齐、过滤 cutouts/bounds、原图拒绝、失败重试不重复提交。
- 原生 UI/集成：按产品 A1–A7 逐项真实入口、存储及重开；预览数据不得仅用 mock 证明业务完整；保留历史门禁。真机录屏/性能指标单列，未运行不宣称通过。
- 实施顺序：先公共候选和选择契约，再 UI 与全局/编辑器入口，继而旧批量/动态/模板适配及回归；集中提交不等待中间 CI，最终按 runbook 触发同源 CI 与安全个人内测。不新增发布分支。若某个入口仍直写，不能标记 C08-r2 完成。
- 状态：文档基线，未宣称业务实现/自测/核对通过。后续以真实提交、精确 CI/Job、TestFlight 与实机证据更新本节。


## 3. 累计实现证据
候选 `1305ec6034d0e24017f69939af85e1923505d512`（产品分支），共用 JournalSubjectReviewSelection / JournalSubjectReviewGrid，原生选材 sheet 与磁盘批量 overlay 两个轻量宿主；DynamicStickerSession.reviewSource/trackReviewCandidate 只跟踪选中主体。旧 startBatch 复用源文件工作区，JournalBatchSource.selectingSubjects 同步过滤 URL/几何/日期元数据；确认和失败重试均校验原目标。共享资源按不可变 Data 去重预算，原 Store 事务保留。4 个新增 XCTest、1 个系统 picker UI 测试已入库，独立 Swift 逻辑检查 6633 断言通过（metadata 替身，非原生整体验收）。同源 [CI 49199965434](https://github.com/EvieHe/moments/actions/runs/49199965434) pending；旧候选仅 Linux 已过。剩余专用模板/替换自动提取入口核验、动态显式静态回退、真机动效/性能、Native 与 Release 验收见产品文档实施检查点；不声称全量闭环。没有绕过 TestFlight 必要安全门禁。


## 4. 剩余业务实现
候选 `b2ad37533154c62d15707b2e9ec4c47edc70ef68`。stageReviewedLayoutMedia 复用 prepareCreationMedia、mergeLayoutStage、validateLayoutMedia、withDurableLayoutFiles，静态/动态贴纸引用校验包含 sourcePhoto、帧、movie；replaceWithReviewedSticker 以 expected page 与目标相等为事务门槛。DynamicStickerSession.staticReviewCandidate 使用同一采样 frame + candidate.url，JournalSubjectTrackRecovery 统一逐项回退、重试与调整，保留其他候选。keepReviewedStickers 支持同一批混合静态/动态结果，不以两次提交实现。原生 SwiftUI 复杂类型错误已针对性拆分视图与显式化资源数组构造。新增模板零写入与回退精确资源 XCTest，尚未执行；同源 [CI 49203873455](https://github.com/EvieHe/moments/actions/runs/49203873455) pending。见产品第5节；保留真实验证和发布门禁。
