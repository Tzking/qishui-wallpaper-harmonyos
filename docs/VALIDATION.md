# 验证记录

日期：2026-11-23（Asia/Hong_Kong）。

## 构建结果

执行 `node tools/build.mjs`，Hvigor 返回 `BUILD SUCCESSFUL`，共 33 个任务（19 个执行、14 个增量命中）。ArkTS 编译、资源编译、HAP 打包和包结构检查通过。

- DevEco Studio 内置 Node.js：24.14.1。
- Hvigor / hvigor-ohos-plugin：6.26.20。
- 编译 SDK：HarmonyOS 26.0.1 Beta1（26.0.1.120）。
- 最低兼容 / targetSdkVersion：HarmonyOS 5.0.0 / API 12。
- 应用包名：`com.qishui.wallpaper`。
- 产物：`entry/build/default/outputs/default/entry-default-unsigned.hap`。
- 无开发者签名配置，Hvigor 有 `No signingConfig found for product default` 警告；产物为未签名 HAP。
- ArkTS 没有编译错误；SDK 报告部分可能抛异常 API 的静态提示。下载开始、完成整理、列表读取和文件导出入口已有错误处理，其他 Web 控制器操作仍需设备运行验证。

## 网站核实

通过 HTTP GET 和网站公开 JavaScript 静态代码检查：

- 首页 `/`、发现 `/discover`、工具 `/tools`、收藏 `/favorites`、登录 `/account/login?tab=1` 可访问。
- 网站为 Next.js 动态页面，已有移动端 viewport、响应式断点与抽屉导航。
- 登录入口存在 `target="_blank"`；下载有预开 `about:blank` 窗口后切换原图地址的路径，因此应用绑定真正的弹窗控制器。
- 下载有获取站点票据后 fetch → Blob → object URL → 下载链接的路径，也有原图链接和 Web Share 路径。
- 网站账号与安全接口依赖同源 Cookie、WebAssembly；应用沿用网页逻辑，没有模拟登录或调用写接口。

静态证据：

- https://qishuibizhi.com/
- https://qishuibizhi.com/_next/static/chunks/1l3ztr5k8d3a5.js
- https://qishuibizhi.com/_next/static/chunks/1ess1xdle42jr.js
- https://qishuibizhi.com/_next/static/chunks/273d744-yax91.css

这些构建哈希资源地址可能随着网站发布发生变化。

## 源码检查

已检查返回顺序、Web 弹窗创建和控制器绑定、主框架错误过滤、下载到 `.part` 后改名、下载列表排除临时文件、系统文件选择器导出及文件句柄关闭。另由独立只读审查代理复核，没有发现可确认的必须修复缺陷。

## 运行验证边界

`hdc list targets` 返回 `[Empty]`，当前没有已连接真机或模拟器。因此未安装或启动应用，没有取得真实应用截图，以下项目均未宣称验证成功：

- 网站实际页面在 ArkWeb 内的视觉效果和移动端手势。
- 验证码、账号登录、Cookie 与登录窗口关闭后的状态同步。
- 各 ArkWeb 版本上的 Blob 下载、票据原图回退及 Web Share 行为。
- 文件选择器授权后的真实文件复制、取消和失败分支。
- 不同设备的系统栏、安全区、后台恢复与错误重试。

下一步是在 DevEco Studio 配置签名并连接设备，按 README 中的验收清单进行实机检查。
