# 既有服务器隔离联调（首发，非生产）

用途：不新购 PostgreSQL、COS 或机器，使用现有服务器上独立 Docker 项目和私有 SQLite/本地衍生视频文件，验证真实微信身份、好友接收、做同款、撤回。此路径只用于隔离测试，不是生产托管方案。正式托管仍沿用 ops/README.md 的 PostgreSQL、私有对象存储与审核门禁。

## 安全顺序

1. 先执行正式分支的只读 preflight workflow。须确认 SSH 固定主机指纹、Docker 权限、空闲 CPU/内存与磁盘、计划端口未占用。配置项缺失时不猜测、不绕过密钥、不触发其他项目原有部署。
2. 只在授权的独立目录放入服务端制品，项目名固定为 moments-stage，本机端口仅绑定 127.0.0.1。不可使用既有容器、卷、域名虚拟主机或修改防火墙。首次拉取、镜像构建及运行需核实服务器资源余量。容器运行身份非 root，配置 CPU/内存/PID 上限，默认不自动重启。
3. 由管理员在独立的权限 0600 环境文件中注入随机 MOMENTS_KEY（32 字符以上）、对应微信 AppID/AppSecret。MOMENTS_TEST_OPENIDS 是最多 10 个明确批准的测试作者标识，绝不进入仓库、日志、客户端或聊天。发布默认关闭；未列入允许列表的登录和作者令牌均禁止。接收者持有效、已审核引用即可查看。
4. 在确认 8787 空闲后，指定环境文件和端口执行下列命令。安装目录、已有容器及卷均不可覆盖。

    export MOMENTS_STAGE_ENV=/absolute/private/moments-stage.env
    export MOMENTS_STAGE_PORT=8787
    docker compose -f ops/isolated/compose.yml config --quiet
    docker compose -f ops/isolated/compose.yml build api
    docker compose -f ops/isolated/compose.yml up -d api
    curl --fail --max-time 5 http://127.0.0.1:8787/health

   不要在公开日志中运行会展开 env 内容的 compose config；只用 --quiet。停用时使用同一项目配置 stop api，保留测试卷供核查。删除卷、修改现有服务或新增资源需要单独明确授权。
5. 公网联调另需独立 HTTPS 域名及微信 request/downloadFile 合法域名，不能把 fixture 暴露在公网。若既有 443 和代理已承担其他业务，禁止擅自改动；先决定独立域名/端口与验证路径。只接入已核权、获授权的测试素材。服务端限制最多 20 份未清理作品，磁盘可用空间小于 512 MiB 时拒绝新建；清理、撤回不受限制。启用发布后必须走人工审核，生产前另补自动内容安全审核、端侧监控与合规验收。
6. 客户端真实云配置始终使用 HTTPS、fixture:false。确认发布与回流后再触发新微信开发版上传。保持默认离线的开发版不受隔离环境变更影响。

本地验证：Node 24 / SQLite / FFmpeg HTTP 回归、真实登录交换为严格注入的测试替身。Docker 镜像构建、实际服务器连接、域名及真实微信授权待现场验证。不得把模拟登录列为真实微信通过。

## 首次独立 SSH 授权

在负责人自己的可信 Mac（已登录 GitHub CLI、已有可用服务器 SSH 密钥和经过确认的 known_hosts）执行：

    bash wechat/ops/setup-stage-ssh.sh HOST SSH_USER /path/to/existing/private-key

脚本先验证旧登录和已固定主机指纹，再生成新的本地 Moments 专用 Ed25519 密钥，向原账号追加该公钥并验证连接。仅将专用私钥和已有固定指纹通过 GitHub CLI 写入 Moments Actions Secrets，主机/用户名写入仓库 Variables。不覆盖旧密钥、不读取或复制 Lilt 的 GitHub Secrets、不运行部署。若原账号已有 Docker 权限，该 SSH key 仍拥有该账号的远程命令权限；restrict 禁止转发和 PTY，不代替独立的低权限账号或固定部署命令。此方式只作受控测试接入，生产前应改用独立部署角色。凭据不出现在仓库或聊天中。配置完成后重新触发 [stage:probe] 检查，待通过才执行隔离部署。

## 专用新机初始化（2026-12-17）

只读探测 Actions #50046165049 已确认新机 SSH 成功，2 核、3248 MiB 可用内存、52473 MiB 可用磁盘、8787 空闲，Docker 尚不可用。负责人授权专用新机隔离测试初始化。`[stage:bootstrap]` 仅允许指定主机、ubuntu 用户及已验证的 ED25519 指纹，使用 Ubuntu 24.04 发行版 apt 仓库安装 Docker/Compose；镜像在 Actions 构建并经固定指纹 SSH 传输，不依赖机器到 Docker Hub 的公网连通性。只进行无网络、无端口、无真实账号、无持久卷的容器健康检查，发布必须关闭。此检查不代表微信真实登录、远程媒体或分享通过。真实凭据、单独测试作者、HTTPS 与微信合法域名配置后才能启动联调。正式生产不在授权范围内。

`[stage:start]` 仅在对应初始化运行成功后，读取 `MOMENTS_STAGE_WX_SECRET`（真实小程序 AppSecret，负责人在 GitHub Settings → Actions Secrets 中配置），写入 root 专用配置并生成稳定随机签名密钥；启动只绑定回环的服务，作者允许列表为空且发布关闭。不返回或打印密钥。重复执行时只接受相同的未启用配置；不覆盖已完成身份与发布配置。公网代理及域名、真实测试作者授权、实际设备登录/分享均另行验证。当前运行镜像绑定到经初始化验证的 SHA，不因此自动部署其他业务版本。

`[stage:https]` 只允许 `stage-moments.eviehe.cn` 解析到专用 IP 后运行，检查闭合 API 的本机健康及 80/443 端口，使用 Ubuntu 官方仓库的 Caddy 与 Let's Encrypt 自动 TLS。初次只公开 `/health`，所有 `/v1/` 路径返回 404；不开放 8787、不启用发布、不记录私有引用或请求体。在已验证的专用配置上可以重试证书外部检查，不覆盖其他站点。需管理员确认腾讯云 80/443 入站规则及域名备案状态，之后另行开启已授权真实作者联调。

### 广州新机镜像交付慢时的受控备用路径

实测诊断 #50049780410：Docker 29.1.3 已安装，A 记录解析正确；Docker Hub 连接超时（4 秒），Node.js 官方站点 HTTP 200。原完整镜像 SSH 流式传输耗时未完成，使用 `[stage:native-prepare]` 只下载并校验官方 Node v24.24.0 压缩包与 Runner 获取的 SHA256 清单、从 Ubuntu 软件仓库安装 FFmpeg，以独立不可登录用户和私有网络运行合成素材服务端回归。不会启动应用监听。`[stage:activate]` 串行等待既有初始化结束；优先使用其成功验证过的 Docker 镜像，否则必须等备用运行时测试成功，才使用同一微信密钥闭合配置、独立 systemd 服务、只读系统、专用私有数据目录、内存/CPU/PID 限额启动回环 API，再执行 health-only HTTPS。两者不同时监听 8787。没有真实测试作者或发布权限，不开启作品接口。原生备用路径不是 GMV/生产方案，也不代表真机分享或真实微信登录通过。
