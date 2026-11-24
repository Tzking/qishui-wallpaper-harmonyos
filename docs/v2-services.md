# V2 数据与服务设计

## 运行结构

`Index.ets` 的原生页面负责发现频道、WaterFlow 卡片、搜索、详情、本地收藏、下载和设置。一个 `WebPortal` 始终挂载：原生界面显示时，它在后方保持网站会话；用户进入账号、工具或授权原图流程时，显示同一会话。没有第二个隐藏登录会话，也没有把网页卡片截图当成原生界面。

`PortalControl` 提供 `evaluate`、`currentUrl`、`refresh`、`navigate` 和 `back`，统一操作主 Web 控制器。新窗口使用独立 ControllerHandler 绑定；主窗口和子窗口共用下载委托。原生页面显示期间才调度目录采集，用户操作网站服务时不抢切网站频道。

## 2.0.2 安全区与导航

设备 2.0.1 的 UITest 证据为：屏幕 1280×2832，根 Stack bounds `[0,136][1280,2734]`；ArkUI 自动安全区与已有手动 padding 叠加，导致导航偏高。2.0.2 在根 Stack 使用 `expandSafeArea` 扩展 SYSTEM / CUTOUT 全边，继续由手动 safe padding 安排内容与系统区域的距离。

悬浮导航高度从 70 改为 54vp、底部距离从 `safeBottom + 12` 改为 `safeBottom + 5`，内容底部预留从 94 改为 68vp。视觉采用 `COMPONENT_THIN` 模糊、85% 不透明度主题背景、细亮边及柔和阴影。这些是 API 12 可用效果组合，没有使用或宣称 HarmonyOS 6 专属原生光感 API。2.0.2 尚未签装到真机，最终安全区、触摸范围和视觉效果仍需设备验收。

## 公开内容目录

`SiteCatalog.ets` 生成以下在网站同源页面执行的脚本：

- `extractionScript()`：只读公开 DOM，获取真实卡片标题、缩略图、来源 URL、选中频道及站点标注尺寸。
- `categoryScript(name)`：只接受手机壁纸、电脑壁纸、头像，点击 `.home-tabs button[role="tab"]`；已选中的频道直接返回。
- `loadMoreScript()`：滚动 `document.scrollingElement`，触发网站正常的底部加载。
- `openCardScript(thumbnail)`：在同一会话里定位对应公开卡片，点击正常的预览按钮。
- `closeCardScript()`：返回原生页面时关闭站点详情弹层。网站子窗口同时通过 `PortalControl.dismiss` 关闭，避免返回后残留遮罩。

脚本校验 HTTPS 与站点主机，不读取 Cookie、浏览器存储、私有 React 状态或安全接口响应，不生成下载票据。没有独立详情链接时保存真实来源页，不构造虚假详情路由。缩略图 URL 和已加载内容都来自网页公开内容；不在源码中内置假壁纸。

目录每次提取最多最近 300 张，避免无限列表达到 300 张后永远拿不到新页。原生端按 ID 合并并保留最近 500 条缓存。空列表阶段做有限重试；断网或采集失败时显示缓存/重试入口。搜索是当前已载入频道的本地过滤。

## 模型

`models/Wallpaper.ets` 导出：

- `Wallpaper`：`id`、`title`、`thumbnail`、`url`、`category`；`width`、`height` 为站点标注尺寸，缺失时回退图片尺寸。`url` 是公开详情或实际来源页，不是授权原图地址。
- `AppSettings`：默认 `accentColor = '#087F8C'`、`themeMode = 'system'`、`gridColumns = 2`、`compactMode = false`。

详情页明确把尺寸标为“站点标注”；预览图片来自缩略图，保存预览不会生成或替代授权原图。

## 原生 Preferences

`PreferencesStore` 使用 `@kit.ArkData`，提供：

```typescript
static async loadSettings(context: common.UIAbilityContext): Promise<AppSettings>
static async saveSettings(context: common.UIAbilityContext, settings: AppSettings): Promise<void>
static async loadFavorites(context: common.UIAbilityContext): Promise<Wallpaper[]>
static async saveFavorites(context: common.UIAbilityContext, items: Wallpaper[]): Promise<void>
static async loadCachedWallpapers(context: common.UIAbilityContext): Promise<Wallpaper[]>
static async saveCachedWallpapers(context: common.UIAbilityContext, items: Wallpaper[]): Promise<void>
```

设置、收藏、缓存分别使用 `qishui_v2_settings`、`qishui_v2_favorites`、`qishui_v2_cache`。JSON 每块最多 2048 个 UTF-16 码元，分块边界保留完整代理对，避免 emoji 在逐值 UTF-8 存储时损坏。采用双 bank：先写并 flush 新 bank，再切换 active 并 flush，保留旧快照直到写入完成。保存串行排队，失败不会阻塞后续调用；加载等待当前队列。此设计不提供跨进程事务。

加载失败、JSON 损坏或根类型错误时返回默认设置/空数组。非法壁纸项跳过。设置只接受 `#RRGGBB`、`system/light/dark`、合法整数列数和 boolean；服务接受 1–4 列，当前设置页提供 1–3 列。标题、ID、类别有长度上限；网址限制为站点 HTTPS，缩略图限制 HTTPS；尺寸必须有限且为正。按 ID 去重，缺失 ID 时按 URL 去重。

