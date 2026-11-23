# 汽水壁纸 · 鸿蒙版

将 https://qishuibizhi.com/ 封装为 HarmonyOS Stage 模型应用，使用 ArkTS / ArkUI / ArkWeb。主体页面加载网站的移动版，保留网站已有的内容、搜索、账号和会员逻辑；导航、页面状态和下载文件导出由原生侧实现。

## 已实现

- 首页浏览，以及发现、收藏、工具、登录页面快捷入口。
- 原生顶部菜单与底部返回、首页、下载操作。
- 系统返回优先关闭下载页面、回退弹窗历史、关闭弹窗或回退网页历史；根页面连续两次返回退出。
- 加载进度、主页面网络及 HTTP 错误提示、重试和回到首页。
- 为网站的 `target="_blank"` / `window.open` 创建并绑定独立 ArkWeb 控制器，保留网站登录与下载窗口行为。
- 开启 JavaScript、DOM storage 和网页数据库，沿用网页 Cookie 与本地收藏逻辑。
- 接入 ArkWeb 下载委托：下载到应用沙箱，完成后显示在原生下载列表；通过系统文件选择器导出到用户选择的位置。
- 下载中的 `.part` 文件不出现在列表中；重启后重新扫描已完成下载。
- 提供启动图标、应用名称和启动背景；适用于手机、平板。

## 导入与运行

1. 在 DevEco Studio 选择 **Open**，打开本项目根目录，等待工程同步。
2. 本机路径已写入 `local.properties`；换电脑时由 IDE 重新配置 SDK 路径。该文件已被 Git 忽略，源码压缩包也不包含它。
3. 在 **File → Project Structure → Signing Configs** 中为 `default` 产品配置自动签名，按 IDE 要求登录开发者账号、选择证书与设备。首次签名会由 IDE 更新工程配置。
4. 启动鸿蒙模拟器或连接开启开发者模式的真机，选择 `entry` 点击 **Run**。
5. 在设备上核实下方验收项，尤其是登录和壁纸下载。

项目最低兼容、目标版本配置为 **HarmonyOS 5.0.0 / API 12**。编译 SDK 默认使用 DevEco Studio 自带版本。本次实际构建环境是 **HarmonyOS 26.0.1 Beta1 / Hvigor 6.26.20**；旧版 SDK 和设备运行兼容性尚未实测。

## 命令行构建（Windows）

需要 Node.js 和安装完整 SDK 的 DevEco Studio。默认安装目录为 `D:\Softwares\DevEco Studio`：

```powershell
node tools/build.mjs
```

安装目录不同时：

```powershell
$env:DEVECO_HOME = 'C:\Program Files\Huawei\DevEco Studio'
node tools/build.mjs
```

Release 构建：

```powershell
node tools/build.mjs --release
```

构建入口会设置本次进程的 Java、SDK 路径并调用 IDE 自带 Hvigor。首次运行可能需要下载 Hvigor 的工具依赖，并在用户目录写入构建缓存。源码没有额外第三方应用依赖。

默认未配置开发者证书，构建产物为：

```text
entry/build/default/outputs/default/entry-default-unsigned.hap
```

**未签名 HAP 不能直接当作真机可安装包使用。** 请在 DevEco Studio 配置签名后运行或重新打包。仓库不包含证书、私钥或设备签名信息。

## 下载行为与边界

网站使用服务端下载票据，再通过 Blob 或原图链接下载；下载权限和次数取决于网站账号及会员规则。应用保留这些规则，不直接访问或重写网站的私有接口。

应用已注册 ArkWeb 下载委托，但 Blob 链接能否在特定设备和 ArkWeb 版本下完整触发委托，需要实际测试。网站中的 `navigator.share({ files })` 系统分享能力未另做原生桥接。若网站选择了分享路径而设备不支持，请使用网站提供的下载或打开原文件入口。

文件先保存在应用私有目录，点击底栏“下载”，再点击文件旁的“保存”导出到系统文件位置。此版本没有实现直接写入相册或设置系统壁纸。卸载应用会删除尚未导出的沙箱文件；请先导出需要保留的内容。下载中断后的临时文件暂不提供恢复和清理界面。

## 验收清单

- 首页、发现、搜索、图片详情和收藏页面加载正常，手机和平板布局可用。
- 原生导航与系统手势返回正确，根页面双返回退出。
- 从网页打开登录新窗口，登录后返回原页面确认账号状态；不应手动拦截网站验证码或绕过登录。
- 分别测试普通 HTTPS 文件和 Blob 壁纸下载，下载完成后列表可见。
- 导出文件到系统文件目录，检查文件大小、内容、扩展名；取消选择器不会显示成功提示。
- 下载过程中打开列表不显示未完成文件；重启后已完成文件仍可导出。
- 断网、HTTP 错误和恢复网络后的重试；证书错误不会放行。

## 主要目录

```text
AppScope/                              应用信息与全局资源
entry/src/main/ets/entryability/        Stage 入口
entry/src/main/ets/pages/Index.ets      网页、导航、弹窗与下载列表
entry/src/main/ets/services/            下载路径、文件扫描与导出
entry/src/main/resources/              页面配置与启动资源
tools/build.mjs                        Windows 命令行构建入口
docs/VALIDATION.md                     本次验证结果与未验证项
```

当前仅申请 `ohos.permission.INTERNET`；导出使用系统文件选择器，不申请全盘存储权限。网页导航允许 HTTPS 与 HTTPS Blob，禁止明文 HTTP、任意自定义协议和网页文件访问；未注入可访问本地文件的 JavaScript 桥。应用仍依赖网站在线服务，账号、付费、隐私和内容规则以网站公示为准。
