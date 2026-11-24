# 汽水壁纸 · HarmonyOS 2.0.1

基于 https://qishuibizhi.com/ 的 HarmonyOS Stage 应用，使用 ArkTS / ArkUI / ArkWeb。第二版将发现、瀑布流卡片、详情、本地收藏、下载管理和个性化设置放在 HAP 内由 ArkUI 实现；网站服务负责内容来源、账号与原图授权。

## 2.0.1 修订

- 应用与启动图标改为官网 `https://qishuibizhi.com/logo.png` 的红底白色汽水杯原图，保留原有资源引用。
- 原生页面全屏绘制，系统栏透明，并依据状态栏、挖孔和手势区动态避让；深色背景延伸至底部手势区。
- 底部导航改为居中悬浮胶囊，圆角、背景模糊和轻阴影；跟随主题与强调色，内容留出操作空间；键盘显示时收起导航。
- 壁纸采用 LazyForEach 懒加载、最多 3 个并发任务、受限缩略解码、8MB 压缩图片内存缓存。离屏取消请求并释放 PixelMap，加载失败显示原因并支持重试。
- 详情与“保存预览”共用公开图片加载链路；保存预览的长边最多 1024 像素。没有给 CDN 请求添加站点 Referer 或会话凭据。
- 修复切换导航时标题/数量和详情收藏图标可能保留旧显示的问题。

## 第二版功能

| 功能 | 实现方式 |
| --- | --- |
| 发现页 | 原生手机壁纸、电脑壁纸、头像频道，WaterFlow 瀑布流、分页、已载入内容搜索 |
| 详情 | 原生图片预览、站点标注尺寸、收藏、保存预览、获取原图入口 |
| 本地收藏 | 原生 Preferences 持久化，无需登录；搜索与横竖屏筛选 |
| 下载管理 | 原生沙箱文件列表、图片预览、系统文件选择器导出 |
| 个性化 | 六种预设强调色、自定义 `#RRGGBB`、跟随系统/浅色/深色、1–3 列、紧凑模式 |
| 鸿蒙交互 | 系统字体与 SymbolGlyph、底部导航、原生按钮和输入框、安全区、系统栏颜色、平板列数适配 |
| 网站服务 | 同一 ArkWeb 会话内完成账号、云收藏、工具及网站原图授权 |

强调色用于选中态、按钮、进度和光标；有色按钮根据颜色亮度选择黑色或白色文字。主题、强调色、列数、紧凑模式和本地收藏在重启后恢复。默认主题为跟随系统；平板宽度下至少显示三列。

“保存预览”下载公开缩略图，并转换为 JPEG，文件名带“预览”。它与网站提供的授权原图分开。原图下载仍遵循网站账号、会员、额度和授权规则。

## 数据接入方式与边界

网站是带安全会话的动态页面。应用保留一个始终挂载的 ArkWeb 作为内容会话，在原生页面后方运行，通过公开 DOM 读取卡片标题、图片、类别和分辨率；频道切换、分页使用网站的公开按钮与正常滚动。应用没有重建网站私有接口或下载票据协议。原生页面的收藏、设置、预览下载和文件管理由 HAP 自己处理。

网站卡片目前没有可公开复用的独立详情链接。点击“获取原图”时，应用在同一会话中找到对应卡片并打开网站详情。如果该卡片已不在当前网页列表中，例如旧收藏或重启后的缓存，应用会打开真实来源页并提示用户在网站中选择壁纸。此版本没有实现跨会话精确恢复所有原图详情。

搜索只过滤已载入的当前频道或本地收藏。缓存保留最近 500 条壁纸元数据，未承诺远程图片可以完整离线查看。本地收藏和网站云收藏各自独立，不自动同步。网站页面结构变更后可能需要更新 `SiteCatalog.ets` 的公开 DOM 选择器。

原图下载接入 ArkWeb 下载委托，保留真实登录子窗口，完成后在原生下载页查看和导出。Blob 下载、登录验证码、Web Share 分支仍需在目标设备上验证。没有实现直接写入相册或设置系统壁纸。未导出的沙箱文件会随卸载而删除。

