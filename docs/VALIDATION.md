# 第二版验证记录

日期：2026-11-24（Asia/Hong_Kong）。当前待交付版本：2.0.2 / versionCode 2000002；包名：`com.qishui.wallpaper`。设备当前安装的是用户自行签装的 2.0.1 / 2000001。本文保留 2.0.0、2.0.1 历史验证，并单独记录 2.0.2 的证据与待验收项。

## 构建

执行 `node tools/build.mjs`，集成后的原生页面、频道、设置、持久化和网站服务组件通过 ArkTS 编译、资源编译、HAP 打包与 PackingCheck，Hvigor 返回 `BUILD SUCCESSFUL`。

| 项目 | 环境/结果 |
| --- | --- |
| DevEco Studio | `D:\Softwares\DevEco Studio` |
| 内置 Node.js | 24.14.1 |
| Hvigor / hvigor-ohos-plugin | 6.26.20 |
| 编译 SDK | HarmonyOS 26.0.1 Beta1 / 26.0.1.120 |
| compatible / target | HarmonyOS 5.0.0 / API 12 |
| 构建产物 | `entry/build/default/outputs/default/entry-default-unsigned.hap` |
| 签名 | 未配置，存在 `No signingConfig found for product default` 警告 |

SDK 还有可能抛异常的 Preferences、HTTP、文件 API 提示，及 `ImagePacker.packing` 的弃用提示。调用路径已有错误处理；`packing` 保留 API12 兼容写法。编译成功不代表所有设备运行行为已通过。

## 本地数据回归：10/10 通过

执行：

```powershell
node tools/test-services.mjs
```

测试直接转译实际模型与 PreferencesStore，以模拟 Preferences 验证：

1. 空存储与读取失败返回默认设置/空列表。
2. 损坏 JSON、错误根类型、缺失分块安全回退。
3. 合法设置重启恢复，非法颜色、主题和列数恢复默认。
4. 缓存去重、顺序、500 条上限与来源地址过滤。
5. 超过 500 条中文收藏跨分块保存并在模拟重启后恢复。
6. 中文和 emoji 经过逐值 UTF-8 存储仍完整。
7. 长标题长度限制和可读性。
8. 首次保存失败后，下一次排队保存仍可成功。
9. 第一次 flush 失败，模拟重启保留旧磁盘快照。
10. 切换 active 后第二次 flush 失败，模拟重启仍保留旧磁盘快照。

测试曾复现 UTF-16 分块拆开 emoji 代理对的问题；实现现已保留代理对边界，原失败回归通过。模拟测试不代替鸿蒙 Preferences 实机持久化验收。

## 网站公开内容：实际浏览器验证通过

