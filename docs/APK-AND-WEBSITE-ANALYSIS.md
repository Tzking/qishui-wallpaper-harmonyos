# APK 与官网账号、下载链路研究（2.2.3）

研究日期：2026-11-25。仅使用用户提供的 APK、公开前端代码及正常浏览器交互；本轮使用 Node.js / Java，没有使用 Python。工具、缓存和反编译产物在 E 盘研究目录，未纳入源码交付。

## APK 能够确认的事实

样本包名 `com.ruoshui.qs`，versionName `1.5.9`，versionCode `15900`，文件大小 13,259,191 字节。SHA256：

```
3bac51d0cb44676104d6ae0d47d8bf65763e49f7cfde38820e881aa01298dd49
```

Manifest 的 Application / ComponentFactory 分别为 `s.h.e.l.l.S` / `s.h.e.l.l.A`；存在 `assets/ijiami.ajm` 及 `libexec.so`。JADX 1.5.3 导出伴随 5024 个错误。进一步用 Node 直接解析 DEX class_data / code_item，确认 RegisterLoginActivity 部分业务方法实际指令为 return-void 加零填充，debug_info_off 超出 DEX 长度。无法把这些空体当成真实登录逻辑。

可恢复模型包括：

- 账户：token、userId、phoneNum、昵称、头像、vipType、vipExpireTime。
- 图片：id、thumbUrl、largeUrl、width、height、fileSize、md5 及来源/版权信息。
- DownloadImageInfo：本地下载记录和目录信息。
- 下载权益文案：每月免费额度、额度耗尽、会员和批量下载限制。

原始字符串表中有 `/user/api/v1/login`、`/user/api/v1/sendSmsCode`、`/image/function/v1/checkPermission`、`/image/interact/v1/download`、`/image/feed/v2/stream` 等候选路径，以及 `https://api.miaocy.cn`。因为调用链被剥离，不能确认各路径实际 host、HTTP 方法、公共参数、认证头、密码处理、签名及先后顺序。两次无凭据只读 GET 返回 HTTP200 / result_code 5000“网络错误”，不能证明接口可直接接入。

`downloadUrl` 所在实体还包含 versionCode、packageName、forceUpgrade，属于应用更新，不是壁纸原图响应。APK 数字图片 id 不能从网站缩略图猜测；APK token 也不能当作网站 Cookie。

本次没有声称完整还原 Android 原生协议，没有复制 APK 密钥、客户端身份或签名常量，也未把 APK 或第三方反编译代码写入 Git。后续若要改成 Android 后端的完全原生账户，需要补齐正常客户端请求证据或正式接入文档。

## 官网当前链路的公开证据

正常浏览器访问 [官网](https://qishuibizhi.com/) 与 [登录页](https://qishuibizhi.com/account/login?tab=1)，公开业务脚本显示：

- 登录逻辑为 `/api/account/login`，字段 phoneNum、password、可选 smsCode；需要安全验证码时，由官网表单调用 `/api/account/send-sms-code`，scene 为 login。没有实际提交手机号、密码、验证码或注册请求。
- 这些逻辑请求通过官网 `/security/crypto-v1.wasm`、`/api/security/session`、`/api/security/request` 包装。不能认为普通 `fetch('/api/account/login')` 或 `fetch(downloadTicket)` 与官网按钮等价。
- 官网下载先由 downloadTicket 获取许可结果，再下载返回的 HTTPS 资源，CDN fetch 使用 credentials omit、no-referrer。票据过期时才由官网走 `/api/media/renew`。
- 桌面可以首次点击后直接生成 blob、a.download；移动布局先准备文件，再出现保存/下载文件选项。文件按钮复用已许可的 Blob。支持分享时也可能优先走 navigator.share。

公开脚本来源包括：

- [下载代码](https://qishuibizhi.com/_next/static/chunks/1l3ztr5k8d3a5.js)
- [业务请求封装](https://qishuibizhi.com/_next/static/chunks/1ess1xdle42jr.js)
- [响应式账号入口](https://qishuibizhi.com/_next/static/chunks/2smt-r6ln9c_4.js)

公开 chunk 名可能随站点部署变化；研究只解码公开字符串，不读取 React 私有状态、浏览器存储、Cookie 或表单内容。

全新桌面 Edge 未登录状态下，正常点击一张公开图片的“下载壁纸”一次，观察到 security/request HTTP200、CDN GET HTTP200、scheme 为 blob 的浏览器 download 事件，并成功保存文件。日志只记录请求方法、路径和状态，没有票据、安全封装、Cookie 或认证头。

[官方 Web 下载指南](https://raw.githubusercontent.com/openharmony/docs/master/zh-cn/application-dev/web/web-download.md) 提供 data: URL 的委托下载例子；本机 SDK 的 WebDownloadDelegate / WebDownloadItem.start 声明没有明确承诺或排除 Blob。桌面 Chrome/Edge 成功不能替代目标 ArkWeb 的 Blob 委托测试。

## 本版采用的修复

[SiteAccount](../entry/src/main/ets/services/SiteAccount.ets) 修复手机响应式账号识别：412px 官网关闭菜单时，桌面账号链接是 display:none；移动账号副本只在菜单打开时存在。旧脚本会稳定返回 unknown，新脚本只在可见 header、可见菜单开关和精确直系账号节点结构同时成立时接受响应式副本，仍核对官方 href、昵称/aria-label，拒绝隐藏祖先和矛盾证据。实际浏览器复验 412px 关闭/打开/再次关闭菜单与 1024px 关闭菜单均正确识别 guest。没有真实账户 signedIn 实测。

[Home](../entry/src/main/ets/components/Home.ets) 保存登录导航意图；[WebPortal](../entry/src/main/ets/components/WebPortal.ets) 在网站服务可见期间有限观察账号 DOM，并接入同文档历史事件，拒绝悬挂的新弹窗请求。登录、验证码和权限仍由官网正常交互处理。

[OriginalSource](../entry/src/main/ets/services/OriginalSource.ets) 不再将 WebView 图片解码完成作为启动原生请求的条件。必须匹配当前图片、存在明确 full-image URL 和有效站点尺寸；若已解码，仍校验自然尺寸。加载下一张时优先使用新 src，避免上一张残留 currentSrc。没有拼接或删除 CDN 参数来推导原图。

官网回退流程每次最多点击一次首次下载动作，后续只检查文件选项，避免轮询反复请求下载。请求提交不视为文件完成；完成仍以实际下载服务/委托落盘为准。没有裸调受安全封装保护的 API。

## 仍需设备确认

本轮完成源码分析、公开网页复现、服务回归和 HAP 编译。真实账户登录/验证码、退出与重启会话、ArkWeb Blob 委托落盘、沙箱下载与系统导出，以及最终导航/角标布局仍需同签名安装测试。若官网返回权限、验证码或额度错误，应以官网反馈处理，不能从 HTTP200 或原图预览成功推断已获下载许可。
