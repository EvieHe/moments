# J1-A · SQLite 数据层与事务基础（V8.1）
状态：已实现基础仓储，尚未切换正式 UI/写入路径。J0 真机 gate 未验证；不在当前版本自动执行历史转换。
## 本次实现
- JournalPersistence.swift：结构化日页/照片/贴纸/文本/位置/旋转/缩放，owner+day 唯一，固定公历日期；页文档和资产引用、收藏、草稿、操作回执独立表，旧 memory 不重写。自动摆放复用 J0 JournalAutoPlacement，精准落点校验 pageID+revision。快存、收藏和首次记录积分用同一 BEGIN IMMEDIATE；operationID 重放返回旧回执，异意图拒绝。撤销只删除仍与原插入相同的元素，保留积分和收藏，防误覆盖；保护未完成草稿。草稿单会话/CAS、提交事务、可选心愿关联，失败保留草稿。删除收藏仅归档，不删被引用媒体。外键保护。
- JournalMediaStore.swift：内容寻址 SHA256，独立 JournalMedia 目录，PNG alpha/JPEG MIME、像素/大小约束、验证与原子文件写；暂不 GC，失败孤儿不会删除仍引用的文件。物理媒体 key 采用 kind+SHA256（与设计稿 UUID 不同），每个画布元素独立 UUID；本地贴纸收藏以 owner+asset key 去重。后续交换层另建逻辑 stickerID/来源身份。
- SQLiteNotebookDatabase.withJournalRepository：借用现有连接，适配 point_event、wish，同事务调用已有 saveWish；没有嵌套事务；仅显式调用，不在启动或正式 V7 UI 使用。MomentWish 新增可选 fulfilledJournalPageID，兼容旧 JSON。撤销完成状态清理两个引用。
- 旧记录索引：从真实 memory 的 id/author/event_day/revision/payload 原样重建、分作者/日查询，不猜旧日期、不改原表。它不是完整迁移：原图仍在旧目录，尚未转成可编辑图层，缺图/超长页策略和冻结旧写入口待下一阶段。
## 验证
Linux Swift 6.2.1 实际编译执行 41 项文件 SQLite 测试，包含失败注入、重复操作、owner隔离、外键、关闭重开、旧数据不变等。媒体验证和心愿 SQL 在 portable fixture 使用注入的 fixture adapter，不声称已验证 Apple ImageIO/CryptoKit 或正式 SQLiteNotebookDatabase 连接；新增 JournalPersistenceIntegrationTests 等待 Xcode 运行。测试使用与仓库同样的 JournalAutoPlacement 算法。本地编译的 persistence/main.swift blob SHA 已逐字节核对。复跑 bash Spikes/JournalPersistence/verify.sh。
## 尚未完成/禁止开启
真实 iOS 编译与 J0 真机触摸；完整 legacy→可编辑图层及媒体复制/校验/回滚；V3 备份与旧版保护；生产媒体 actor/延迟GC、来源 provenance（当前 importedCopy 仅为模型字段，不是可信导入边界）、收件文档和贴纸协议、完整元素样式、原生画布和正式入口。不得在旧数据仍可编辑/备份未升级时让快存写入用户正式 DB。J1-A 是 J1 部分交付，不宣称整个 J1 或43项原生验收通过。
