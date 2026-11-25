# 汽水壁纸 · HarmonyOS 2.2.5

基于 https://qishuibizhi.com/ 的 HarmonyOS Stage 应用，使用 ArkTS / ArkUI / ArkWeb。第二版将发现、瀑布流卡片、详情、本地收藏、下载管理和个性化设置放在 HAP 内由 ArkUI 实现；网站服务负责内容来源、账号与原图授权。

## 2.2.5 后台原图、下载管理与高清预览

本轮版本为 **2.2.5 / 2002005**，原有 Git 历史、包名与用户数据继续保留。以下为本轮实现及验收口径。最终完整 13 文件回归 **188/188 通过，0 失败、0 取消、0 跳过**；release 的 ArkTS、PackageHap 与 PackingCheck 均成功，产物元数据已核查为 `2.2.5 / 2002005 / debug=false`，详见 [验证记录](docs/VALIDATION.md)。2.2.5 尚未签装实机验收。

- 原图沿用已验证的官网授权 Blob 下载链路，在原生页面后方完成正常准备和下载，正常流程不切到网站。只有真实下载委托成功并完成本地文件 rename 后才显示完成；准备失败、登录、验证码、额度等异常给出原生提示，由用户手动打开官网处理，不自动展示网站，不重新编码原图。
- 下载列表支持编辑、长按多选、全选与确认删除；部分失败保留失败项选中。删除仅限应用本地 `wallpapers` 目录直接包含的普通已完成文件，以 `lstat` 拒绝符号链接、临时文件、目录与路径逃逸，只删除用户确认选择的应用内下载文件，不影响已导出的副本、收藏记录或其他目录照片。
- 独立高清预览读取本地原文件，支持 1–5 倍双指缩放、双击 2 倍/复位、缩放后拖动，以及加载、失败重试和尺寸显示；预览不改写原图。
- “我的”显示用户实际头像：只读官网公开 header 图片，经精确信任 CDN 白名单校验，由 PublicImageLoader 携带明确应用 UA 加载图片字节；以身份、URL 与 generation 隔离迟到结果。
- 官网 [logo](https://qishuibizhi.com/logo.png) 为 384 × 384，取色 RGB(255, 36, 66)，默认强调色为汽水红 **#FF2442**；保留鸿蒙蓝选项，迁移旧默认蓝，保留用户自定义色。
- **已知实机基础证据来自 2.2.4**：原生登录、重启保持、原图自动下载使列表由 6 条增至 7 条、本地预览已通过。这不等于 2.2.5 后台无切页、多选删除、手势、实际头像与配色迁移已经实机验收。release 必须保持 `debug=false`。

## 2.2.4 账号识别与官网原图链路修正（历史）

- 用户已同签安装 2.2.3 diagnostic（调试构建及 UTF-8 文件名修复）。同设备 HDC/CDP 确认官网登录后的账号入口已是 `button.header-account.header-account-avatar`，旧版只查询 `a.header-account`，导致官网已登录而原生状态 unknown。新版 SiteAccount 脚本已在该认证会话返回 `signedIn / public-header-user / hasName=true`；未读取凭据。2.2.4 原生账号面板仍待整包签装验收。
- 原图入口统一定位同一张图片后走官网权限与下载链路，不再信任旧 `originalUrl` 或将 `detail-progressive-full` / `image.preview` 当成已获授权原图，也不再把预览地址写入收藏的 `originalUrl`。仅触发网站动作不提示完成，`onDownloadFinish` 才确认完成。
- 兼容官网“下载壁纸”准备后同一主按钮变为“下载图片”、旁边出现“打开原文件”的两阶段操作，同时保留旧二级“下载文件”分支。最多等待 90 秒，每轮准备仅一次，以下载 serial 与真实委托确认进展；脚本超时不会重试消耗额度的准备按钮。
- 同一已登录设备 WebView/CDP 已实测：一次准备、就绪后一次“下载图片”，WebDownloadDelegate 完成，原生列表新增 `汽水壁纸-36623.jpg`（约 1.4 MB）并显示可解码缩略图。这是现有诊断会话的官网及委托证据，不能视为 2.2.4 原生入口整合已通过。
- 当前官网有效条目优先，旧缓存去重后追加并保留最多 500 条，避免旧缓存占满导致新内容不出现；本地收藏保留。下载标题由 120 个 JavaScript 字符改为 UTF-8 最多 200 字节，为时间戳、扩展名及 `.part` 预留 55 字节，按 Unicode 码点截断以保留 emoji 完整。
- 仅 `app.debug=true` 时启用 Web 调试，release 关闭；安全日志不输出地址或凭据。APK 加固与官网安全 API 的研究边界不变，未声称恢复私有协议。
- 整合后完整十文件回归套件退出 0，全套通过；release 构建退出 0，ArkTS 与 PackingCheck 成功。HAP 为 252,399 字节，module.json 已核查 2.2.4 / 2002004 / debug=false，详见 [验证记录](docs/VALIDATION.md)。用户仍需以原签名覆盖安装 2.2.4，验收原生账号与原图入口、重启及导出。

## 2.2.3 导航、角标与账号下载修复（历史）

- 导航相对 2.2.2 再上移 **15vp**：底边距 `safeBottom + 35vp`，滚动末端同步为 `safeBottom + 106vp`，保持 54vp 栏高和 17vp 净空。
- 预览图使用内层 `Stack({ alignContent: Alignment.BottomStart })` 放置尺寸标签，修正对子 Text 调用 align 无法定位的问题；收藏按钮由外层 Stack 固定右上角，普通/紧凑卡片与详情共用标签。
- 修复未就绪 WebView 丢失登录跳转：保存最后合法导航意图，主控制器附着后执行；手机响应式账号入口识别、SPA 后续登录状态观察与重复弹窗拒绝一并修复。
- 原图 URL 明确且当前图片匹配时，不再等待 WebView 完成解码；切图时防止使用上一张残留 currentSrc。官网回退每次最多提交一次初始下载请求，避免重复计次；文件完成仍由实际下载服务/委托确认。
- 已静态分析所提供的 Android APK：样本为 1.5.9，业务体被加固壳剥离，不能据此臆造认证协议。公开官网代码与正常下载证明其采用安全请求封装及 Blob 保存，继续使用正常官网权限链路。详见 [研究结论](docs/APK-AND-WEBSITE-ANALYSIS.md)。
- 回归、构建与设备验收边界见 [验证记录](docs/VALIDATION.md)。本版没有真实账号或目标设备验收结论。

## 2.2.2 鸿蒙蓝与图上分辨率（历史）

- 默认强调色改为鸿蒙蓝 **#0A59F7**，同步普通/系统材质导航、网站服务默认色、颜色输入示例和首个预设。已有保存配色不强制覆盖，可在设置选择第一项鸿蒙蓝。
- 发现、搜索与收藏卡片在预览图左下角叠加分辨率，普通/紧凑模式共用；详情大图同样显示。标签使用白字与半透明深色底，未知或无效尺寸隐藏，较窄空间单行省略，并允许点击穿透。收藏按钮移到右上角避免遮挡。
- 分辨率来自已有 width/height 元数据，优先站点标注，缺失时沿用原有图片尺寸回退；没有将 CDN 缩略图尺寸推定为原图尺寸。尺寸标签属于界面叠层，保存预览和原图文件均不加入水印。
- **120/120 回归通过**，ArkTS、HAP 打包与 PackingCheck 通过；2.2.2 视觉和触摸效果待签名安装后验收。

## 2.2.1 导航上移与官网搜索（历史）

- 高版本系统材质导航与 API12 回退导航统一上移 **15vp**，底边距由 safeBottom + 5 调至 safeBottom + 20；保留 54vp 高度，滚动末端留白同步增加，末项可完整滚到导航上方。
- 发现页接入官网公开搜索，支持搜索按钮与键盘提交、清空/返回推荐、完整图片结果与分页。搜索覆盖官网图片结果，不再仅按已载入标题或当前手机/电脑频道过滤；收藏页保留本地即时文字与横竖屏筛选。
- 关键词规范化并安全编码，快速切词、刷新、分页均隔离过期结果；提供载入、无结果、网络失败与重试反馈。官网初始空态须连续稳定至少 6 秒才确认，失败不会误报无结果；搜索结果不写入首页缓存。
- 切换页签或系统返回会恢复已提交搜索；关闭网站或完成原图操作后返回当前搜索，搜索收藏的原图找回也使用官网完整图片页签。
- 最终 **120/120 回归通过**，ArkTS 编译、HAP 打包与 PackingCheck 通过。官网浏览器实测完整图片结果由 18 张滚动增至 34 张；未进行 2.2.1 真机安装验收。

## 2.2.0 原图下载、登录同步与界面修订（历史）

- 详情中的“下载原图”实际保存文件到本机，不再只打开官网。读取官网正常详情里已展示的完整图片 URL，利用当前缩略图标识核对目标，并在网站标注分辨率时核对自然尺寸。原图保持原始字节、不重新编码；“保存预览”仍单独提供。
- 已定位的公开原图地址写入本地收藏；持久化仅保留无查询参数、无片段与用户凭据的 HTTPS 地址。旧收藏保留原记录，下载时尝试从原频道、正常分页和官网公开标题搜索精确找回同一张图。网站删除或不再公开的内容可能无法恢复，不会用同标题其他图片替代。
- 原图通过 NetworkKit 限流式写入，最多 64MiB、90 秒总截止，检查 HTTP、受支持的图片 MIME 和文件魔数，完成后从 .part 原子改名。JPEG/PNG/WebP/GIF 按实际魔数识别扩展名，兼容 CDN 的 image/jpeg 错标 PNG；AVIF/HEIC/HEIF 仍验证 ftyp 品牌与 MIME。失败清理临时文件，完成后进入“下载”，可离线查看及导出。站点需要会话或授权时，使用同一 ArkWeb 的正常下载按钮与真实下载委托。
- 手动刷新账号会重新加载网站并等待新文档；关闭登录子窗口先完成账号同步，主页面刷新后再读取，Home 等待这些步骤完成才导航。未知状态保留已有登录记录并注明待确认，不再直接显示为访客。持久化请求使用系统 Cookie 保存接口，不读取 Cookie、密码或浏览器存储。
- 原图准备期间暂停原生目录采集及手动账号刷新，结束后恢复原频道。收藏保存失败会回滚状态。更新搜索、卡片圆角、详情操作区、下载进度与账号反馈；下载列表采用滚动末端留白，正文继续延伸至悬浮导航后方；保留系统沉浸材质能力检测和 API12 回退。
- 最终完整回归 **86/86 通过**，ArkTS 编译、HAP 打包与 PackingCheck 通过；3 个真实公开原图网络对照均 HTTP200，其中一张确认了 JPEG 响应头错标 PNG 的兼容场景。详细边界见 [验证记录](docs/VALIDATION.md)。2.2.0 为 unsigned HAP，真实账户登录、跨重启会话、设备下载及新界面的最终效果需要用户同签名覆盖安装后验收。

## 2.1.1 导航修复（历史）

- 修复“先点我的、再点发现才显示我的”的错位：导航状态使用固定身份的 `@Observed` 模型和 `@ObjectLink`。通过普通 `NavigationShellContext` 持有观察代理，绕过导出 builder 对直接参数生成的 `GetRawObject` 解包；页签、页面、安全区、宽度、主题和键盘状态持续同步。
- 高版本入口与 HdsTabs 使用 `LayoutPolicy.matchParent` 和 `ignoreLayoutSafeArea` 扩展实际布局，替代只扩展绘制区域的做法；浮栏仅保留一次 `safeBottom + 5`，正文继续使用 `barOverlap(true)` 与滚动末端 footer。不支持沉浸材质时，普通模糊底色进一步降低不透明度。
- 45/45 回归通过，ArkTS 与 PackingCheck 构建通过；新增首击“我的”、连续四页切换、返回发现、运行时主题/安全区/键盘及 builder 观察代理传递测试。测试中的 ArkUI 边界为模拟，另行核查真实编译产物；2.1.1 的实际导航位置、触摸和系统光感仍需签名安装后验收。

## 2.1.0 修订（历史）

- 移除发现页重复的大标题，保留搜索与频道入口。网格默认启用 `adaptiveGrid = true`，根据可用宽度和手机壁纸、电脑壁纸、头像的内容类型计算列数；仍提供手动 1–3 列，窄屏会限制列数以维持可读性。
- 正文延伸到浮动导航下方，WaterFlow 的 footer 提供末尾滚动空间，末项可完整滚到胶囊上方；取消整个正文容器的固定底部预留。最终遮挡、触摸和键盘行为仍待新版本真机验收。
- 共享 [Home](entry/src/main/ets/components/Home.ets) 实现原生页面、单一 ArkWeb 会话与详情覆盖层；两个 Entry 页面保留 `onBackPress` 代理，统一处理网站服务、详情和导航返回。
- [EntryAbility](entry/src/main/ets/entryability/EntryAbility.ets) 用真实运行时 `deviceInfo.sdkApiVersion >= 23` 及 `canIUse('SystemCapability.UIDesign.HDSComponent.Core')` 选择加载高版本页面。高版本页面独立导入华为闭源 `@kit.UIDesignKit`，使用真实 `HdsTabs.barFloatingStyle`、`lightColor` 和 `systemMaterialEffect`。`getSystemMaterialTypes()` 包含 `MaterialType.IMMERSIVE` 时启用该材质，并使用 `MaterialLevel.ADAPTIVE`；材质不可用或检测失败时使用常规模糊，页面加载失败回退普通 Index。最低兼容 API12 的入口和共享页面不静态导入该闭源模块。
- 本次使用 `WindowStage.loadContent` 隔离高版本页面，没有使用 `lazy import`。公开 OpenHarmony API26 的 `uiMaterial.ImmersiveMaterial` / `systemMaterial` 是另一套接口，本次没有调用。SDK 声明、版本与加载边界见 [验证记录](docs/VALIDATION.md)。
- 保留 2.0.2 的 HTTP 567 修复策略：公开缩略图使用诚实应用标识，本次 UA 升为 `QishuiWallpaper/2.1.0 (HarmonyOS; public-thumbnail)`；不附带 Cookie、Referer 或 Authorization。
- “我的”增加原生账号面板：官网登录、注册、重置密码、刷新状态，以及跟随官网可见个人主页链接管理账号。同一 ArkWeb 会话负责认证，按页面明确的访客/用户标记识别状态；页面完成、子窗口、返回前台时刷新，使用 `saveCookieAsync()` 请求保存会话，不读取凭据。真实账号登录、退出及跨重启保持仍需签名安装后验收。
- 最终 ArkTS 构建与 PackingCheck 通过，40/40 回归通过：11 项持久化（含旧网格设置迁移）、6 项数据源、11 项图片服务、12 项账号桥接（含弹窗竞态和等待上限）。2.1.0 尚未做新版真机验收。

## 2.0.2 修订（历史）

- 修正根 Stack 的安全区处理：通过 `expandSafeArea` 扩展至 SYSTEM / CUTOUT 全边，保留手动安全区 padding，解决 ArkUI 自动避让与手动 padding 叠加导致内容和导航偏高的问题。
- 悬浮导航高度由 70 调为 54vp，底部间距由 `safeBottom + 12` 调为 `safeBottom + 5`，内容底部预留由 94 调为 68vp；采用 `COMPONENT_THIN` 模糊、85% 不透明度主题背景、细亮边和柔和阴影。这些为 API 12 可用效果，没有使用或宣称 HarmonyOS 6 专属原生光感 API。
- 公开缩略图请求显式使用真实应用标识 `User-Agent: QishuiWallpaper/2.0.2 (HarmonyOS; public-thumbnail)`。从设备公开目录缓存选取的 4 张失败 hbimg 图片，在 URL 和 Accept 不变的匿名复测中，默认 `libcurl-agent/1.0` 均返回 HTTP 567，应用 UA 均返回 HTTP 200 / WebP；dtstatic 对照两种 UA 均为 HTTP 200 / JPEG。没有添加 Cookie、Referer 或 Authorization，没有替换主机或处理挑战页面。
- 27/27 Node 回归通过；增加真实应用 UA 断言及 HTTP 567 不缓存、资源释放场景。2.0.2 构建进程已成功退出；新导航和图片效果尚未安装到真机验收。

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
| 发现页 | 原生手机壁纸、电脑壁纸、头像频道，WaterFlow 瀑布流、分页、官网完整图片搜索 |
| 详情 | 原生图片预览、站点标注尺寸、收藏、保存预览、原图下载 |
| 本地收藏 | 原生 Preferences 持久化，无需登录；搜索与横竖屏筛选 |
| 下载管理 | 原生沙箱文件列表、图片预览、系统文件选择器导出 |
| 个性化 | 六种预设强调色、自定义 `#RRGGBB`、跟随系统/浅色/深色、默认宽度/类型自适应网格、手动 1–3 列、紧凑模式 |
| 鸿蒙交互 | 系统字体与 SymbolGlyph、底部导航、原生按钮和输入框、安全区、系统栏颜色、平板列数适配 |
| 网站服务 | 同一官方 ArkWeb 会话的账号流程、工具与网站原图授权入口；账号状态桥接须真实账户验收 |

强调色用于选中态、按钮、进度和光标；有色按钮根据颜色亮度选择黑色或白色文字。主题、强调色、自适应网格开关、手动列数、紧凑模式和本地收藏通过 Preferences 持久化。默认主题为跟随系统，默认网格按可用宽度与内容类型计算，手动列数在关闭自适应后使用；新版的跨重启恢复仍需设备验收。

“保存预览”下载公开缩略图，并转换为 JPEG，文件名带“预览”。它与网站提供的授权原图分开。原图下载仍遵循网站账号、会员、额度和授权规则。

## 数据接入方式与边界

网站是带安全会话的动态页面。应用保留一个始终挂载的 ArkWeb 作为内容会话，在原生页面后方运行，通过公开 DOM 读取卡片标题、图片、类别和分辨率；频道切换、分页使用网站的公开按钮与正常滚动。应用没有重建网站私有接口或下载票据协议。原生页面的收藏、设置、预览下载和文件管理由 HAP 自己处理。

网站卡片目前没有可公开复用的独立详情链接。点击“下载原图”时，在同一会话中正常查找并核对同一张卡片，旧收藏额外使用公开频道、分页与 `/search?word=` 搜索，然后走官网权限与下载流程。旧 `originalUrl` 和详情预览 URL 均不作为授权证明，不按标题猜图、不删除 CDN 变换参数来推导原图。恢复有明确截止，找不到时保留收藏并允许重试。

发现搜索使用官网完整图片结果与正常分页，收藏搜索过滤本地收藏。缓存保留最近 500 条壁纸元数据，未承诺远程图片可以完整离线查看。本地收藏和网站云收藏各自独立，不自动同步。网站页面结构变更后可能需要更新 `SiteCatalog.ets` 的公开 DOM 选择器。

当前原生原图入口通过同一 ArkWeb 的官网权限链路：一次“下载壁纸”准备后等待“下载图片”或旧二级“下载文件”，不会误点“分享”或“打开原文件”。2.2.5 正常下载在原生页面后方完成，异常时由用户手动打开官网处理；真实 WebDownloadDelegate 成功且本地原子改名后才显示完成。原有 NetworkKit 文件下载服务的存在不代表预览 URL 可以绕过此链路。2.2.4 已实机通过原生登录、重启保持、原图自动下载和本地预览；2.2.5 新交互及验证码、Web Share、系统导出需分别验收。没有实现直接写入相册或设置系统壁纸。未导出的沙箱文件会随卸载而删除。

## 导入与运行

1. 在 DevEco Studio 选择 **Open**，打开本项目根目录并同步。
2. 由 IDE 配置本机 SDK 路径。`local.properties` 已被 Git 忽略，不包含在源码压缩包中。
3. 在 **File → Project Structure → Signing Configs** 为 `default` 配置开发者签名。升级第一版时应使用第一版相同的签名身份，保持包名 `com.qishui.wallpaper`。
4. 连接开启开发者模式的鸿蒙手机或启动模拟器，选择 `entry` 点击 **Run**。
5. 按 `docs/VALIDATION.md` 中的设备验收清单测试。

最低兼容与目标配置为 **HarmonyOS 5.0.0 / API 12**。本次编译环境是 **HarmonyOS 26.0.1 Beta1 / Hvigor 6.26.20**。旧版 SDK、不同设备上的运行兼容性尚未全面实测。

**2.2.5 需用户使用原有签名身份覆盖安装；不要卸载或清除应用数据。** 既有包名、Preferences 存储名称和下载目录保持兼容。工程不包含开发者证书、私钥或设备签名信息。当前设备仍为 2.2.4，既有实机基础链路证据不能替代 2.2.5 新交互验收；本轮最终测试、release 构建、交付文件与校验值由发布流程汇总。

## 构建与测试（Windows）

安装完整 SDK 的 DevEco Studio，默认目录为 `D:\Softwares\DevEco Studio`：

```powershell
node tools/build.mjs
node --test tools/test-*.mjs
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

工作目录已初始化 Git，第一版保存在 `v1.0.0` 标签及基线提交 `59cdebf`，第二版位于 `feat/native-v2` 分支，版本依次标记为 `v2.0.0`、`v2.0.1`、`v2.0.2`、`v2.1.0`、`v2.1.1`、`v2.2.0`、`v2.2.1`、`v2.2.2`、`v2.2.3`。签名材料、研究缓存、编译输出和交付包不进入版本控制。

2.2.5 的最终回归与 release 构建结果见 [验证记录](docs/VALIDATION.md)，交付文件及 SHA-256 由发布流程生成；源码与历史 bundle 保留 Git 历史，不修改旧版交付包。以下保留 2.2.3 历史交付记录：

2.2.3 交付位于 `dist`（历史）：

- `qishui-harmonyos-2.2.3-unsigned.hap`：未签名安装包。
- `qishui-harmonyos-2.2.3-source.zip`：从 `v2.2.3` 导出的源码，不含 `.git`、APK、反编译研究缓存或本机签名配置。
- `qishui-harmonyos-2.2.3-history.bundle`：包括历史提交与发布标签的 Git bundle。
- `SHA256SUMS-2.2.3.txt`：以上三个文件的 SHA-256 校验值。

需要历史提交时可克隆：

```powershell
git clone -b feat/native-v2 dist/qishui-harmonyos-2.2.3-history.bundle qishui-harmonyos
```

## 主要目录

```text
AppScope/                              包名、版本与应用图标
entry/src/main/ets/pages/               普通/高版本 Entry wrapper 与返回代理
entry/src/main/ets/components/Home.ets  共享原生页面、详情覆盖与同一网站会话
entry/src/main/ets/components/          HDS 悬浮导航、网站服务与同一会话控制
entry/src/main/ets/models/              壁纸与设置模型
entry/src/main/ets/services/            公开目录、持久化、预览下载、文件导出
entry/src/main/ets/entryability/        Stage 入口与系统主题响应
tools/build.mjs                        Windows 构建入口
tools/test-services.mjs                持久化回归测试
docs/VALIDATION.md                     验证结果与设备验收清单
docs/v2-services.md                    数据模型和服务设计
```

当前仅申请 `ohos.permission.INTERNET`；导出使用系统文件选择器。网站账号、内容版权、付费与隐私规则以网站公示为准。