缓存最多 500 条，收藏没有 500 条限制；单份数据约 4 Mi 码元上限，超限抛错。保存失败通过 Promise 拒绝传回调用方。原生收藏操作采用立即更新界面的方式，持久化失败会显示提示。

## 下载与文件

`PublicImageLoader` 自 2.0.1 起统一通过 NetworkKit 匿名获取公开缩略图。2.0.2 显式添加真实应用标识 `User-Agent: QishuiWallpaper/2.0.2 (HarmonyOS; public-thumbnail)`；不添加 Referer、Cookie 或 Authorization，保留 URL 的公开图片变换参数和原主机，不解析或绕过挑战页面。检查 HTTP 200、5 MiB 响应上限、JPEG/PNG/WebP/GIF 文件头与 5000 万源像素上限；HTTP 567 等非 200 响应不缓存，结束时释放 HTTP 资源。任务并发最多 3、排队最多 24，压缩字节 LRU 最多 8 MiB 且 48 项；不缓存共享 PixelMap。每个消费者最多解码 1024×1024 RGBA 且保持宽高比，必须释放自己的 PixelMap。

UA 选择依据来自设备公开目录缓存中的实际失败 URL：4 张 hbimg 图片在匿名、原 URL 与 Accept 不变时，精确默认 UA `libcurl-agent/1.0` 均返回 HTTP 567 / TencentEdgeOne / text/html（7351 或 7352 字节）；应用 UA 均返回 HTTP 200 / WebP（依次 51858、46048、36418、56600 字节）。dtstatic 对照在两种 UA 下均为 HTTP 200 / JPEG（46511 字节）。这是一组公开缩略图的可复现网络对照，不能推断所有图片永久可用或 2.0.2 真机已经验证通过。

公开 OpenHarmony 5.0 release tag 的 [constant.cpp](https://raw.githubusercontent.com/openharmony/communication_netstack/OpenHarmony-5.0.0-Release/frameworks/js/napi/http/constant/src/constant.cpp) 提供默认 UA 常量，[http_exec.cpp](https://raw.githubusercontent.com/openharmony/communication_netstack/OpenHarmony-5.0.0-Release/frameworks/js/napi/http/http_exec/src/http_exec.cpp) 展示使用路径。这些是公开 OpenHarmony 参考源码，不是该闭源手机系统同一 build 的证明，也不能代替设备实际请求头证据。

`PublicThumbnail` 仅可见时请求；离屏、销毁或 URL 更新时取消 HTTP/排队并释放资源，通过 generation 丢弃过期结果。失败显示原因与独立重试按钮。`WallpaperDataSource` 配合 WaterFlow 的 LazyForEach / cachedCount(2)，避免为至多 500 条缓存同时创建图片；追加、更新、删除通知保持数据与索引一致，筛选或重排时重新载入。

`PreviewDownload` 共用上述链路，把受限 PixelMap 重新编码 JPEG。保存单并发，先写 `.part` 并核实完整写入，成功后改名为带“预览”的文件；失败清理临时文件并释放文件、编码器与 PixelMap。源图不会被标为原图。

`WebPortal` 的 WebDownloadDelegate 保留网站实际下载流程；下载临时文件同样先用 `.part`，完成后改名。`DownloadStore` 扫描应用私有壁纸目录、排除临时文件、按修改时间排序，使用 DocumentViewPicker 和文件复制导出。只申请 INTERNET 权限，不申请全盘文件访问。

## 回归验证

`tools/test-services.mjs` 使用 Node 24 的 `stripTypeScriptTypes` 转译实际模型和服务，无第三方测试依赖。Preferences mock 限制每值 8192 UTF-8 字节、模拟 UTF-8 转码、分开内存缓存和已提交数据，并支持重启与故障注入。10 项测试覆盖默认/损坏数据、设置校验、缓存去重及上限、长中文/emoji 收藏、队列失败恢复、两阶段 flush 失败后的旧磁盘快照恢复。

2.0.2 实际执行 `node --test tools/test-services.mjs tools/test-wallpaper-data-source.mjs tools/test-public-images.mjs`，27/27 通过，包含 10 项持久化、6 项懒加载数据源、11 项图片与预览服务回归。图片服务现有测试新增真实应用 UA 断言，以及 HTTP 567 不缓存、HTTP 资源释放场景；模拟 SDK 不替代真实设备布局、解码或网络验证。构建任务已以退出码 0 结束，发布流程仍需校核最终日志与产物。

用户已自行签装 2.0.1，HDC 确认 2000001；本次 2.0.2 未签名、未真机安装，仍由用户用原签名覆盖安装。本轮调试未安装、卸载或清除数据；临时 `aa attach` 已 detach，3 条 fport 已移除，仅复制公开目录缓存，没有读取 Cookie 或账户存储。

网站公开 DOM、频道、分页与图片源的实际浏览器验证，以及设备验收边界，见 `VALIDATION.md`。