## 导入与运行

1. 在 DevEco Studio 选择 **Open**，打开本项目根目录并同步。
2. 由 IDE 配置本机 SDK 路径。`local.properties` 已被 Git 忽略，不包含在源码压缩包中。
3. 在 **File → Project Structure → Signing Configs** 为 `default` 配置开发者签名。升级第一版时应使用第一版相同的签名身份，保持包名 `com.qishui.wallpaper`。
4. 连接开启开发者模式的鸿蒙手机或启动模拟器，选择 `entry` 点击 **Run**。
5. 按 `docs/VALIDATION.md` 中的设备验收清单测试。

最低兼容与目标配置为 **HarmonyOS 5.0.0 / API 12**。本次编译环境是 **HarmonyOS 26.0.1 Beta1 / Hvigor 6.26.20**。旧版 SDK、不同设备上的运行兼容性尚未全面实测。

**本次交付的 2.0.1 HAP 未签名，签名与安装由用户完成。** 已通过无线调试连接设备 `<test-device>`，确认设备上已有用户安装的 2.0.0，并观察到旧版深色界面的白色手势区。没有安装、卸载或清除设备数据；2.0.1 的图片显示、浮动导航和沉浸效果仍待用户签装后验收。工程不包含开发者证书、私钥或设备签名信息。

## 构建与测试（Windows）

安装完整 SDK 的 DevEco Studio，默认目录为 `D:\Softwares\DevEco Studio`：

```powershell
node tools/build.mjs
node --test tools/test-services.mjs tools/test-wallpaper-data-source.mjs tools/test-public-images.mjs
```

测试需要 Node.js 24，使用内置 TypeScript 类型擦除，无额外测试依赖。测试检查真实持久化、瀑布流数据源及图片服务的读写、中文/emoji、分块、失败恢复、分页通知、限流、取消、格式与大小限制等行为，不替代鸿蒙设备验证。

安装目录不同时：

```powershell
$env:DEVECO_HOME = 'C:\Program Files\Huawei\DevEco Studio'
node tools/build.mjs
```

Release 构建使用 `node tools/build.mjs --release`。构建脚本为本次进程设置 Java/SDK 路径并调用 Hvigor。首次运行可能下载构建工具依赖；应用没有额外第三方运行时依赖。

默认未签名产物：

```text
entry/build/default/outputs/default/entry-default-unsigned.hap
```

## Git 版本与交付

工作目录已初始化 Git，第一版保存在 `v1.0.0` 标签及基线提交 `59cdebf`，第二版位于 `feat/native-v2` 分支，原版与本次修订分别标记 `v2.0.0`、`v2.0.1`。签名材料、研究缓存、编译输出和交付包不进入版本控制。

交付目录 `dist` 包含第二版源码 ZIP、未签名 HAP，以及可选的 Git 历史 bundle。源码 ZIP 不含 `.git`；需要完整提交历史时可从 bundle 克隆：

```powershell
git clone -b feat/native-v2 dist/qishui-harmonyos-2.0.1-history.bundle qishui-harmonyos
```

## 主要目录

```text
AppScope/                              包名、版本与应用图标
entry/src/main/ets/pages/Index.ets      原生发现、收藏、下载、设置与详情
entry/src/main/ets/components/          网站服务与同一会话控制
entry/src/main/ets/models/              壁纸与设置模型
entry/src/main/ets/services/            公开目录、持久化、预览下载、文件导出
entry/src/main/ets/entryability/        Stage 入口与系统主题响应
tools/build.mjs                        Windows 构建入口
tools/test-services.mjs                持久化回归测试
docs/VALIDATION.md                     验证结果与设备验收清单
docs/v2-services.md                    数据模型和服务设计
```

当前仅申请 `ohos.permission.INTERNET`；导出使用系统文件选择器。网站账号、内容版权、付费与隐私规则以网站公示为准。
