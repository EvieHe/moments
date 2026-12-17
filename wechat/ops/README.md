# 内部联调与部署边界

默认 client/config.js 不连接任何网络服务。线上权限、主体类目、素材许可、隐私声明、审核机制、域名和云配置未核实。没有允许生产的开关。只允许隔离测试。远程动作需要另行授权。

## 本地

从 wechat 目录使用 Node 24 和带 libx264 的 FFmpeg 7（含 ffprobe）。开发工具预览创作端无需运行服务。运行 npm start 只会监听 127.0.0.1:8787，使用 private/ 下 SQLite 与私有文件。默认临时签名密钥重启会变化，持续联调可在本机环境变量 MOMENTS_KEY 注入随机密钥，不写入代码。测试用户仅为本机 fixture，不能当作身份验证。不要将本地模式暴露到公网，不接入真实个人素材。

在隔离的本机开发工具副本把 client/config.js 设为 module.exports={api:'http://127.0.0.1:8787',fixture:true}，仅在该工具允许本机请求的配置下使用。手机 localhost 无法访问电脑服务器。推荐先执行 node --test tests/loopback.test.cjs，实际测试 wx 网络适配层到本机服务、审核、查看、撤回，wx 请求和文件入口由 Node 模拟。

1. 用自有测试素材填完整张，右上分享，读完持链接可见与授权说明，选发布。服务端只接收客户端生成的静音合成 H.264 MP4 和寄语，尺寸 720×1280，≤12 MiB、1–10 秒、10–300 帧。微信设备录制不支持时不应伪造成功。生成后状态为待审。
2. 在受控审核终端，使用与服务相同的数据目录和配置，运行 node server/review.cjs list，然后 node server/review.cjs inspect ID。全部看完独立私有审阅副本，检查寄语、素材许可及所有画面。用实际 ID 和屏幕上对应的摘要运行 node server/review.cjs approve ID DIGEST 或 reject ID DIGEST。审批摘要覆盖实际视频、模板编号和寄语。严格禁止批量自动通过。审阅临时副本会在审核完成、撤回或到期清理。不要把控制台输出记录在集中日志。
3. 通过后从原作右上角或已发布作品记录转发。可使用测试工具的编译参数 v=1&t=模板数字&r=受控引用 验证接收模式。查看引用本身是访问凭据，不写入问题截图或日志。验证两个入口均能返回来件。撤回后重新打开应不可用；已播放缓存、下载件和屏幕录制不可追回。
4. 还原默认 config.js 后再打包。默认不启用埋点。第一版单实例无公网滥用防护，生产前补齐托管审批、内容安全自动审核与人工复核、投诉下架、持续配额监控、限流和安全评审。

## 腾讯云隔离测试环境

- 首先只读盘点地域、机型、TAT 在线状态、端口、证书和既有进程、内存余量、备份与恢复方式。优先独立机器、数据库、服务账号、KMS 密钥和私有 COS 桶。禁止使用开发者主账号长期密钥。确认网络域名和小程序权限后才使用真实微信身份。
- Node 24、FFmpeg 7、ffprobe、OpenSSL、curl、flock 为宿主依赖。为隔离环境单独锁定并审计 pg 8.x、cos-nodejs-sdk-v5 2.x，安装在 /srv/moments-stage/node_modules。当前环境无这些远端 SDK 的连接验证。数据库连接启用证书验证，COS 权限限制到一个隔离桶的 derivatives/ 前缀。配置对象生命周期兜底，确保未提交数据库的孤儿对象也能清除。禁止公开读、匿名写和缓存私有响应。
- 参考 stage.env.example，由密钥管理工具在 /etc/moments/stage.env 注入环境变量，权限 0600。MOMENTS_MODE=staging 强制使用 PostgreSQL、COS 及微信登录。MOMENTS_ALLOW_TEST_PUBLISH 默认为 no。仅在授权的内部测试开启 yes。服务只绑定回环。Nginx TLS 主机中引用 stage.nginx.conf，限制测试来源；禁止反向代理、WAF 或错误采集记录播放路径、请求体和凭据。低流量先经鉴权网关，不将公开直链发给好友。当前 GET 读取整个私有对象，压测前不要开放外部流量。视频转码需专用隔离执行账户、资源硬上限、受限网络出口和更新后的 FFmpeg。
- 客户端在审核后的测试构建中设置专用 https 域名和 fixture:false。微信设置合法 request、downloadFile 域名，检查绑定 AppID、隐私保护声明和运行基础库。微信上传密钥独立保管，仅预览或上传测试版。未经批准不提审、不开放外部用户托管。
- GitHub Actions 示例仅在 wechat/ops 内，不会自动触发。将来经授权放入仓库工作流时先锁定 Actions 到审查过的固定 SHA。受保护分支构建执行 bash ops/build-stage.sh COMMIT，产物只含 server 和 package.json。通过受保护环境独立签名，可信传输到 /srv/moments-stage/incoming/ 下 COMMIT.tgz 和 COMMIT.sig。签名算法与 openssl dgst -sha256 -verify 对应。部署脚本及公钥由管理员审核、固定安装，应用用户不可写。不要从待部署制品执行部署脚本。
- 验证 GitHub OIDC 到 CAM 短期身份、限制仓库及环境后，使用 tccli 和 jq 调用 bash ops/dispatch-stage.sh COMMIT。预建的固定 TAT 命令只接收经校验的 40 位 sha 参数，执行管理员安装的 switch-stage.sh；不允许从外部传入 shell 文本。切换前核签名，单实例互斥，重启后健康探测，失败自动恢复上一软链接。回滚也可重发已保留的历史签名制品。部署前备份数据库，先兼容新增字段，回滚不执行破坏性迁移。TAT 状态枚举、授权、上传、签名、实际切流及回滚均待云端演练。
- 每月 300 元只作预算参考。node ops/budget.cjs 传入本月累计分类费用数字，50% 提醒、80% 起非零退出、100% 提示暂停新增付费任务。未接真实账单或自动停服。测试阶段不调用云抠图。监控审核积压、失败率、撤回后访问、成本和磁盘，任何超限不应中断删除和撤回。
