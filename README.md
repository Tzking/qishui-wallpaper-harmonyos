# 汽水壁纸 · HarmonyOS

一个基于[汽水壁纸网站](https://qishuibizhi.com/)的**非官方 HarmonyOS 客户端**。用原生界面浏览、搜索和收藏壁纸，点开图片后可以全屏预览并上下滑动换图。账号、在线内容和原图下载授权仍由官网提供，本项目不经营壁纸服务。

[下载测试包](https://github.com/Tzking/qishui-wallpaper-harmonyos/releases/latest) · [设计与实现细节](docs/v2-services.md)

## 主要功能

- **发现和分类**：自适应瀑布流、官网搜索、按类别浏览和分页。
- **沉浸预览**：一屏一张，上下滑动换图；横竖图等比完整显示。实际清晰度取决于公开预览源。
- **收藏和下载**：本地收藏独立于官网收藏；已保存的文件可在下载页预览、管理或导出。
- **官网账号**：沿用应用内的官网登录会话。在网站服务打开「个人信息」后点「完成」，应用会尝试同步官网显示的图片和视频余额；无法确认时不推算数值。

## 技术栈

| 层次 | 技术 | 职责 |
| --- | --- | --- |
| 应用与界面 | HarmonyOS Stage、ArkTS、ArkUI | 原生导航、`WaterFlow` 瀑布流、纵向 `Swiper` 预览 |
| 网站接入 | ArkWeb | 维持官网会话，读取可见页面信息，执行官网正常浏览与授权流程 |
| 图片与本地数据 | Network Kit、Image Kit、Preferences、Core File Kit | 公开图片请求与解码、本地收藏和设置、下载文件管理 |
| 构建与测试 | DevEco Studio、Hvigor、Node.js 24 | 编译 HAP，运行不依赖第三方测试框架的主机回归 |

## 实现原理

```text
官网页面与登录会话（ArkWeb）
  ├─ 读取公开页面 → 遍历卡片、频道和搜索结果 → ArkUI 瀑布流与预览
  └─ 用户点下载原图 → 核对当前壁纸 → 官网授权 → 下载委托 → 本地文件

应用本地：收藏、设置、缩略图缓存与下载文件管理
```

1. **原生界面与网页会话分工。** 原生页面负责操作和渲染，ArkWeb 通过官网公开 DOM 读取标题、缩略图和分辨率；切频道、搜索和分页沿用官网页面上的正常操作，不重建网站私有 API。
2. **预览保留来源顺序。** 点开图片时，从当前列表取得有界快照，纵向分页在其中换图。公开预览通过有界解码加载，旧页面的异步结果不应覆盖当前选择；提高解码上限不等于取得高清源图。
3. **下载由官网授权，客户端负责保存。** 不从缩略图地址猜原图，不用缓存链接替代授权。ArkWeb 下载委托报告结束后，应用核验文件并从临时路径移到最终位置，才在下载列表显示完成。
4. **本地数据不冒充云端数据。** 原生收藏和外观设置保存在本机；官网账号与云收藏由官网管理。官网页面结构变化可能影响读取，远程内容不保证可离线浏览。

## 构建与运行

- 使用 DevEco Studio 打开项目根目录，配置 HarmonyOS SDK；最低兼容 **HarmonyOS 5.0.0 / API 12**。
- 在 DevEco Studio 配置签名，连接鸿蒙手机或模拟器，运行 `entry`。Release 提供的 HAP **未签名**；覆盖已有安装要使用原签名。
- Windows 命令行构建：将 `DEVECO_HOME` 设置为本机 DevEco Studio 的安装路径，使用 Node.js 24：

```powershell
node --test tools/test-*.mjs
node tools/build.mjs --release
```

默认输出：`entry/build/default/outputs/default/entry-default-unsigned.hap`。主机回归不代替设备验收；历史记录见[验证文档](docs/VALIDATION.md)，版本变更见 [GitHub Releases](https://github.com/Tzking/qishui-wallpaper-harmonyos/releases)。

## 开源许可

项目原创代码与原创素材采用 [Apache License 2.0](LICENSE)。官网名称、标识、图片和视频等第三方内容不在该许可范围内，详见 [NOTICE](NOTICE)。
