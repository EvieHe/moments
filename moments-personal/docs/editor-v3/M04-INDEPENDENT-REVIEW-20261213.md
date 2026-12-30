# M04 r3 独立 Review｜2026-12-13

## 用途与边界

给本轮集成开发 Agent 的独立审查参考，不是新增需求、强制修复指令、发布门禁或验收结论。请结合实时 HEAD、M04 r3 二次评审（3a4c407）、原反馈和当前实现自行判断合理性；可以采纳、调整、暂缓或驳回，尤其不要重复修复已解决的问题。优先级是 reviewer 的建议，而非产品审批。未做真机或模拟器测试。

审查起始 SHA 46eaaa9bc788814737983732c626600776acb26d；增量复核 SHA 6b9dd47e50fd78943c9861a3b83dea9f40a62939。写入本文前再次核对 PR #9，HEAD 已变为 a27daaba0067415808af301ce88bc6385a8b6f23；两者之间仅 StudioMovie.swift 与 JournalMediaTests.swift 变化，已追加相关证据。以下链接固定源码版本，不代表分支持续不变。

## 仍值得评估的问题

### R01｜普通照片 / Live Photo 部分失败重试可能改变选材顺序（建议 P1，源码确认）

- 证据：[PersonalRoot.swift L8467–8519](https://github.com/EvieHe/moments/blob/6b9dd47e50fd78943c9861a3b83dea9f40a62939/moments-personal/App/PersonalRoot.swift#L8467-L8519)、[L6005–6036](https://github.com/EvieHe/moments/blob/6b9dd47e50fd78943c9861a3b83dea9f40a62939/moments-personal/App/PersonalRoot.swift#L6005-L6036)。普通导入先提交成功项，再重试缺失项；草稿和显式填充已使用有序暂存机制。
- 复现建议：选 A/B/C，A 或 B 首次加载失败，重试成功后进入 Cluster / 视觉日历，比较纸面或槽位顺序。
- 预期与风险：若产品意图是始终遵守原选择顺序，不应变成 B/C/A；若普通导入明确采用按成功时间追加的语义，则请结合产品约定重新评估该问题的优先级。
- 可选思路：复用有序导入事务，或维护原始选材序号与稳定实例 ID。保留已成功素材、部分成功及取消语义，避免为了顺序引入不必要的复杂度。

### R02｜草稿资源加载成功后，暂存失败的恢复能力不足（建议 P1，源码确认）

- 证据：[PersonalRoot.swift L6497–6509](https://github.com/EvieHe/moments/blob/6b9dd47e50fd78943c9861a3b83dea9f40a62939/moments-personal/App/PersonalRoot.swift#L6497-L6509)、[L6529–6535](https://github.com/EvieHe/moments/blob/6b9dd47e50fd78943c9861a3b83dea9f40a62939/moments-personal/App/PersonalRoot.swift#L6529-L6535)、[L6561–6569](https://github.com/EvieHe/moments/blob/6b9dd47e50fd78943c9861a3b83dea9f40a62939/moments-personal/App/PersonalRoot.swift#L6561-L6569)、[Live L5992–6002](https://github.com/EvieHe/moments/blob/6b9dd47e50fd78943c9861a3b83dea9f40a62939/moments-personal/App/PersonalRoot.swift#L5992-L6002)。
- 全部加载成功或选择仅使用已加载项时，acceptLayoutPhotos 的 Bool 失败结果被忽略。暂存校验/容量/排版失败会提示错误，但当前调用没有继续保留这批已加载 bytes 供重试。与已应用作品永久丢失不同；原作品的原子写入保护仍在。
- 复现建议：在加载成功后注入暂存或容量失败，调整参数后重试，观察是否必须重新选图。
- 可选思路：保留可重试的临时导入事务与顺序；也可采用其他合理恢复方案，注意内存预算、取消和 stale session 隔离。

### R03｜排版大小与纸面控点同步的边界行为（建议 P2，待实测）

- Cluster 已共享 groupScale；日历已共享 draftTransform.scale；不再把缺乏双向同步认定为现存缺陷。
- 参考：[PageLayoutPanel.swift L79–95 / L322–328](https://github.com/EvieHe/moments/blob/6b9dd47e50fd78943c9861a3b83dea9f40a62939/moments-personal/App/PageLayoutPanel.swift#L322-L328)、[CalendarLayoutPanel.swift L277–284](https://github.com/EvieHe/moments/blob/6b9dd47e50fd78943c9861a3b83dea9f40a62939/moments-personal/App/CalendarLayoutPanel.swift#L277-L284)。
- 建议交替使用纸面缩放控点和 Size slider，触碰边界、切换面板、改变间距和留白，观察数值与实际构图是否始终一致、画布视口是否保持。不建议在未发现失败前重写机制。

### R04｜相机 Live Photo 草稿路径的比例保留（建议 P2，待实测）

- [PersonalRoot.swift 相机回调](https://github.com/EvieHe/moments/blob/6b9dd47e50fd78943c9861a3b83dea9f40a62939/moments-personal/App/PersonalRoot.swift#L8328-L8355)。草稿 Live 分支传入 still/movie，普通 Live 分支则显式传 cameraAspect；两条路径是否产生同一取景效果尚未证明。
- 建议真机选择非默认比例，用普通导入、排版草稿导入、模板填充分别拍摄 Live，比较封面、播放、裁剪及导出。若相机输出本身已携带正确取景，则可判定无需修复。

## 已修复的原疑点（源码复核，不重复列为缺陷）

- 迟到回调：arrangementEpoch / layoutImportEpoch 与取消失效、照片及 Live 草稿回调和重试检查已接入；[源码](https://github.com/EvieHe/moments/blob/6b9dd47e50fd78943c9861a3b83dea9f40a62939/moments-personal/App/PersonalRoot.swift#L6539-L6571)。仍建议延迟回调 + 同页取消重开实测，不把源码检查等同于端到端通过。
- 草稿部分失败乱序：OrderedLayoutImport 按原索引补齐，尚未覆盖普通导入（R01）。
- 换月格线：换月入口 preserveGrid:true 已贯穿模板预览及提交。[入口](https://github.com/EvieHe/moments/blob/6b9dd47e50fd78943c9861a3b83dea9f40a62939/moments-personal/App/StudioControls.swift#L200-L206)。可复验删除/移动→换月→重开、主动重套恢复。
- 裁剪动态贴纸静态 MP4：动态帧移除静态裁剪缓存，a27daab 进一步提取 renderFrame 并新增 [testMovieFrameRenderDoesNotUseStaticTrimForMovingSticker](https://github.com/EvieHe/moments/blob/a27daaba0067415808af301ce88bc6385a8b6f23/moments-personal/Tests/JournalMediaTests.swift#L7)。[新渲染实现](https://github.com/EvieHe/moments/blob/a27daaba0067415808af301ce88bc6385a8b6f23/moments-personal/App/StudioMovie.swift#L31-L53)。没有运行该测试，实际视频输出仍待验证。

## 数据与设备回归参考

源码已见原子 manifest 写入、文件失败清理、未上纸媒体引用、历史/清理隔离；未发现足以确认新 P0 数据永久丢失或启动必崩的证据，不等于没有风险。优先用混合四类媒体 4→1→冷启动/清理/备份恢复→4 检查 ID、样式、媒体引用、原位置及导出；另关注保存失败、撤销、旧包升级、密集图片编辑进入、至少五个动态媒体播放、真实相机及 iCloud 慢加载。原失败用例仍参考交接表，不在此重新定义验收标准。

## CI 证据边界

复核 6b9dd47 时 [49003373753](https://github.com/EvieHe/moments/actions/runs/49003373753) 为 pending（push）；不能用于证明 a27daab 或更晚源码通过。本 Review 未手动触发 CI、发布或合并，未运行 iOS 测试。开发 Agent 可依据最新同源结果独立判断。
