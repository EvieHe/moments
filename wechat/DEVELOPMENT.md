# Moments · 微信原生内部体验

本目录是独立小程序项目。正式分支 feat/wechat-moments-v1。不要将整个仓库作为小程序根目录。禁止上传未核权的内部评审资源。

## 本地体验

解压内部体验包，微信开发者工具导入含 project.config.json 的 wechat 文件夹，选用隔离测试 AppID，按实际情况配置隐私声明与相册相关权限。基础库选近期稳定版 3.x。编译入口 pages/studio，客户端无需 npm 构建或后端。不要通过关闭线上域名校验、替换现网版本或上传真实私人照片进行验证。

先点圣诞第一款选图，横滑第二款，按上中下选择三张。切回核对状态。左下进入微调，双指缩放、单指取景、替换或换位。右下高清保存。点左上角可查看撤销、暂停、寄语、好友预览。内部样片未填位置仍会显示示例，导出前核对数量。

## 仓库复现

仓库只保留原生实现、离线编译器和内部素材摘要。摄影、模型、字体与转换后的资源仅在内部体验包提供，勿公开推送。将体验包的 client/art、client/part* 及 licenses.txt 放回同一路径，或在 wechat 下用 Node 24 与 npm install 安装开发测试工具后运行下列指令。第一个参数为已批准的私有 V3.3 文件。第二个参数取 integration/ios-v1 下 moments-personal/App/SystemMotionAssets/motion-v1-frost-crystal-tree-v1.msp，blob 44746ced93d55248cd525a36b96b2878e36b847d。

    node tools/assets.cjs /path/Moments-V3.3.html /path/frost.msp
    npm test

不执行原型脚本。固定文字由原字体离线绘制，背景按原构图烘焙。不同系统字体会影响日文回退字形。只用非私人测试素材。Node Canvas 与微信客户端需要分别验收。

动效验收可在宠物时钟点选单个贴纸，选“光效”冰晶树并确认。动态预览需要加载四个特效分包，AI 抠图需加载四个模型分包。首次测试请检查异步 require、原生推理模型算子和 WebP 透明图集是否在当前基础库可用。实况入口单独测试，普通短视频请走相册。保存 GIF 需在系统面板手动确认，视频要求支持 WebGL MediaRecorder。
