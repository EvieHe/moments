# J1-B · 历史记录迁移（staging）
基线 J1-A 2e99576；J0 真机 gate 仍未通过。此轮仅提供显式 staging API，不在生产启动、V7 UI、用户正常记录路径执行。

## 实现
- JournalLegacyPlanner：基于数据库原始 event_day 和 owner 分组，按 createdAt/ID 排序；文字、照片顺序、心情（取最后非空）、原始 ID/来源 payload 保留。每个旧记录链接到独立元素；缺失/不合规图片明确占位并记录原照片序号。布局固定360宽、向下480单位扩展，最多2880/200层。超过容量整日保留完整只读来源，不截断文字、不静默丢图。TA 历史及未来日期保存只读来源，不创建本人编辑页。
- JournalLegacyMigration：通过真实旧 MemoryEntry payload 解析，旧媒体文件安全检查，ImageIO 归一方向并生成最大2048边长 JPEG 副本；旧照片文件原样保留。磁盘/写入失败直接抛出，不假报缺图。原作者历史时区未存储：原 event_day 不重新计算，originZone 暂用迁移时本机时区（仅占位，不代表原历史地点）。
- JournalRepository：journal_migration(owner,day) 保存原始记录和迁移回执，原始来源在写事务内再次核对；页面、媒体引用、迁移回执同事务提交。重复迁移返回原回执；旧源变化、已有页面/草稿冲突则拒绝覆盖。迁移无积分/心愿状态变动。旧心愿的 fulfilledMemoryID 可用回执链接定位新日页及图层，正式路由尚未切换。
- 只读降级是数据表示，完整只读阅读 UI 尚未开发；未来正式启用前必须实现。保留缺图/原媒体引用，旧记录原始文字、时间、心情仍存在 source 中；原画布只有估算文字高度，原生渲染要验证不裁切。

## 验证
本地 Linux Swift 实际编译 JournalLegacyPlanner（依赖为从 J1-A 复制的纯模型定义和 size 函数 fixture），19/19 隔离测试通过，仓库 planner blob 5ddc28c5a58d8e8b30d6f1db0f5fc7925e02d959 与本地一致。验证顺序/内容/照片比例/去重/占位/作者/日期/容量/确定性/原始来源等。新增实际仓库 SQLite 测试场景及 JournalLegacyMigrationTests（Apple ImageIO 与真实数据库连接）；尚未执行。CI 46396974098 无 runner、无 steps，未编译 iOS。更新 portable verify.sh 以包含新 planner，避免新类型依赖使原有测试命令缺文件。

## 禁止生产启用
尚需完整数据库/媒体备份与恢复 V3、迁移前快照及旧写入口冻结、跨日/跨作者整库枚举及最终一致性校验、原生渲染/只读详情与心愿跳转、J0 真机、真实媒体和故障注入测试。staging 不能作为备份或正式迁移成功证明；旧编辑仍是事实源。未实现的冻结/激活不应提前接入正式＋。
