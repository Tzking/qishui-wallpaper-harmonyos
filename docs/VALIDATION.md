# 第二版验证记录

日期：2026-11-24（Asia/Hong_Kong）。版本：2.0.0 / versionCode 2000000；包名：`com.qishui.wallpaper`。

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

## 真机安装：被缺少签名阻挡

已发现连接的手机，且设备安装有第一版 `com.qishui.wallpaper` / 1.0.0。尝试覆盖安装第二版：

```text
hdc install -r entry/build/default/outputs/default/entry-default-unsigned.hap
```

设备明确返回：

```text
code:9568320 error: no signature file.
```

因此第二版没有在该设备上安装或启动；设备上的第一版和数据保留。当前工程没有开发者签名配置，不能把本次结果描述为真机通过，也没有真实第二版应用截图。需在 DevEco Studio 配置与第一版匹配的签名身份后继续运行。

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
