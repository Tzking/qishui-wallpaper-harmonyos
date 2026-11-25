# 第二版验证记录

记录起始日期：2026-11-24（Asia/Hong_Kong）。当前开发版本：2.3.0 / versionCode 2003000；包名：`com.qishui.wallpaper`。当前设备已安装 2.2.6，尚未安装本轮 2.3.0；下文旧版本段落保留当时的历史证据与待验收状态，不代表本轮状态。

## 2.3.0 回归与设备验收边界（2026-11-26）

应用元数据已更新为 **2.3.0 / 2003000**；PublicImageLoader、OriginalFileDownload 的明确应用 UA 及两项 UA 断言已同步 2.3.0。本轮已实现导航、分类原生映射、视频预览与浏览会话重构。最终 17 文件纯 Node 可移植回归套件 **259/259 通过，0 失败、0 取消、0 跳过，3798.5114ms**。源码 ZIP 运行正式套件无需浏览器、Playwright 或研究目录；真实浏览器 13 阶段探针为独立 ignored 研究证据，不计入正式套件。

最终 release 构建 **SUCCESSFUL，4.382s，launcher 退出码 0**，CompileArkTS、PackageHap 与 PackingCheck 通过。HAP 元数据已核验 **2.3.0 / 2003000 / debug=false**；`ets/modules.abc` 为 **421,420 字节**，未签名 HAP 为 **429,375 字节**，SHA-256 为 `50a32b10669f697e98f20747ed0957c205f65ef7909ab9ab543dbaebe03475f0`。此次已重新编译最后的 poster 观察修订，并复制后复核交付 HAP；此前 5.230s 构建的旧产物校验值不适用于本次交付。HAP 链接已提供用户，待同签覆盖安装。

本轮设备验收范围：

- 普通与高版本底栏均为“发现 / 分类 / 下载 / 我的”；“我的 → 本地收藏”打开原生收藏，收藏搜索、筛选、详情、返回与旧记录保留正常。
- 分类来源为官网 `/discover` 分类页签的“视频 / 手机壁纸 / 厂商 / 电脑壁纸”；真实 `/category` 页面动态细分、推荐/最新/热门排序、加载失败重试及无限滚动均需覆盖。切分类或排序丢弃迟到结果，旧卡片不冒充新结果。
- 发现页手机壁纸、电脑壁纸、头像逐一验证；频道 prepare=false 时继续准备，不将 selected 标签变化当作卡片已更新，匹配/加载/空态有明确反馈。
- 旧整批刷新根因是 Home 每轮将 valid 放前、SiteCatalog 只抽取最后 300 条，导致 ID 前缀改变并触发 DataSource 的 onDataReloaded；前台账号同步默认 controller.refresh() 又重置共享官网频道及分页。按频道/查询隔离的 CatalogSession 应首次实时替换缓存一次，后续稳定更新并追加；活跃列表 cap 2000 不裁头，持久化缓存 cap 500 不改变活跃列表。需覆盖连续分页、超过 300/500 条、切频道返回、搜索与分类隔离。
- 返回前台只读账号，不重载共享网页；显式手动刷新暂停采集、失效旧任务，恢复当前数据集。原图准备、官网服务与账号刷新交错时不得把其他页面结果并入当前会话。
- 保留后台原图下载、下载管理、高清预览、真实头像、默认汽水红及下载页沉浸背景；回归测试不替代设备交互验证。

分类服务 SiteDiscovery 的实际生成脚本已在真实匿名浏览器完成 **13 阶段 PASS**：四组首项和“查看全部”捕获官网实际路由；手机“风景 → 大海”细分、“最新”排序、宽屏频道，以及批量入口、单项勾选、全选、取消均使用公共 DOM 和正常控件。全程保持 1 个页面，无 popup 泄漏；未点击正式下载，未执行消耗额度的真实批量下载，未推测 ZIP 或宣称整批完成。证据位于研究目录 `site-discovery-live-227.json`，这证明官网映射脚本可运行，不代替 ArkWeb 或新 HAP 实机验收。

分类模块已补齐 route/snapshot/前 2000 条 items/scrollOffset 保存、sameURL 返回不重新导航、正常关闭详情与 resumeKey 重读；根背景透明，图片左下角显示站点分辨率。批量观察固定 180 秒总截止、15 秒未开始截止，识别 serial 未增加时的 attempt start failure，4 秒静默仅反馈“已保存文件”。`test-category-page.mjs` **5/5 通过**，覆盖实际组件生命周期、稳定追加、2000 条不裁头、固定截止与状态行为。正式 `test-site-discovery.mjs` 已改为纯 Node 标准库测试，**24/24 通过**，不依赖研究目录或 Playwright，源码 ZIP 可复现；真实浏览器探针仍为 ignored 研究证据，不计入正式套件。OriginalSource 已支持恢复 `/category` 原路由并正常分页找回旧分类图，相关原图与搜索回归 **59/59 通过**。上述为各自范围的验证结果，最终完整套件以本节开头的 259/259 为准。

NativeVideoPreview 与 SiteVideo 已实现真实媒体定位和原生视频预览，下载列表支持本地已保存 MP4 的原生播放。视频来源恢复只接受合法官网 `/category` 且 kind 为 video 的原路由，当前页面无匹配时才导航；公开 DOM 就绪后最多 10 页、24 秒找回精确 poster，不按标题替代，取消或新路由立即停止。本地 MP4 不解析网页。原生播放器同时观察 poster 变化以隔离切换后的旧媒体。

已执行 `node --test tools/test-public-images.mjs tools/test-original-file.mjs`，**23/23 通过，0 失败、0 取消、0 跳过，81.7328ms**，包括 2.3.0 两项真实应用 UA 断言。这是限定图片服务回归，完整集成结果见本节开头。

