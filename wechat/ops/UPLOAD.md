# 微信开发版 · 内部验收

正式分支 feat/wechat-moments-v1，工作流 .github/workflows/wechat-studio-dev.yml。只执行 miniprogram-ci 的开发版上传，机器人 1。不会将版本设为体验版、自动提审、发布、部署服务器或购买资源。默认客户端仍为本地模式。

### 已有完整内部资源的工作区

保持 wechat/client/art、client/part*、licenses.txt 与当前 assets-lock.json 一致。不要把评审资源、模型、上传密钥或明文压缩包提交到公开仓库。使用 Node 24 和已登录、有本仓库读写权限的 GitHub CLI。从 wechat 目录执行：

    node ops/send.cjs --start

--start 针对远端正式分支已推送的版本创建仅含 request.json 的上传请求提交，等待一次性接收公钥、交付资源、等候 CI 结果。不会把本机未推送的业务修改一并上传。如业务提交已主动包含 [wx:upload] 标记，可直接运行 node ops/send.cjs 加该提交的完整 SHA，不要再发一次请求。普通业务推送不自动覆盖开发版。上传回执提交只更新 wechat/ops/receipt.json，工作流会忽略。后续本地提交前先快进到最新分支头。

### 开发 Agent

1. 先确认用户批准本次开发版上传，检查完整资源与远端锁文件。运行 node ops/check.cjs。仓库公开，禁止在 Git、日志、Actions 制品中放置内部素材明文。上传只面向既有 AppID，不把密钥发到对话或新建其他小程序。
2. 选择已标记的准确提交，查找对应 workflow run。Actions 通过一日有效的 wx-recipient- 前缀 artifact 名称提供本次 X25519 公钥，私钥仅留在临时 runner。发送端用 node ops/transfer.cjs seal PUBLIC_KEY 临时文件名 生成带锁文件绑定的 AES-256-GCM 密文。仅传输经过逐项验证的内部文件，不含工作区其他文件。该传输不使用微信私钥。
3. 没有本机 gh 时，可经 GitHub 连接器写入密文 git blobs，按顺序登记到 receipt.json，字段见 send.cjs。只允许变更回执文件，核对任务号、尝试号、SHA 和密文摘要。不能复用历史密文，遇到超时或失败时重新请求。分支已前进时终止旧交付。GitHub 的未引用密文对象可能保留，runner 销毁后无历史解密密钥。
4. 仅最后一步读取现有 WECHAT_UPLOAD_PRIVATE_KEY，按项目配置临时注入既有 AppID，上传目录只含客户端。核对 WECHAT_DEV_UPLOAD_SUCCESS、实际版本号与上传提交。运行成功仅证明开发版上传成功。微信后台另行核实体验设置、体验者权限和真机运行。

### 2026-12-17 体验版 0.2.6 真机反馈整改
- A36 对应 m4.webp。录屏显示首页能动，但选材列表大面积空白，换款失败。全量静态绘制资源改为 PNG/JPEG，60 帧序列保持原尺寸及无损 PNG；主包保留首款、壁纸和选择缩略图，模板原图分包按需解密交付并由客户端落地文件。素材缓存按 Canvas 实例隔离。
- 控制条采用固定宽度原生 view 与明确的弹性中心区域。选材移除对 SDKVersion 字段的强依赖，兼容每批最多 9 个，连续追加到 30。隐私/取消/权限/参数/后台声明分别识别；后台隐私指引须由管理员确认。无效分包切换回上一款。
- 本地通过 23 项测试，覆盖全 13 款真实素材绘制、动画、导入、PNG/GIF 和错误注入。尚需真机验证全部类别、微信相册隐私接口和原生视频导出。以上变更不启用在线服务。
