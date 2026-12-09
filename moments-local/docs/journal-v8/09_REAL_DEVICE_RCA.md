# V8.2 真机反馈排查与修复任务
状态：待用户审查；只改文档。证据基线 344500d4cd0de43dc8dac23db28e1e8c42a02d85。用户实际反馈：把贴纸拖入下方框，缺少动效和成功提醒，松手未进入对应笔记；全局＋没有直接长按提取。已经确认代码缺口；未取得具体触摸日志，不能确定哪一条命中分支导致该次松手失败。

## 根因与证据
以下链接固定到排查基线，避免后续代码行移动影响复核。
|ID|现象|证据|结论|
|---|---|---|---|
|R1|正常入口缺失|[RootView.swift L44–45,70](https://github.com/EvieHe/moments/blob/344500d4cd0de43dc8dac23db28e1e8c42a02d85/moments-local/Moments/RootView.swift#L44-L45)、[EntryEditor.swift L230–245](https://github.com/EvieHe/moments/blob/344500d4cd0de43dc8dac23db28e1e8c42a02d85/moments-local/Moments/EntryEditor.swift#L230-L245)|＋仍旧编辑器，导入仅追加 JPEG；未接预览/抠图，相机权限亦缺失。确定。|
|R2|靠近框无感|[JournalLiftLab.swift L248–257](https://github.com/EvieHe/moments/blob/344500d4cd0de43dc8dac23db28e1e8c42a02d85/moments-local/Moments/JournalLiftLab.swift#L248-L257)|仅 alpha 0.72/1 与选择触觉；无吸附、缩略图放大、可放落点。确定。|
|R3|视觉进入但未命中|[JournalLiftLab.swift L208–213,248–252](https://github.com/EvieHe/moments/blob/344500d4cd0de43dc8dac23db28e1e8c42a02d85/moments-local/Moments/JournalLiftLab.swift#L248-L252)|浮动图中心 touch.y-70，命中用 touch 本身。确定存在偏差；该次是否命中失败待真机日志复现。|
|R4|松手突然消失|[JournalLiftLab.swift L239–243,293–298](https://github.com/EvieHe/moments/blob/344500d4cd0de43dc8dac23db28e1e8c42a02d85/moments-local/Moments/JournalLiftLab.swift#L293-L298)|endTouch 在 apply 前隐藏浮层和展开纸面；无法连续呈现落下。确定。|
|R5|无成功提示|[JournalLiftLab.swift L326–353](https://github.com/EvieHe/moments/blob/344500d4cd0de43dc8dac23db28e1e8c42a02d85/moments-local/Moments/JournalLiftLab.swift#L326-L353)|status 调试文字/触觉代替完成态；precise guard 可能静默返回。没有成功后真实缩略图/撤销。确定。|
|R6|笔记没有贴纸|同 R5；[SQLiteNotebookDatabase.swift L1080 起](https://github.com/EvieHe/moments/blob/344500d4cd0de43dc8dac23db28e1e8c42a02d85/moments-local/Moments/SQLiteNotebookDatabase.swift#L1080)|apply 仅内存 pages/collection，不调用 repo.drop；withJournalRepository 仍为显式 staging 接口。即使试放成功也不会进真实手帐。确定。|
|R7|目标并非真实最近页|[JournalLiftLab.swift L183–205](https://github.com/EvieHe/moments/blob/344500d4cd0de43dc8dac23db28e1e8c42a02d85/moments-local/Moments/JournalLiftLab.swift#L183-L205)|日期固定今天/-1/-3；按钮只有标签。确定。|
|R8|展开错存/取消风险|[JournalInteractionCore.swift L24–38,57–77](https://github.com/EvieHe/moments/blob/344500d4cd0de43dc8dac23db28e1e8c42a02d85/moments-local/Moments/JournalInteractionCore.swift#L57-L77)|opening 无条件回锁定目标，expanded 忽略新 hit；ended 调用 updateDrag 可能生成未展示的移动状态。确定存在分支风险；未证实为本次触发。|
|R9|落库后仍无法查看的潜在缺口|[CalendarScreen.swift L61–76](https://github.com/EvieHe/moments/blob/344500d4cd0de43dc8dac23db28e1e8c42a02d85/moments-local/Moments/CalendarScreen.swift#L61-L76)、NotebookStore L106–111,502–516|首页/日历仍使用 MemoryEntry 读模型，尚无 JournalPage 发布/缩略图/重启读取链。不能只接 drop 就宣称修复。|
 
## 实施任务（审批后执行，按真实路径串联）
|任务|改动范围|独立验收/依赖|
|---|---|---|
|F1 收集入口与预览|RootView、QuickCaptureHost、相机/相册、Info.plist、EntryEditor复用|A44–45；保留原记录能力；设置实验退出正式路径|
|F2 连续触摸/命中|JournalInteractionCore、DropHitResolver、稳定UIKit宿主|A46–49；同一可见锚点、释放分支、动画 generation、取消；先通过真机|
|F3 反馈与状态|目标条/真实日页缩略图、浮层、展开与幽灵落点、保存中/结果反馈|A47、A50；与真实回执绑定，不用 alpha 或震动代替|
|F4 事务接入|NotebookStore facade、JournalMediaStore、JournalRepository、operation receipt、撤销、草稿|A50、53–54；当前 J1 可复用，补适配/串行写/错误分类，禁止实验内存|
|F5 读模型与真实页面|JournalRenderer、CalendarScreen、MemoryCoverCarousel、日页阅读/编辑、贴纸库、最近时间|A51–52；F4 后同一事实源发布，真实日期/页ID、重启保留|
|F6 数据安全激活|整库迁移/只读来源、备份V3、旧写冻结、心愿链接、回归|A55；未过关不让真实用户写V8正式数据；开发隔离库可完成端到端验证|
|F7 用户验收|覆盖安装同bundle id、iPhone真实录屏、状态日志与持久化证据|A44–56及原43；先单机再双机，禁止把实验/网页当作已交付|
 
## 复现与观测
内部 debug 日志仅记录 sessionID/图片随机ID、phase、touch与displayAnchor/targetID、hover generation、释放结果、operationID、receipt pageID/revision、耗时与错误分类；不记录照片、贴纸内容、日记文字或上传个人数据。用一张多主体照片在今日空白/已有页、最近页、收藏、新建、取消区各测试；慢保存与磁盘错误用 fixture 注入。真机录屏与 DB 重启读取需来自实际构建。当前没有执行新代码、没有新真机结果。
 
## 两轮设计复核
产品复核：全局＋是正常入口；原图自动预览、长按不选模式；快存与精确放置两个连续路径；成功/失败/取消均可感知；查看/重启可找回；不增加主导航，不重做约会礼物。
技术复核：同一锚点贯穿可视/命中/落点；时序与回执分离；唯一操作、错误重试、草稿保护；读写/备份/迁移必须统一。当前存在 iOS 编译和实际触摸证据不足、V7/V8激活未完成等阻断，不能提前宣称修复。上述交互参数（约0.7s、1.05–1.08倍、4–6s等）为设计初值，待批准及真机调整。

## V8.3 补充评审
用户指出查看缺少真实落地页。R9/F5 扩展为 T2 日历同页手帐+记事、J0 完整只读页、回执路由；优先只读渲染、日期读模型、原记事时间投影，再做复杂编辑。A57–64 为新增阻断用例；原排查证据保留，未改业务代码。