使用全新匿名 Edge 会话访问 [汽水壁纸](https://qishuibizhi.com/)，只观察公开 DOM 和正常频道/分页/预览操作；没有读取 Cookie、浏览器存储、私有 React 状态或安全响应，没有执行登录、收藏、原图下载。

- 公开卡片：`.wallpaper-card:not(.card-skeleton) img[src]`；骨架阶段提取空列表，原生端有限重试。
- 频道：`.home-tabs button[role="tab"]`；选中态 `aria-selected="true"`。
- 尺寸：优先读取 `.resolution` 的站点标注，避免把 400 像素缩略图尺寸当成原图尺寸。
- 分页：页面使用 `document.scrollingElement` 和底部 `.load-more` 哨兵；后者是 DIV，不能当按钮点击。
- 实测一次样本：首屏 21 张手机壁纸；切电脑后 18 张且图片全部更换；正常滚动后 18 → 30 张；再切手机和头像分别得到 16、25 张，类别均正确。数量随站点内容和加载时机变化。
- 所有样本 ID 唯一，无独立详情链接的卡片都保留真实来源 URL。
- 两家样例图片源 `hbimg.huabanimg.com`、`a-ho-img.dtstatic.com` 在不带 Cookie 和 Referer 的普通 GET 下均返回 HTTP 200 和图片内容；不代表全部图片源始终可用。
- 412 × 915 移动浏览器中，用原生侧同一 helper 脚本定位卡片，打开真实 `dialog.detail-modal`，核实站点标注尺寸；关闭后再次打开也成功。未点击“下载壁纸”。

浏览器验证使用实际 SiteCatalog helper；原生界面仍必须在 ArkWeb 设备环境中复核。部分站点图片在浏览器中本身会显示暂时无法加载；应用不生成替代内容。

## 2.0.1 增量验证：27/27 回归通过

执行 `node --test tools/test-services.mjs tools/test-wallpaper-data-source.mjs tools/test-public-images.mjs`，27 项通过、0 失败：

- 原持久化回归 10 项。
- 懒加载数据源 6 项：分页增量通知与通知时点的数据数量、相同轮询不重建卡片、同 ID 图片更新、筛选/重排、倒序删除和监听解绑。
- 图片与预览服务 11 项：保留公开图片变换参数、匿名请求无 Referer/Cookie/Authorization、5MB 响应上限、403/HTML/超限响应拒绝且不缓存、保持比例与最大 1024² 解码、并发 3、队列上限 24、取消排队/中止 HTTP、8MB/48 条 LRU、预览完整写入/短写清理/并发保护/资源释放。

上述测试转译实际服务并模拟 SDK；不执行真实 ArkUI 布局、PixelMap 解码或设备 HTTP。最终集成版本通过 ArkTS、资源编译、HAP 打包与 PackingCheck。仍有 SDK 异常处理提示、`ImagePacker.packing` 弃用提示和未配置签名提示。

官网 HTML 的 favicon 与 apple-touch-icon 均指向 `/logo.png`。两处应用图标资源改为该 384×384 PNG，SHA256 为 `F2AA7E26B434430BBCC5D0EAFCB054E0749351726BDB47439C96740288224E4A`。

公开图片补充实测：新匿名 Edge 首页样本 8 张 JPEG 均加载；其中前 4 张匿名普通 GET 均为 HTTP 200 / image/jpeg；同一 4 张添加 `Referer: https://qishuibizhi.com/` 后均为 HTTP 403 / text/html。此结果说明不应盲目添加 Referer，不能据此断言旧版真机缺图根因就是 Referer。旧版 WaterFlow 直接 ForEach 载入至多 500 张远程图且没有失败状态，是本次确认并修正的资源与可观测性风险。

## 2.0.2 增量验证：27/27 回归通过

实际执行同一命令 `node --test tools/test-services.mjs tools/test-wallpaper-data-source.mjs tools/test-public-images.mjs`，27/27 通过。现有图片服务测试新增真实应用 UA 断言，以及 HTTP 567 响应不缓存、HTTP 请求资源释放场景；没有将模拟 SDK 测试当成真机网络验证。本次构建日志已核对：ArkTS 编译、资源编译、HAP 打包与 PackingCheck 均通过，Hvigor 返回 `BUILD SUCCESSFUL`，退出码 0；保留 API 异常处理提示、旧版 `ImagePacker.packing` 弃用提示和未配置签名警告。

### 设备 2.0.1 的截图和布局证据

用户已自行签装 2.0.1，HDC 确认 versionCode 为 2000001。设备解锁后截图 `screenshots/qishui-201-images.jpeg` 显示部分图片正常、部分显示失败，真实错误码为 **HTTP 567**，不是 5567。此前黑屏观察不能作为解锁后实际页面或崩溃的结论。

UITest 记录屏幕为 1280×2832，根 Stack 原 bounds 为 `[0,136][1280,2734]`。ArkUI 自动安全区与手动安全区 padding 重复，使内容与导航位置偏高。2.0.2 根 Stack 使用 `expandSafeArea` 扩展 SYSTEM / CUTOUT 全边，保留手动安全区 padding；导航高度 70→54vp、底部间距 `safeBottom + 12`→`safeBottom + 5`、内容底部预留 94→68vp。导航采用 `COMPONENT_THIN`、85% 不透明度主题背景、细亮边和柔影，均为 API 12 可用组合；没有实现或宣称 HarmonyOS 6 专属原生光感 API。以上为代码修订及诊断依据，新布局尚未真机验收。

### 设备公开缓存中失败图片的匿名复测

从 debug sandbox 只复制公开目录缓存，选取其中 4 张 hbimg 失败图片；匿名请求保留原 URL 与相同 Accept，仅改变 User-Agent：

| 样本 | 默认 UA `libcurl-agent/1.0` | 应用 UA `QishuiWallpaper/2.0.2 (HarmonyOS; public-thumbnail)` |
| --- | --- | --- |
| hbimg 1 | HTTP 567 / TencentEdgeOne / text/html，7351 或 7352 字节 | HTTP 200 / WebP，51858 字节 |
| hbimg 2 | HTTP 567 / TencentEdgeOne / text/html，7351 或 7352 字节 | HTTP 200 / WebP，46048 字节 |
| hbimg 3 | HTTP 567 / TencentEdgeOne / text/html，7351 或 7352 字节 | HTTP 200 / WebP，36418 字节 |
| hbimg 4 | HTTP 567 / TencentEdgeOne / text/html，7351 或 7352 字节 | HTTP 200 / WebP，56600 字节 |
| dtstatic 对照 | HTTP 200 / JPEG，46511 字节 | HTTP 200 / JPEG，46511 字节 |

这组复测支持为公开缩略图使用诚实应用 UA；不保证所有 CDN、时段或设备始终可用。源码只添加该真实应用 UA，没有 Cookie、Referer、Authorization，没有替换 host 或解析、绕过挑战；非 200 或非图片响应仍按失败处理。

公开 OpenHarmony 5.0 release tag 的 [HTTP 常量实现](https://raw.githubusercontent.com/openharmony/communication_netstack/OpenHarmony-5.0.0-Release/frameworks/js/napi/http/constant/src/constant.cpp) 定义默认 UA，[HTTP 执行实现](https://raw.githubusercontent.com/openharmony/communication_netstack/OpenHarmony-5.0.0-Release/frameworks/js/napi/http/http_exec/src/http_exec.cpp) 展示其使用路径。这是公开 OpenHarmony 源码参考，不证明该闭源手机系统采用相同 build，也不能单独证明设备实际发出的 UA；上表是指定 UA 的独立匿名复测。

## 无线设备观察与验收边界

历史观察曾确认设备上的 2.0.0 / 2000000 及旧版深色界面白色手势区；本轮确认用户已升级至 2.0.1 / 2000001，并在解锁后取得上述图片与布局证据。

本轮没有签名、安装、卸载或清除设备数据。临时 `aa attach` 已 detach，3 条 fport 已移除；没有读取 Cookie 或账户存储。交付的 2.0.2 HAP 未签名，尚未安装到真机，需用户以原有签名身份覆盖安装。新导航、沉浸效果和图片显示仍待该版本设备验收，不能从构建成功、Node 回归或匿名网络复测推断已经真机通过。

## 签名后的设备验收清单

- 手机与平板：安全区、系统栏、底部导航、瀑布流、旋转、长标题、大字体、触摸与系统返回。
- 发现：冷启动加载、三种频道切换、分页、已载入搜索、断网缓存/重试、后台恢复。
- 个性化：系统/浅色/深色切换；系统主题变化响应；预设色及自定义黑、白、浅黄、深蓝；重启恢复；1/2/3 列和紧凑模式。
- 收藏：卡片爱心是否只触发收藏而不误开详情；详情收藏同步；重启、搜索、横竖屏筛选；与网站云收藏分别显示。
- 预览下载：HTTP 图片请求、实际解码和 JPEG 保存、失败提示、沙箱文件预览、导出与取消选择器。
- 网站服务：账号验证码、登录子窗口、Cookie 会话、完成返回原生页面、详情关闭后再次打开。
- 授权原图：普通 HTTPS、Blob 和网站弹窗下载，完成后显示原生列表，文件大小/内容正确；核实 Web Share 分支的实际兼容性。
- 使用第一版相同签名升级后确认原网站会话是否保留；旧网页收藏不会自动变成本地原生收藏。

第二版没有实现直接写入相册、设置系统壁纸、网站云收藏自动同步，或跨会话精确重建全部原图详情。