主 agent 在真实 Edge 窄视口 **366 × 655** 执行实际 SiteCatalog 生成脚本：手机壁纸取得 25 条；电脑和头像点击后即刻仍为旧 selected 时 `matched=false`，400ms 后分别取得 22、25 条且 `matched=true`。进一步分页中电脑壁纸从 28 条可见有效卡片到 47 条，新增 ID 26 个；头像从 28 到 45，新增 ID 25 个，均 `matched=true / loading=false / hasMore=true`，类别未混入其他频道。可见数量与新增 ID 不等，是部分旧图片加载失败后未进入本次可见有效集合；稳定会话应保留已见旧项。证据保存在研究目录的 `home-channel-live-227.json` 和 `catalog-paging-live-230.json`；这是真实官网浏览器证据，SDK、HAP 与 ArkWeb 的最终行为需另验。

主 agent 最新核对设备安装版本为 **2.2.6**；上轮 2.2.5 仅确认实际头像、已登录及默认红色迁移显示，后台无切页下载、多选删除、高清手势尚未实机确认。2.2.6 安装状态不代表上述交互已验收，也不证明 2.3.0 已安装。本轮 UI guard 的 focus metadata 显示壁纸应用不在前台，因此未触控；未清应用数据或删除原照片。

## 2.2.6 修订与验证范围（2026-11-25，历史）

版本元数据和两项网络 UA 及其测试断言已同步 **2.2.6 / 2002006**。下载页根 Column 改透明以沿用 Home 渐变；操作按钮采用 40vp 高、20vp 圆角和 accentWash 背景，底部留白放入 List 尾部 footer，不缩短整个 Column。Home 自适应和主题模式按钮内边距改为 4vp。搜索忙碌按钮移除 enabled 禁用，保留任务 guard 并立即 toast，不导航、不丢草稿；右侧刷新以 catalogLoading 显示 spinner 和即时“正在刷新”提示；空白搜索提示；键盘提交优先读取 API11 起提供的 SubmitEvent.text，再回退 keyword。

最终完整 13 文件回归 **194/194 通过，0 失败、0 取消、0 跳过，3752.2332ms**。release 完整构建 **SUCCESSFUL，6.143s，launcher 退出码 0**，CompileArkTS、PackageHap 与 PackingCheck 通过。HAP 内 module.json 已验 `2.2.6 / 2002006 / debug=false`，`ets/modules.abc` 为 **303,480 字节**，未签名 HAP 为 **311,435 字节**，SHA-256 为 `92b2abf01ee110e9db65580867b7c2bf66e34020f49ce15b9bfcbf4ca86e99c7`。

目前无 2.2.6 实机验收证据。下载沉浸背景、胶囊按钮和自适应/主题文字显示，以及正常空闲搜索命中或服务器结果仍待覆盖安装后验证；本轮未声称在设备复现正常搜索成功。

当前设备已安装 2.2.5。最新“我的”实机截图确认实际头像显示、已登录、默认红 **#FF2442** 已迁移并显示；此证据仅覆盖这些显示状态。后台原图无切页、多选删除和高清手势仍待主 agent 实测，不从头像或配色截图推断通过。

## 2.2.5 验证与待验收范围（2026-11-25，历史）

版本元数据及 PublicImageLoader、OriginalFileDownload 的明确应用 UA 已更新为 2.2.5，对应 UA 测试断言同步。主 agent 在组件 SDK 编译兼容修复后统一执行完整 13 文件回归：**188/188 通过，0 失败、0 取消、0 跳过，4633.7857ms**。Node 测试执行真实去类型方法与脚本，SDK、DOM 和 ArkUI 边界使用模拟，不替代实机验证。

最终 release 的 ArkTS、PackageHap 与 PackingCheck 均成功，完整构建 **SUCCESSFUL，15.948s**；随后增量构建复验 **SUCCESSFUL，3.312s，退出码 0**。HAP 内 module.json 已核查 `versionName=2.2.5 / versionCode=2002005 / debug=false`，`ets/modules.abc` 为 **301,348 字节**，未签名 HAP 为 **309,303 字节**，SHA-256 为 `3a43c2713dc91d065a1c52101f24a25022e9d0ea4f1167610108c0cb76821616`。2.2.5 现已签装，实际头像、已登录状态与默认红色迁移已获最新“我的”截图证据；后台下载、多选删除及高清手势仍待实测。

### 已知实机基础证据

2.2.4 已在设备通过原生登录、重启会话保持、原图自动下载（下载列表由 6 条增至 7 条）和本地预览。这支持继续采用官网正常授权 Blob → WebDownloadDelegate → 本地文件的基础链路；不证明 2.2.5 的后台无切页、多选删除及高清手势已通过设备验收；实际头像与默认红色迁移已有另行截图证据。

### 2.2.5 设备验收口径

