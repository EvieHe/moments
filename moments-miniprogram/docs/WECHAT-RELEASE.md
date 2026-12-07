# 微信开发版与体验版交付

## 自动上传

- AppID: wxdbc1520a7b38c640；项目目录 moments-miniprogram/；仅 feat/moments-miniprogram 分支。
- GitHub Actions: WeChat development upload。相关源码/测试/配置/上传脚本变更且提交信息包含 [wx:upload] 时上传；普通变更仅 portable gate，文档不触发上传。分支存在后可在 GitHub 支持该工作流手动触发的情况下使用 workflow_dispatch。
- 上传前执行语法检查、所有 tests/*.test.js 与 JSON 检查，通过后安装 miniprogram-ci@2.1.31，使用微信官方编译上传能力。上传版本 0.1.<run number>，描述带提交 SHA 和 attempt，机器人 1。
- Secret 名 WECHAT_UPLOAD_PRIVATE_KEY：仅上传步骤注入。禁止提交、输出或作为构建产物保留私钥；临时目录权限及清理。AppSecret 不需要。仅复制工程配置与 miniprogram 目录作为上传包。不要将真实用户素材或测试私密数据放进包。
- 微信代码上传的 IP 白名单必须允许 runner 的出口 IP。优先使用可固定 IP 的受控 runner；GitHub hosted runner IP 动态，关闭白名单会降低安全性，应由管理员权衡后自行设置。不要将私钥发给 Agent。
- 成功标志：CI 实际日志出现 WECHAT_DEV_UPLOAD_SUCCESS，且公众平台版本管理能看到对应版本。上传成功不等于真机验收、设置体验版、提交审核或正式发布成功。

## 管理员操作

登录 mp.weixin.qq.com -> 管理 -> 版本管理 -> 开发版本，找到对应机器人上传版本，选择为体验版；在成员管理配置体验成员，微信扫描体验二维码。无需电脑连接手机或保持电脑开机。是否可用以账户后台权限及备案审核状态为准。

## 质量边界

当前属于工程测试版本，主体分割真实推理、平台 touch/canvas、分享、合规及完整功能尚未验收，不得作为正式版提审发布。自动上传仅开发版，不自动提审、不自动上线、不调用 AppSecret。微信开发版的上传和完整验收分开记录。

参考：https://developers.weixin.qq.com/miniprogram/dev/devtools/ci.html
https://github.com/wechat-miniprogram/miniprogram-ci-dist