- 正常原图准备与下载保持原生页面；仅真实 delegate 成功且本地 rename 成功才显示完成，文件保持原始字节。网络/准备失败、登录、验证码、额度等情况只给原生提示和手动打开官网入口，不自动展示网站，不重复触发可能计次的准备动作。
- 下载列表编辑、长按多选、全选、取消和确认删除；全部成功与部分失败均给准确反馈，失败项保留选中。只删除本地 `wallpapers` 目录直接包含的普通已完成文件；`lstat` 拒绝符号链接、目录、临时文件和路径逃逸，只删除用户确认选择的应用内下载文件，不影响已导出的副本、收藏记录或其他目录照片。
- 独立高清预览读取本地原文件，检查加载/失败重试/尺寸、1–5 倍双指缩放、双击 2 倍/复位和放大拖动；退出后资源释放，不重新编码或写回原文件。
- “我的”显示实际公开账号头像，明确应用 UA 加载图片字节；检查不可信 CDN 拒绝、账号切换、同账号 URL 变化和迟到任务不会串号，加载失败有原生回退。
- 默认色来自官网 384 × 384 [logo](https://qishuibizhi.com/logo.png)：RGB(255, 36, 66) / **#FF2442**。检查无设置默认红、旧默认蓝迁移红、用户自定义色保留、鸿蒙蓝仍可选，以及导航/按钮/网站服务配色同步。
- 使用原签名覆盖升级，不卸载或清除数据；检查原收藏、设置、下载与历史保留，深浅主题、返回与系统导出。2.2.4 旧截图和 Node 模拟测试不能代替以上新版设备检查。

## 2.2.4 真实会话取证与修正（2026-11-25，历史）

### 同设备账号证据

用户已签装的 2.2.3 diagnostic 包含 debug 与 UTF-8 文件名修复。通过 HDC/CDP 在真实官网认证会话检查到登录后的入口为 `header.header > div.header-inner > button.header-account.header-account-avatar[type=button]`，具有 `aria-label="查看 用户名 的账号信息"` 与 `aria-haspopup="dialog"`；文档不记录实际用户名。移动布局中按钮 `display:none`，header 和 menu-toggle 可见。旧脚本只查 `a.header-account`，因此官网登录后原生状态仍可为 unknown。

最新版 SiteAccount 生成脚本已在同设备、同认证会话执行，返回 `signedIn / public-header-user / hasName=true`。该证据来自公开账号 DOM，未读取 Cookie、token、密码、手机号或浏览器存储；它证明脚本识别修正有效，尚不证明 2.2.4 原生账号面板、关闭网站后的同步或重启保持已通过。

### 官网两阶段下载与真实委托

真实网站当前为首次“下载壁纸”准备，就绪后同一主按钮变“下载图片”，旁边为“打开原文件”；旧实现只等 `.detail-save-options` 内“下载文件”，并在约 2.4 秒将准备动作误当成功。OriginalSource 现兼容新主按钮与旧二级“下载文件”，最多等待 90 秒；准备仅点击一次，通过下载 serial 和真实 delegate 确认进展，不因 JavaScript 超时重新点击可能消耗额度的按钮。

已在已登录设备同一 WebView/CDP 正常点击一次准备，准备就绪后点击一次“下载图片”。WebDownloadDelegate 成功，原生下载列表新增 `汽水壁纸-36623.jpg`，显示约 1.4 MB，并有可解码缩略图。这是诊断会话上的官网按钮和原生委托落盘证据；不是 2.2.4 原生“下载原图”整合入口已安装通过的结论。本机 ignored 研究目录保存官网保存与原生下载列表截图，仅作取证参考，未随源码或发布包分发。

### 原生链路、缓存与文件名修正

此前首次原生下载失败确认发生在定位阶段，未发出下载请求。旧合并逻辑把缓存排在本次官网结果前，总量上限 500 条，存在旧项挤掉当前结果的风险；不能据此认定设备恰有 500 条缓存，也不能将缓存作为所有下载失败的唯一根因。现改为官网当前有效条目优先，旧缓存去重后追加，总计最多 500 条，本地收藏保留。

fresh search 曾由原生直接取得 `detail-progressive-full` 后进入官网回退，说明 `image.preview` 可显示不能证明已获原图下载许可。Home 现统一先匹配同一图片再走官网权限下载链，不再信任旧 `originalUrl`、不将 preview 写入收藏 `originalUrl`；触发动作不报告完成，只有 `onDownloadFinish` 才完成。

文件名标题由 120 个 JavaScript 字符改为 UTF-8 最多 200 字节，为时间戳、扩展名和 `.part` 保留 55 字节，以符合 NAME_MAX 255 字节；按 Unicode 码点截断，保留 emoji 完整。EntryAbility 仅在 `app.debug=true` 时启用 Web 调试，release 关闭；安全日志不输出地址或凭据。APK 加固与安全 API 结论沿用，未声称恢复私有协议。

### 最终验证与同签安装验收

2.2.4 整合后完整十文件回归套件退出 0，全套回归通过。`node tools/build.mjs --release` 退出 0，ArkTS、HAP 打包及 PackingCheck 成功。最终 release 元数据已核查：versionCode 2002004、versionName 2.2.4、debug=false；`ets/modules.abc` 为 244,444 字节，`entry/build/default/outputs/default/entry-default-unsigned.hap` 为 252,399 字节。这些构建结果不替代同签覆盖安装验收。

用户仍需以原签名覆盖安装 2.2.4，不卸载、不清数据，验证：官网登录后返回原生账号面板、手动刷新和重启会话；推荐/搜索/旧收藏的原生原图入口均匹配正确图片并遵循官网权限；准备阶段不误报完成、失败与额度反馈可见；下载列表的真实文件、缩略图与系统导出；长中文/emoji 文件名；缓存更新及收藏保留。导航、角标与最终像素布局亦不能由脚本或旧截图代替验收。

## 2.2.3 账号与下载链路修复（2026-11-25，历史）

导航底边距由 safeBottom + 20vp 调至 +35vp，即相对 2.2.2 再上移 15vp；54vp 高度不变，footer 从 safeBottom + 91vp 调至 +106vp，保持 17vp 净空。卡片使用外层 TopEnd、内层 BottomStart 的嵌套 Stack，使尺寸标签实际位于预览图左下角；收藏位于右上角。没有把 Text.align 当成父容器定位，尺寸标签不写入文件。

### 登录证据和修复

412px 官网公开 DOM 中，桌面 header 账号链接 display:none，移动副本只在菜单打开时存在。旧脚本在菜单关闭时稳定返回 unknown。修复后在真实 Edge 执行生成脚本，412px 菜单关闭/打开/再次关闭、1024px 菜单关闭均返回 guest。响应式例外限定可见 header + 可见菜单开关 + 精确直系账号节点及官方链接/语义；隐藏祖先、缺失标记和矛盾证据继续返回 unknown。

Home.openAccount 保存登录 URL；WebPortal 的 prop watcher 与 control.navigate 共用 requestNavigation，在未附着时保留最后合法目标，主 onControllerAttached 绑定下载委托后调用 loadUrl 并清空目标。popup attach 不消费、重复 attach 不重放、销毁后不重放。网站服务可见时每 2 秒检查公共账号 DOM，120 秒截止；SPA history 更新重启观察并失效旧读，隐藏/销毁清定时器，避免旧 guest 覆盖新状态。重复或嵌套 windowNew 显式 setWebController(null)，而非留下未绑定 handler。

### APK 与下载证据

用户提供 APK 确认为 com.ruoshui.qs 1.5.9 (15900)，爱加密壳使业务方法静态指令只剩 return-void/零填充。可确认账户 token/手机号模型、独立 thumbUrl/largeUrl、下载记录与额度文案；不能确认认证头、密码处理或请求签名。未实现猜测的 Android 登录协议；未复制内置密钥；未使用 Python。详情及公开证据见 [研究结论](APK-AND-WEBSITE-ANALYSIS.md)。

官网正常桌面点击首次下载只需一次：security/request 200 → CDN GET 200 → Blob 浏览器下载事件。公开移动代码还有准备后“下载文件”分支。请求使用官网安全封装，裸 fetch(ticket) 不等价于正常按钮。本版回退最多点击一次首次动作，再检查文件按钮，防止重复计次；提交不视为落盘，完成由真实下载服务/委托确认。SDK 和官方文档没有明确说明 Blob 支持边界，需设备测试，不能以 Edge 成功代替 ArkWeb。

公开原图定位不再等待 WebView 解码成功。仍核对当前壁纸、明确 full-image URL、可见性与有效站点尺寸；已解码时核验自然尺寸。pending 切图使用新 src，避免前一张残留 currentSrc。两个官网公开链接以应用 UA、不带 Cookie/Referer/Authorization 正常 GET 均 HTTP200：

| 图片 | 站点/自然尺寸 | 响应 MIME / 实际魔数 | 字节 |
| --- | --- | --- | ---: |
| [V2S12W2XTmOn7D7.jpeg](https://a-ho-img.dtstatic.com/uploads/blog_hw/202609/25/V2S12W2XTmOn7D7.jpeg) | 1024 × 2272 | image/jpeg / JPEG | 1,421,218 |
| [lGSV3d3ZSxQ76Wg.png](https://a-ho-img.dtstatic.com/uploads/blog_hw/202611/25/lGSV3d3ZSxQ76Wg.png) | 1440 × 3200 | image/png / JPEG | 2,279,600 |

第二张证明扩展名/MIME 可能与实际格式不同，现有魔数命名兼容保留。这些是桌面网络证据，不是设备 NetworkKit 结论。

### 最终验证与设备待验收

完整九组 **133/133 回归通过，0 失败，约 3.662 秒**：13 持久化、6 数据源、11 公开图片、23 账号、8 导航、12 原图文件、30 原图来源与 Home 集成、9 搜索、21 Home 搜索。测试执行实际去类型 ArkTS 方法与生成脚本；SDK、DOM、ArkUI 和时钟部分为模拟。新增未附着意图/实际 attached 回调、responsive 与隐藏祖先、SPA 旧读隔离与观察截止、pending URL/残留 currentSrc、桌面初次动作只点击一次、移动延迟文件按钮等测试。

最终构建退出 0，BUILD SUCCESSFUL in 6 s 964 ms，ArkTS、HAP 与 PackingCheck 通过。保留已有 API 兼容性、异常处理、deprecated 和 unsigned 签名警告。包名/vendor、存储目录和现有设置保持兼容。

未安装、卸载或清理设备。用户需用原签名覆盖安装并验收：导航再上移及末项无遮挡；普通/紧凑/详情的左下尺寸和右上收藏；冷启动立刻进入登录、真实验证码/登录、返回原生页/刷新/重启账号；公开与旧收藏原图、官网权限反馈、Blob 委托、下载页与系统导出。没有真实账户、目标设备 Blob 委托或本版像素布局的完成结论。

## 2.2.2 鸿蒙蓝与图上尺寸（2026-11-25，历史）

版本 2.2.2 / 2002002，保留包名 com.qishui.wallpaper 和 vendor qishui。默认 AppSettings、NavigationShellOptions、WebPortal、颜色输入均改为 #0A59F7；设置首个预设为鸿蒙蓝，旧青色仍可选择。PreferencesStore 沿用合法用户配色，不修改本地收藏、下载或账号数据。

Home.ResolutionBadge 被卡片与详情预览复用；检查宽高为有限正数后显示 width × height，白字 #FFFFFF、底色 #99000000、圆角 8vp、内边距 8/4vp、图边距 10vp，最大宽度 80% 且单行省略。尺寸未知或异常时无标签。HitTestMode.None 允许事件传至预览图；收藏按钮独立置于右上方。普通卡片、紧凑卡片、搜索与本地收藏均走同一 builder。详情预览仍使用 ImageFit.Contain 保留完整构图，原图及保存预览流程没有改变；界面叠层不会写入图片文件。分辨率来源沿用站点元数据/原有图片尺寸回退，标签并不证明原图已下载或自然尺寸已核验。

完整九组回归 **120/120 通过，0 失败**，沿用实际服务与 Home 方法执行，强化默认设置存储读取为 #0A59F7 的断言；现有自定义色持久化、导航同步、公开图片和原图下载、搜索仍通过。布局叠层没有新增仅匹配源码的镜像测试。最终 ArkTS 编译、HAP 与 PackingCheck 成功，BUILD SUCCESSFUL in 5 s 369 ms；提示仍为已有 API/异常处理与未配置签名警告。

本轮未安装或操作真机，测试模拟不证明最终像素布局。待同签名覆盖安装验收：无设置时默认鸿蒙蓝、已有自定义色保持、选择首个预设；深浅主题与 1–3 列、紧凑模式、横竖屏下尺寸清晰/未知隐藏；标签区域仍可打开详情，右上角收藏可点击，详情完整预览可见且保存文件无标签水印。

## 2.2.1 导航与搜索验证（2026-11-25，历史）

包名仍为 com.qishui.wallpaper，versionName 2.2.1、versionCode 2002001。没有安装、卸载或清除设备数据，原有收藏、设置、下载及签名身份保持兼容。

### 实现与公开网页证据

导航统一使用 NavigationLayout：54vp 栏高、safeBottom + 20vp 底边距、17vp 滚动末项净空；相对 2.2.0 上移 15vp，footer 为 safeBottom + 91vp。高版本 HdsTabs 与普通回退均引用同一几何，安全区只计算一次；键盘显示时隐藏浮栏并用 12vp 末端留白，保留已有观察代理传递。

匿名浏览器访问 [官网公开搜索](https://qishuibizhi.com/search?word=%E9%A3%8E%E6%99%AF)，实际 DOM 的默认“全部”页签是聚合预览：48 张卡且没有继续分页。通过可见 .source-tabs button[role=tab] 的“图片”切换完整 feed，实际 .wallpaper-card 18 张；执行现有公共滚动脚本后增为 34 张，.load-more 文本为“继续向下浏览”。本轮直接在页面执行生成的 SiteSearch.prepareScript / extractionScript 验证，切换后 hasMore=true、empty=false、loading=false；公开可见有效 img 抽取数随站点坏图占位变化，抽取层不伪造缺图卡。没有请求私有接口、读取 React 状态、浏览器存储或凭据。

初始 SSR 的 feed-empty 可能显示“暂无搜索结果”，随后才出现真实结果；内容加载使用 feed-initial-loading / feed-grid 的 aria-busy，不能将 header 账号忙状态误作内容加载。服务屏蔽尚未切换的聚合预览，Home 要求准备成功、官方搜索路由与唯一 word 完全匹配；无结果必须连续稳定至少 6 秒，中间加载或异常均清零计时。单次桥接有 1.8 秒上限并有界重试，失败单独显示重试，不据此声称无结果。

搜索结果与首页缓存分离，不额外按标题或推荐频道二次过滤；收藏仍在本机即时匹配。generation 在提交、频道切换和刷新时更新，旧异步结果不得写入新查询、重置新空态时间或清理新定时器。关闭网站、原图成功/失败后恢复已提交查询；搜索来源的收藏也能先选完整图片页签再分页定位同一张原图。

### 最终检查与设备验收

完整回归 **120/120 通过、0 失败**：13 项持久化、6 项数据源、11 项缩略图/预览、16 项账号、8 项导航、12 项原图文件、24 项原图来源与 Home 原有集成、9 项搜索公开 DOM、21 项 Home 搜索集成。测试执行实际 ArkTS 去类型方法与生成脚本，ArkUI、WebView、SDK 存储和时钟边界为模拟；不替代目标鸿蒙设备验收。

最终构建退出码 0，BUILD SUCCESSFUL in 4 s 835 ms；ArkTS、HAP 打包和 PackingCheck 通过，保留原有 API 兼容性/异常处理与 unsigned 签名提示。新包仍为未签名 HAP，用户使用原签名覆盖升级，勿卸载或清除数据。设备待验收：导航位置与点击、深浅主题/横竖屏/键盘；中文搜索与连续切词、清空返回、分页与断网重试；收藏本地筛选及切换页签/系统返回；搜索卡片收藏、原图下载、网站关闭和重启后数据保持。未使用历史设备截图作为 2.2.1 运行结论。

## 2.2.0 原图、账号与界面验证（2026-11-25，历史）

本轮针对“获取原图只提示网站操作”“关闭登录页面或刷新后误报未登录”与界面反馈做集成修订。包名仍为 com.qishui.wallpaper，versionCode 升至 2002000，原有设置、收藏和下载目录兼容；没有安装、卸载或清除设备数据。

### 原图来源与下载证据

匿名浏览器正常操作 [官网](https://qishuibizhi.com/) 公开卡片，确认 dialog.detail-modal 中 detail-progressive-full 的 currentSrc、自然尺寸和 detail-meta 标注一致。detail-position 显示 1 / 29，29 个 detail-thumbnail 中只有当前按钮 aria-current=true；此公开标识在全图加载、缩略占位图移除后仍保留。Huaban 查看器可能在 hbimg.huabanimg.com 与 gd-hbimg.huaban.com 之间正常回退，只有这对已观察主机在身份比较时归一，实际下载 URL 不改写。查询参数中的图片 ID 保留，仅已知尺寸/格式变换用于身份比较。

下载准备后的主按钮是“分享”，实际文件按钮是 detail-save-options 内的“下载文件”。代码精确区分准备与文件下载，未把分享误作下载。真实官网搜索表单提交风景进入 /search?word=%E9%A3%8E%E6%99%AF，正常得到卡片；旧收藏使用此公开路由恢复，始终核对缩略图身份，不能仅凭标题认图。定位预算 24 秒，单次脚本另有限时 1.8 秒；已匹配但全图未就绪时有界回退至官网授权操作。原图准备期间暂停原生目录采集及手动账号刷新，结束后恢复原频道。

OriginalFileDownload 使用真实应用 UA、仅 Accept 与 User-Agent 请求头匿名获取精确已显示的公开原图 URL，64MiB / 90 秒上限，受支持图片 MIME + 魔数验证，原字节流式写入和 .part 原子改名；AVIF/HEIC/HEIF 验证 ftyp 品牌。失败清理，HTML/未知格式不保存为图片。真实 CDN 存在 image/jpeg 响应头配 PNG 字节的情况，因此对 JPEG/PNG/WebP/GIF 以已验证魔数确定扩展名，不重新编码；容器类型仍要求匹配。实际网络探测与最终回归结果见下文，不将 Node 测试当作设备 NetworkKit 验收。

### 账号与原生界面

WebPortal 的 refreshAccount(true) 等待真实重载 pageEnd，重载期间不发布残留访客 DOM。子窗口关闭先完成当前窗口账号读取与 Cookie 系统保存，再刷新主文档并重读。Home.closePortal 等待 dismiss；关闭详情脚本额外有 500ms 上限，防止网页脚本卡住关闭。未知保留已有登录记录并注明会话待确认，手动刷新实际重载。未读取 Cookie 值、输入框、浏览器存储或私有 React 状态。

更新原生搜索区、卡片、详情操作面板、真实下载反馈和收藏失败回滚；下载列表将底部安全空间置于滚动末端，使正文可继续从悬浮导航后经过。保留 2.1.1 的观察代理修复、单一活动 TabContent、系统材质能力检测及隔离 API23+ 路径，公共 Home 没有新增高版本 API。

### 最终检查

最终完整回归 **86/86 通过、0 失败**，3.614 秒：13 项持久化、6 项数据源、11 项缩略图/预览、16 项账号桥接、5 项导航、12 项原图文件、23 项公开来源与 Home 集成。新增旧收藏字段迁移与重启、原图地址过滤、缓存地址直下/失效重找、保存完成前不报成功、未匹配不保存且可重试，以及关闭脚本 500ms 有界等测试。测试执行真实 ArkTS 转译方法，SDK、DOM 与 ArkUI 边界为模拟。顶部关闭按钮的 finish 回归专门模拟“登录子窗口已登录、主文档仍是旧 guest”：刷新主文档完成前不得触发关闭，完成后必须读到 signedIn；再模拟 Home.onClose 重复 dismiss，确认全链路不发布旧 guest 状态。

最终 `node tools/build.mjs` 退出码 0，`BUILD SUCCESSFUL in 4 s 581 ms`，ArkTS、HAP 打包及 PackingCheck 通过。保留最低 API12 与隔离高版本接口兼容性提示、原有异常/弃用提示和未配置签名警告。

Node v24.14.1 以真实原图 UA、无 Cookie/Referer/Authorization，对 3 个可见公开原图 URL 各一次正常请求，均 HTTP200。最初 Accept 为 image/*；第三张另以原生完整 Accept 列表复核，HTTP、字节与 SHA256 均一致。此为桌面公开网络证据，不是设备 NetworkKit 验收：

| 公开原图 | HTTP / 响应 MIME | 实际格式 | 原始字节数 |
| --- | --- | --- | ---: |
| [202607/22/y9SB313phbeAJJ9.jpg](https://a-ho-img.dtstatic.com/uploads/blog/202607/22/y9SB313phbeAJJ9.jpg) | 200 / image/jpeg | JPEG | 1,459,814 |
| [202207/21/20220721091331_b3236.jpeg](https://a-ho-img.dtstatic.com/uploads/blog/202207/21/20220721091331_b3236.jpeg) | 200 / image/jpeg | JPEG | 1,122,968 |
| [202507/03/gVS2XzXphQLJZA6.jpeg](https://a-ho-img.dtstatic.com/uploads/blog/202507/03/gVS2XzXphQLJZA6.jpeg) | 200 / image/jpeg | PNG | 1,809,923 |

第三张 PNG 的 SHA256 为 a5649a8869a012a102fad1671bc8417231f62691510fa3f5c7ecf63dd48d6b11，原生下载器使用魔数确定 .png，不改 URL、不转码。新增对应故障注入回归验证保存字节不变。

交付 unsigned HAP；请使用原有签名覆盖安装，不卸载、不清数据。需要设备复核：新旧收藏各下载一张原图并导出、失败重试与重启后再次下载；官网登录后关闭页面、手动刷新、返回前台及重启的账号状态；四页首击切换、深浅主题、键盘、安全区和内容穿过浮栏。没有实际账户和新包设备运行结论。

## 2.1.1 导航修订（2026-11-25，历史）

2.1.0 用户报告：导航未沉浸、位置偏高，点击“我的”后再点“发现”才显示“我的”。编译产物证实导出 builder 捕获首次参数对象，后续原生页签与 Home 页面状态脱节。

修订为固定身份的 `@Observed NavigationShellOptions`，子组件用 `@ObjectLink`，通过普通 `NavigationShellContext` 持有模型代理。不能直接把模型作为导出 builder 参数：编译器会插入 `ObservedObject.GetRawObject`，剥掉唯一观察代理；`@ObjectLink` 不会重新包装 raw 对象。普通 holder 的嵌套属性保留代理，aboutToAppear 绑定同一对象，切页与返回更新 index，安全区、窗口宽度、键盘和主题变化均同步。

运行时实现依据：[GetRawObject / ObservedObject](https://raw.githubusercontent.com/openharmony/arkui_ace_engine/master/frameworks/bridge/declarative_frontend/state_mgmt/src/lib/common/observed_object.ts)、[ObjectLink 订阅](https://raw.githubusercontent.com/openharmony/arkui_ace_engine/master/frameworks/bridge/declarative_frontend/state_mgmt/src/lib/partial_update/pu_synced_property_object_nested.ts)、[State 复用观察代理](https://raw.githubusercontent.com/openharmony/arkui_ace_engine/master/frameworks/bridge/declarative_frontend/state_mgmt/src/lib/partial_update/pu_observed_property.ts)。本机最终编译缓存另行核对 holder 传递及 ObjectLink 构造，没有用 Node 模拟替代 ArkUI 编译检查。

SDK common.d.ts:18629–18630 明确 expandSafeArea 不传递父子；18656–18691 明确该接口仅扩展绘制，而 ignoreLayoutSafeArea 可改变布局，matchParent 可同步扩展尺寸。高版本 Entry 改用 matchParent + ignoreLayoutSafeArea(SYSTEM, ALL)，HdsTabs 使用 matchParent + ignoreLayoutSafeArea(SYSTEM, BOTTOM)，底部间距保留一次 safeBottom + 5。仅在已有 API23+ 隔离页面调用；API12 公共页面没有新增高版本接口。保留 barOverlap(true)、活动页唯一挂载及滚动末端 footer；不支持系统沉浸材质时，普通模糊底色 alpha 从 D9 调低至深色 A6 / 浅色 B3。无法从声明证明 HdsTabs 内部默认安全区值，因此不把此修订写成已实测位置结论。

最终回归 **45/45 通过、0 失败**：原有 40 项，加 5 项真实 Home 方法测试（首击我的、连续切页与重复事件、安全区/旋转宽度/键盘/主题、builder holder 的代理保留、返回发现）。测试通过 Node 转译真实方法，仅模拟 ArkUI Watch/GetRawObject/ObjectLink 边界，不是设备 UI 测试。2.1.1 ArkTS、HAP 打包及 PackingCheck 构建成功，首次最终版本完整构建耗时 5 s 160 ms。保留 API12 与隔离高版本接口兼容性提示、原有弃用/异常提示和未签名警告。

交付为 unsigned HAP，使用原有身份同签名覆盖安装，版本号 2.1.1 / 2001001。尚未签装新包：请验证“我的”首击进入、四页来回切换与返回；确认底栏距手势区位置、正文从栏下穿过、末项可露出、输入时收起/关闭后恢复、主题和横竖屏；系统沉浸材质与账号登录仍需设备验证。

## 2.1.0 集成状态与验收边界（历史）

最终集成构建于 2026-11-25 完成：`node tools/build.mjs` 返回退出码 0，`BUILD SUCCESSFUL in 5 s 243 ms`，ArkTS、HAP 打包及 PackingCheck 通过。执行 `node --test tools/test-services.mjs tools/test-wallpaper-data-source.mjs tools/test-public-images.mjs tools/test-account.mjs`，**40/40 通过、0 失败**：11 项持久化、6 项数据源、11 项图片服务、12 项账号桥接。包括旧设置的自适应迁移和手动模式重启恢复、账号正面/访客/未知证据、同源链接、活动弹窗、水合重试、陈旧响应、弹窗替换竞态和等待上限。构建仍有最低 API12 与隔离高版本 HDS 调用的兼容性提示、SDK 异常/弃用提示，以及未配置签名的预期警告。

本版未完成真机验收；旧版截图、旧版 UITest、模拟 SDK 测试和编译成功分别只能支持各自结论，不能替代新版本设备验证。

本次代码改动包括：

- 移除发现页重复大标题。`adaptiveGrid` 默认 true，根据可用宽度与内容类型选择网格列数；保留手动 1–3 列，窄屏限制过密布局。设置恢复、横竖屏与类型切换需要设备复核。
- WaterFlow 使用 footer 提供滚动末端安全空间，正文可从浮栏下方穿过，末项能够继续滚到浮栏上方；页面根正文不再统一扣除底栏高度。键盘时不替换整个 HdsTabs，缩小底栏高度并设透明/隐藏页签；焦点、点击范围和末项遮挡待实机检查。
- 共享 [Home](../entry/src/main/ets/components/Home.ets) 管理单一 WebPortal、原生页面和覆盖层。[普通 Entry](../entry/src/main/ets/pages/Index.ets) 与 [高版本 Entry](../entry/src/main/ets/pages/ImmersiveIndex.ets) 均以真实容器为根并代理 `onBackPress`。
- [EntryAbility](../entry/src/main/ets/entryability/EntryAbility.ets) 使用 `deviceInfo.sdkApiVersion >= 23` 和 `canIUse('SystemCapability.UIDesign.HDSComponent.Core')` 决定 `loadContent` 页面。API12 路径及共享页面不静态导入闭源 UIDesignKit；高页面加载失败回退 Index。高页面内调用 `hdsMaterial.getSystemMaterialTypes()`，包含 `MaterialType.IMMERSIVE` 才使用该材质，材质等级为 `MaterialLevel.ADAPTIVE`；检测失败或不支持时回退常规模糊。`ADAPTIVE` 在这里是等级，不是把能力数组中的其他枚举冒充 IMMERSIVE 支持。
- 保留 HTTP 567 的诚实 UA 策略，本版公开缩略图 UA 为 `QishuiWallpaper/2.1.0 (HarmonyOS; public-thumbnail)`。2.0.2 的四图对照是历史证据，本版尚未重新完成相同设备网络验收。
- 账号设计为同一官方 ArkWeb 会话的登录、注册、密码重置与原生状态桥接。真实账户验收尚未完成，不声称登录成功、退出生效、跨重启会话保持，不推断未观察的会员信息或云端历史。

交付为 unsigned HAP，由用户使用原有签名覆盖安装。验收期间不卸载、不清数据；不同签名不能视为可直接覆盖升级。当前文档不宣称新版已经安装到设备。

### SDK 与官方参考

本机 SDK 为 HarmonyOS 26.0.1 Beta1 / 26.0.1.120。以下声明以本机已安装 SDK 为依据：

| 证据 | 声明与结论 |
| --- | --- |
| [HDS 基础声明](<D:/Softwares/DevEco Studio/sdk/default/hms/ets/api/@hms.hds.hdsBaseComponent.d.ets#L5038-L5046>) | HdsTabs 自 `6.0.0(20)` 提供，子项为 TabContent。 |
| [悬浮样式](<D:/Softwares/DevEco Studio/sdk/default/hms/ets/api/@hms.hds.hdsBaseComponent.d.ets#L5374-L5453>)、[调用方法](<D:/Softwares/DevEco Studio/sdk/default/hms/ets/api/@hms.hds.hdsBaseComponent.d.ets#L5680-L5688>) | `HdsTabsFloatingStyle`、`lightColor`、`systemMaterialEffect` 和 `barFloatingStyle` 自 `6.1.0(23)` 提供。 |
| [内容重叠](<D:/Softwares/DevEco Studio/sdk/default/hms/ets/api/@hms.hds.hdsBaseComponent.d.ets#L5595-L5604>) | `barOverlap(true)` 允许内容与底栏重叠；本版还显式设置 End、横向和 Fixed。 |
| [材质能力](<D:/Softwares/DevEco Studio/sdk/default/hms/ets/api/@hms.hds.hdsMaterial.d.ets#L29-L114>) | `IMMERSIVE = 101`、`MaterialLevel.ADAPTIVE = 10`，`getSystemMaterialTypes(): Array<MaterialType>`；相关声明无 `@systemapi` 或额外权限要求。 |
| [Kit 映射](<D:/Softwares/DevEco Studio/sdk/default/hms/ets/build-tools/ets-loader/kit_configs/@kit.UIDesignKit.json#L655-L657>) | 正常导入 `@kit.UIDesignKit`，SDK 映射到华为声明；无需改 SDK 源文件或使用反射兜底。 |
| [运行时 API 版本](<D:/Softwares/DevEco Studio/sdk/default/openharmony/ets/api/@ohos.deviceInfo.d.ts#L359-L401>)、[版本映射](<D:/Softwares/DevEco Studio/sdk/default/hms/ets/build-tools/ts-checker-hooks/sdkApiVersionMap.json#L10-L16>) | `sdkApiVersion` 直接比较主版本整数 23 或 26；API26 起另有 minor/patch 字段，不使用自造编码。 |
| [公开 OH 材质声明](<D:/Softwares/DevEco Studio/sdk/default/openharmony/ets/api/@ohos.arkui.uiMaterial.d.ts#L19-L32>) | API26 的 `uiMaterial.ImmersiveMaterial` / 通用 `systemMaterial` 与本次 HDS 路径不同，本次没有调用。 |

公开 [OpenHarmony Tabs 文档](https://raw.githubusercontent.com/openharmony/docs/master/zh-cn/application-dev/reference/apis-arkui/arkui-ts/ts-container-tabs.md) 可辅助理解 TabContent、内容重叠及底栏布局，不能代替华为 HDS 的设备效果验收。[官方 OpenHarmony lazy import 文档](https://raw.githubusercontent.com/openharmony/docs/master/zh-cn/application-dev/arkts-utils/arkts-lazy-import.md) 说明 API12 起支持延迟加载，且 API12 工程存在 `compatibleSdkVersionStage` 配置条件；本项目本次没有采用 lazy import，而是通过 EntryAbility 的 `loadContent` 分流隔离高版本页面，因此不引入该配置改造。

### 2.1.0 签名后重点验收

- 同签名覆盖升级，确认本地收藏、设置、缓存及网站会话未因操作被清除。
- API12 或不支持 HDS syscap 的设备走普通页面；API23+ 支持设备走真实 HdsTabs，材质不支持时可用模糊回退；核对实际胶囊光感和手势区。
- 发现页没有重复大标题；窄屏/宽屏/横竖屏的手机壁纸、电脑壁纸、头像自适应列数，以及手动 1–3 列、设置恢复。
- 正文穿过浮栏、WaterFlow 末项完整露出、底栏点击区域与键盘焦点保持；切换四页、详情和 WebPortal 后的系统返回代理。
- 重新验证公开缩略图加载与 HTTP 567 失败提示，不用旧图宣称本版通过。
- 使用用户授权的真实账户测试登录、注册、密码重置、验证码与登录窗口、返回原生页的状态桥接；退出、跨重启保持只有实际执行后才能记录结论。


## 历史构建记录（截至 2.0.2）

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

## 历史无线设备观察与验收边界（2.0.2 调试）

历史观察曾确认设备上的 2.0.0 / 2000000 及旧版深色界面白色手势区；本轮确认用户已升级至 2.0.1 / 2000001，并在解锁后取得上述图片与布局证据。

本轮没有签名、安装、卸载或清除设备数据。临时 `aa attach` 已 detach，3 条 fport 已移除；没有读取 Cookie 或账户存储。交付的 2.0.2 HAP 未签名，尚未安装到真机，需用户以原有签名身份覆盖安装。新导航、沉浸效果和图片显示仍待该版本设备验收，不能从构建成功、Node 回归或匿名网络复测推断已经真机通过。

## 通用签名后设备验收清单

- 手机与平板：安全区、系统栏、底部导航、瀑布流、旋转、长标题、大字体、触摸与系统返回。
- 发现：冷启动加载、三种频道切换、分页、已载入搜索、断网缓存/重试、后台恢复。
- 个性化：系统/浅色/深色切换；系统主题变化响应；预设色及自定义黑、白、浅黄、深蓝；重启恢复；1/2/3 列和紧凑模式。
- 收藏：卡片爱心是否只触发收藏而不误开详情；详情收藏同步；重启、搜索、横竖屏筛选；与网站云收藏分别显示。
- 预览下载：HTTP 图片请求、实际解码和 JPEG 保存、失败提示、沙箱文件预览、导出与取消选择器。
- 网站服务：账号验证码、登录子窗口、Cookie 会话、完成返回原生页面、详情关闭后再次打开。
- 授权原图：普通 HTTPS、Blob 和网站弹窗下载，完成后显示原生列表，文件大小/内容正确；核实 Web Share 分支的实际兼容性。
- 使用第一版相同签名升级后确认原网站会话是否保留；旧网页收藏不会自动变成本地原生收藏。

第二版没有实现直接写入相册、设置系统壁纸、网站云收藏自动同步，或跨会话精确重建全部原图详情。
