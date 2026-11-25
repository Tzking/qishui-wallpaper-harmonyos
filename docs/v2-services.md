# 2.3.0 数据与服务设计

## 2.3.0 导航、分类与浏览会话

版本元数据、PublicImageLoader、OriginalFileDownload 的明确应用 UA 及两项断言已同步 **2.3.0 / 2003000**。导航、分类原生映射、视频预览与会话重构已实现。最终 17 文件纯 Node 回归 **259/259 通过，0 失败、0 取消、0 跳过**，源码 ZIP 可复现且无需浏览器或研究目录；release 与产物证据见 [验证记录](VALIDATION.md)。

底部页签为“发现 / 分类 / 下载 / 我的”；本地收藏改由“我的”原生入口打开，保留 Preferences 存储、搜索、横竖屏筛选和详情。分类跟随官网 `/discover` 分类页签的四组“视频 / 手机壁纸 / 厂商 / 电脑壁纸”，进入真实 `/category` 后动态读取细分与推荐/最新/热门排序，并用官网正常滚动分页，不硬编码假内容或私有接口。

SiteDiscovery 从官网实际公共 DOM 映射四组、分类卡片和“查看全部”路由，并将细分、排序及宽屏频道操作交给官网正常控件。官方批量入口提供单项勾选、全选、取消和授权下载，完成状态只按真实已保存文件观察，不能把动作已提交当作整批完成。真实匿名浏览器的 13 阶段探针已验证路由、细分、排序与选择操作，全程 1 页无 popup 泄漏；未触发正式下载，未验证真实额度下载或 ZIP。

分类模块保留当前 route、snapshot、前 2000 条 items 与 scrollOffset；返回相同 URL 不重新 navigate，只正常关闭详情，resumeKey 可触发恢复后重读。稳定追加达到 2000 条后不裁头；透明根背景沿用 Home，卡片图左下角叠加站点分辨率。OriginalSource 支持恢复 `/category` 原路由并通过官网正常分页找回旧分类图。

批量观察使用固定 180 秒总截止与 15 秒未开始截止，识别 download serial 尚未增加时的 attempt start failure；已开始后的 4 秒静默只汇报“已保存文件”，不声称整个 batch 全部完成。迟到状态不能延长总 deadline。

SiteVideo 读取公开详情中的真实媒体，NativeVideoPreview 使用原生播放器预览；下载列表支持已保存 MP4 原生播放。恢复来源只接受合法官网 `/category` 且 kind 为 video 的 pageUrl；当前无匹配才导航，公开 DOM 就绪后最多 10 页、24 秒按精确 poster 找回，不按标题替代，取消或新路由立即停止。本地 MP4 不解析网页。播放器观察 poster 变化，切换时隔离旧媒体；Node 和编译结果不能推断设备播放效果。

频道准备与提取以明确的 matched、loading、empty、hasMore 协议协作。点击频道后的 selected 标签变化可能早于 cards 替换，prepare=false 不能被忽略；未匹配新频道前不得把旧卡片发布到新频道，电脑壁纸与头像已取得真实公开浏览器的频道切换和分页证据，ArkWeb 与设备交互仍待验收。

既有随机整批刷新根因是 Home 每轮将有效实时结果前置，同时 SiteCatalog 只提取最后 300 条，导致列表 ID 前缀变化、数据源触发 onDataReloaded；返回前台时默认重载网页的账号刷新又使共享频道与分页重置。CatalogSession 按频道与查询隔离：首次有效实时结果替换缓存一次，后续稳定按 ID 更新并追加，活跃列表上限 2000 且不裁头；500 条仅为持久化快照限制，不反向修改活跃列表。达到会话上限时不因新的滚动窗口重排旧项。

常规 onShow 账号同步只读公开状态，不重载网站。显式手动刷新采用事务暂停采集、失效迟到任务，完成后恢复当前频道/查询/分类数据集。原图准备、网站服务和账号操作继续与目录采集协调；后台下载、下载管理、高清预览、真实头像、汽水红及下载沉浸背景的既有能力保留，设备证据需按版本分别确认。

2.2.5 已确认真实头像、已登录与默认红色显示；主 agent 最新核对设备现已安装 2.2.6，尚无后台无切页下载、多选删除、高清手势交互验收结论。2.3.0 尚未安装，不从旧截图或浏览器 DOM 验证推定 HAP 已实机通过。真实 Edge 已验证电脑壁纸、头像的切换等待协议及正常分页，具体数量和边界见验证记录。

## 2.2.6 下载页与操作区修订（历史）

DownloadManager 根 Column 使用透明背景，沿用 Home 渐变；操作按钮统一为 40vp 高、20vp 圆角的 accentWash 胶囊。底部避让留在 List 尾部 footer，不缩短整个 Column。Home 自适应及主题模式按钮内边距为 4vp；搜索忙碌按钮移除 enabled 禁用，保留 guard 并立即提示，不导航、不丢草稿；右侧刷新提供 catalogLoading spinner 和即时提示，空白搜索提示，IME 优先读取 API11 起提供的 SubmitEvent.text、回退 keyword。版本元数据及 PublicImageLoader、OriginalFileDownload 和两项 UA 测试断言同步 **2.2.6 / 2002006**。最终完整 13 文件回归 **194/194 通过，0 失败、0 取消、0 跳过**，release 的 CompileArkTS、PackageHap 与 PackingCheck 成功，产物已核验 `2.2.6 / 2002006 / debug=false`，详见 [验证记录](VALIDATION.md)。2.2.6 尚无实机验收证据，视觉与正常空闲搜索命中/服务器结果仍待签装验证。

当前设备已安装 2.2.5，最新“我的”实机截图确认实际头像显示、已登录，以及默认红 **#FF2442** 已迁移并显示。后台下载、多选删除与高清手势仍待实测，不能由上述截图推断通过。

## 2.2.5 设计与验收边界（历史）

原图继续使用官网正常授权 Blob 链路，同一 ArkWeb 在原生页面后方完成定位、一次准备和下载，不以 preview 或旧 originalUrl 绕过授权。正常流程不展示 portal；无法准备、需登录/验证码、额度等异常返回原生提示与手动打开官网操作，不自动切页。只有真实 WebDownloadDelegate 成功且临时文件原子 rename 成功才发布完成状态；原图不重新编码。原生定位和页面恢复继续隔离过期任务。

DownloadManager 提供编辑、长按多选、全选与确认删除，部分删除失败保留失败项选中。DownloadStore 的删除边界为应用 `wallpapers` 目录的直接普通已完成文件，通过 `lstat` 拒绝符号链接、目录、临时文件与路径逃逸；只删除用户确认选择的应用内下载文件，不影响已导出的副本、收藏记录或其他目录照片。HdImagePreview 独立读取本地原文件，提供加载、失败重试、尺寸、1–5 倍 pinch、双击 2 倍/复位及缩放后拖动，退出释放图片资源，不改写原文件。

SiteAccount 从官网公开 header img 读取用户实际头像；头像来源采用可信 CDN 精确白名单，不能把任意子域后缀匹配视作可信。AccountAvatar 使用 PublicImageLoader 携带明确应用 UA 加载图片 bytes，避免系统 Image 直连默认 UA 被 CDN 拦截；身份、URL 与 generation 共同校验迟到结果，防止账号或图片切换后串号。无可信头像或加载失败时显示原生回退，不以移除头像代替实际头像显示。

默认强调色为汽水红 **#FF2442**，依据官网 384 × 384 [logo](https://qishuibizhi.com/logo.png) 的 RGB(255, 36, 66)。迁移旧默认蓝，保留自定义色和蓝色选项；设置模型、导航与 WebPortal 初始值保持一致。PublicImageLoader 和 OriginalFileDownload 的真实应用 UA 同步 2.2.5；release 必须 `debug=false`。

2.2.4 的原生登录、重启保持、原图自动下载使列表 6→7 及本地预览已实机通过。这些是基础链路证据，不是 2.2.5 新交互验收。组件 SDK 编译兼容修复后，主 agent 统一执行的完整 13 文件回归已 **188/188 通过，0 失败、0 取消、0 跳过**；release 的 ArkTS、PackageHap 与 PackingCheck 均成功，最终产物已核查 `2.2.5 / 2002005 / debug=false`，结果记录于 [验证记录](VALIDATION.md)。2.2.5 现已签装，实际头像、已登录状态及默认红色迁移显示已获截图证据；后台下载、多选删除与高清手势仍待实测。以下保留历史设计，冲突时以本节为准。

## 2.2.4 行为与证据边界（历史）

SiteAccount 同时识别官网旧链接与当前账号按钮。真实认证设备 DOM 为 `header.header > div.header-inner > button.header-account.header-account-avatar[type=button]`，公开语义为 `aria-label="查看 用户名 的账号信息"` 和 `aria-haspopup="dialog"`；移动布局可隐藏该直系副本，但 header/menu-toggle 必须可见，仍拒绝隐藏祖先和矛盾标记。旧版只查 `a.header-account`，故官网登录后可持续 unknown。最新版生成脚本在同设备认证会话返回 `signedIn / public-header-user / hasName=true`，未读取凭据；当前按钮没有可据此臆造的个人主页 href，账号管理只跟随实际公开链接。

Home 的原图入口统一匹配同一图片后走官网权限与下载链路。旧收藏的 `originalUrl`、`detail-progressive-full` 或 `image.preview` 不能证明原图下载授权，不再作为直接保存依据，也不再将 preview 写入收藏的 `originalUrl`。保留旧记录和收藏，但不信任其缓存原图地址。原有 OriginalFileDownload 的 HTTP、格式与原子写入能力不构成当前入口绕过官网授权的理由。

OriginalSource 兼容当前两阶段主按钮：一次“下载壁纸”准备，随后同一按钮变为“下载图片”，旁边的“打开原文件”不点击；也兼容历史 `.detail-save-options` 下“下载文件”。最多等待 90 秒，每次准备最多一次；JavaScript 超时不重新点击额度按钮。下载 serial 与真实 WebDownloadDelegate 用于确认请求与进展；触发准备不报告文件完成，`onDownloadFinish` 后才完成并更新下载列表。此前约 2.4 秒将准备视作成功的行为已修正。

官网当前有效目录条目优先，旧缓存按 ID 去重追加，总量最多 500 条，避免缓存占满后新内容被挤掉；收藏保持。文件标题按 Unicode 码点截断到 UTF-8 最多 200 字节，为时间戳、扩展名及 `.part` 留 55 字节，避免中文/emoji 超出 NAME_MAX 255 字节。EntryAbility 仅在 `app.debug=true` 时开启 Web 调试，release 关闭，日志不输出地址或凭据。

用户已同签安装 2.2.3 diagnostic（debug + UTF-8 文件名修复）。同设备已完成生成账号脚本验证，并在同一已登录 WebView/CDP 只点击一次准备和一次“下载图片”，真实委托完成，原生列表出现约 1.4 MB 的 `汽水壁纸-36623.jpg` 与可解码缩略图。2.2.4 整合包尚未签装，原生账号/原图入口、跨重启与导出仍待验收；整合后完整十文件回归套件退出 0，全套通过；release 构建退出 0，ArkTS 与 PackingCheck 成功，HAP 252,399 字节，module.json 为 2.2.4 / 2002004 / debug=false，见 [验证记录](VALIDATION.md)。[APK 与官网研究](APK-AND-WEBSITE-ANALYSIS.md) 的加固及安全 API 边界不变，未恢复私有协议。

以下版本段落保留历史设计，若与当前行为冲突，以本节为准；历史公开 URL 直下与 preview 持久化说明不再描述当前原生入口。

## 2.2.3 修复（历史）

NavigationLayout.bottomGap 为 35vp；普通与高版本导航同步再上移 15vp，footer 为 safeBottom + 106vp。卡片外层 Stack.TopEnd 放收藏，内层全尺寸 Stack.BottomStart 放图片和尺寸标签，避免将 Text.align 误作父容器定位。

Home.openAccount 经 openPortal 保存目标 URL；WebPortal.requestNavigation 保留未附着时最后合法目标，主 onControllerAttached 完成委托绑定后消费，popup 不消费主导航。serviceVisible 为 true 时每 2 秒有界观察账号，120 秒截止；onRefreshAccessedHistory 重启观察并失效旧代任务，关闭/销毁清理。重复或嵌套弹窗显式 setWebController(null)，避免未绑定 handler 挂住渲染进程。

SiteAccount 对手机隐藏的直系桌面账号副本设严格例外：header 和菜单开关必须可见，链接结构及公开账号语义必须匹配，隐藏祖先或矛盾证据仍返回 unknown。正常可见入口仍优先，不自动打开菜单或读取页面私有状态。

OriginalSource 对明确 full-image URL 不再要求 WebView 完成解码；仍核对当前缩略图、可见元素和站点尺寸，已解码时继续核验自然尺寸。新图 pending 时使用新 src，避免残留 currentSrc。官网首次下载每次最多点击一次，再有界检查二级文件按钮；返回 true 只表示请求已提交，不意味着文件完成。实际落盘才更新完成状态。

[APK 与官网研究](APK-AND-WEBSITE-ANALYSIS.md) 记录样本加固限制、Android/网站后端差异、官网安全封装及 Blob 行为。没有新增猜测 API、复制 APK 密钥或浏览器 Cookie。以下保留历史设计说明，若与本节冲突，以本节为准。

## 2.2.2 外观与图片尺寸叠层（历史）

默认强调色 #0A59F7（鸿蒙蓝）用于 AppSettings、导航模型与 WebPortal 的初始值，颜色输入示例及首个预设一致；PreferencesStore 保留已有合法配色。Home.ResolutionBadge 在卡片与详情 Stack 中复用，使用现有有限正宽高显示尺寸；未知尺寸隐藏。标签单行限制宽度、半透明深底白字并允许点击穿透，卡片收藏按钮置于右上方。普通与紧凑卡片一致，尺寸从下方文案移至图上，不改动图片字节或原图定位。

## 2.2.1 官网搜索与导航几何（历史）

[SiteSearch](../entry/src/main/ets/services/SiteSearch.ets) 将 trim、空白合一及最多 100 个 Unicode 码点的关键词安全编码至官网 /search?word=。只接受官方 HTTPS origin、无 userinfo、精确路径与唯一匹配的 word。prepareScript 通过真实公开“图片”页签切换完整 feed；extractionScript 复用 SiteCatalog 抽卡，并区分 matched、empty、loading、hasMore。聚合预览不作为完整结果，分页仍操作真实滚动。没有私有 API 或浏览器存储依赖。

Home 将输入草稿、提交词与 searchResults 分开；发现页仅在提交时搜索官网，不按当前频道或标题再筛选。收藏沿用本地即时文字与横竖筛选。搜索不写首页缓存；结果按 ID 合并并保留已确认原图地址。单次脚本 1.8 秒超时、有限轮询；真实空态连续至少 6 秒且没有加载/异常才确认，错误展示重试。generation 隔离过期采集和分页回调，旧任务不能清新定时器或新空态起点。页签和系统返回恢复提交词，关闭网站与原图流程返回当前查询，搜索来源的收藏定位同样准备完整图片页签。

NavigationLayout 统一普通/高版本底栏：高度 54vp，底边距 safeBottom + 20vp，相比 2.2.0 上移 15vp；滚动末端为 safeBottom + 91vp，提供 17vp 净空，键盘显示时 12vp。保留观察代理与高版本接口隔离。

## 2.2.0 原图与会话协调（历史，直下与原图地址持久化已由 2.2.4 替换）

[OriginalSource](../entry/src/main/ets/services/OriginalSource.ets) 通过官网正常卡片、频道、分页及公开标题搜索定位资源。检查详情当前 aria-current 缩略图（或完整片条的位置索引），全图已完成并可见、自然尺寸与标注一致才读取 currentSrc。身份比较仅归一已知图片变换和已观察的 Huaban 回退主机；不会把处理后的比较键当下载 URL。完整原图 URL 原样传给下载器，不移除图片参数推测原图；包含签名或凭据参数的资源走官方按钮流程。generation 与有界脚本执行丢弃取消后的迟到结果，整体定位预算 24 秒，单次脚本额外限时 1.8 秒。

[OriginalFileDownload](../entry/src/main/ets/services/OriginalFileDownload.ets) 匿名 requestInStream，最多 64MiB、90 秒总截止、10 秒连接和 20 秒读取超时，不读取浏览器凭据。验证最终 HTTP200、完整长度、受支持的图片 MIME 与魔数，普通栅格格式根据魔数命名，兼容实际 CDN JPEG 头错标 PNG，AVIF/HEIC/HEIF 验证 ftyp 品牌与 MIME。最多暂存 64 字节头，不解码巨大原图；短写补齐，先写 .part，完成原子改名，异常清理且释放并发锁。

Wallpaper 新增 originalUrl，旧记录默认为空。已确认 URL 仅在无查询、片段和 userinfo 的公开 HTTPS 形式下持久化，减少临时参数落盘；当前可见原图的合法公开查询仍原样用于本次文件下载。旧收藏、失效地址从官网恢复并严格核对同一图片，不会因找不到而删除收藏。收藏写入失败回滚 UI，原图元数据更新等待正在进行的收藏操作，避免失败回滚与另一个保存交叉。

Home 原图准备与目录采集、账号手动刷新互斥，完成后恢复当前频道或已提交搜索。WebPortal.refreshAccount(true) 实际重载并等新文档，dismiss 等待弹窗与账号同步；Home.closePortal 等待 dismiss 后才隐藏和导航，附带关闭脚本限时 500ms。unknown 保留已有 signedIn 并注明待确认，显式新文档访客可以正常替换旧状态。

## 运行结构

共享 [Home](../entry/src/main/ets/components/Home.ets) 负责发现频道、WaterFlow 卡片、搜索、详情、本地收藏、下载和设置。普通 [Index](../entry/src/main/ets/pages/Index.ets) 与高版本 [ImmersiveIndex](../entry/src/main/ets/pages/ImmersiveIndex.ets) 为两个 Entry wrapper，以真实容器作为根并保留 `onBackPress` 代理。导航通过 `@BuilderParam navigationShell(context, content)` 注入；内容通过独立 `@BuilderParam` 传递，不在参数对象里把 `CustomBuilder` 当普通函数调用。

一个 `WebPortal` 始终挂载在共享 Home：原生界面显示时，它在后方保持网站会话并处理正常授权原图流程；用户手动进入账号、工具或官网处理异常时，显示同一会话。没有第二个隐藏登录会话，也没有把网页卡片截图当成原生界面。详情由共享 Home 覆盖层处理，高清本地预览由独立 HdImagePreview 组件处理。

`PortalControl` 提供 `evaluate`、`currentUrl`、`refresh`、`navigate` 和 `back`，统一操作主 Web 控制器。新窗口使用独立 ControllerHandler 绑定；主窗口和子窗口共用下载委托。原生页面显示期间才调度目录采集，用户操作网站服务时不抢切网站频道。

## 2.1.1 共享导航观察状态

Home 保留唯一 `@State NavigationShellOptions`，模型使用 `@Observed`。普通 `NavigationShellContext.options` 在 aboutToAppear 绑定该观察代理；导出 builder 接收固定 context，从其 options 属性交给子组件的 `@ObjectLink`。不能直接传模型：编译器会生成 GetRawObject，ObjectLink 收到 raw 后不会自动重新观察。切页/系统返回、设置/系统主题、安全区、窗口宽度、键盘变化均经实际 Home 方法更新同一模型，不在 build 阶段写状态。

高版本入口以 matchParent + ignoreLayoutSafeArea(SYSTEM, ALL) 扩展布局，HdsTabs 以 matchParent + ignoreLayoutSafeArea(SYSTEM, BOTTOM) 对齐底部，浮栏只保留 safeBottom + 5。expandSafeArea 仅扩展绘制，不能据此保证布局到底；新接口仅在原有 API23+ 页面调用。普通模糊回退降低底色不透明度，支持设备仍按真实能力启用系统材质。编译与 45 项回归通过，实机位置、触摸、键盘和材质仍待新包签装确认。

## 2.1.0 自适应布局与悬浮导航

发现页移除重复大标题，直接进入搜索与频道内容。`adaptiveGrid` 默认 true：从窗口宽度扣除左右安全区与内容边距，根据内容类型的目标卡片宽度计算列数；电脑壁纸采用较宽目标，头像采用较窄目标。保留手动 1–3 列，关闭自适应后使用手动值，窄屏限制过密列数。旧设置没有该字段时保留默认 true，合法 boolean 才覆盖默认值。

正文根容器不再统一预留导航条高度；WaterFlow 使用 footer 在滚动末端提供 `safeBottom + 76` 的空间，键盘显示时为 12vp。这样图片滚动时能够经过悬浮胶囊下方，而末项仍有空间滚到导航条上方。最终效果、触摸区域、横竖屏和输入框焦点需要设备验收。

[EntryAbility](../entry/src/main/ets/entryability/EntryAbility.ets) 通过 `deviceInfo.sdkApiVersion >= 23` 和 `canIUse('SystemCapability.UIDesign.HDSComponent.Core')` 选择 `loadContent('pages/ImmersiveIndex')`，否则加载普通 Index；高页面加载失败再次加载普通 Index。闭源 `@kit.UIDesignKit` 静态导入仅位于高版本导航组件，API12 入口与共享 Home 不静态导入该模块。这里使用页面模块加载隔离，不采用反射、伪接口或装饰性的空 Tabs。

高版本 [ImmersiveNavigation](../entry/src/main/ets/components/ImmersiveNavigation.ets) 使用真正的 HdsTabs 承载四个 TabContent，每个 TabContent 仅在自己的 index 活动时调用内容 builder，避免同时创建多个共享数据源的 WaterFlow。显式设置 `BarPosition.End`、`BarMode.Fixed`、`vertical(false)`、`barOverlap(true)` 和 `barFloatingStyle`。调用 `hdsMaterial.getSystemMaterialTypes()`，仅在返回值包含 `MaterialType.IMMERSIVE` 时启用 `systemMaterialEffect`，等级为 `MaterialLevel.ADAPTIVE`，并配置 `lightColor`。检测失败或材质不支持时保留同一组件，用 `MaterialType.NONE` 与常规 `COMPONENT_THIN` 模糊回退。

键盘显示时不替换 HdsTabs 分支：底栏高度设为 0、浮动透明度设为 0、页签隐藏且浮动边距归零，保留活动内容与焦点所在的组件树。SDK 没有 `barVisibility` 声明；高度、透明度与焦点的实际联动仍需在目标设备确认。

本机 SDK 声明中 HdsTabs 自 API20 提供，`barFloatingStyle` / `lightColor` / `systemMaterialEffect` 自 API23 提供；相关 HDS 声明未标记 `@systemapi` 或额外权限。不要把到 `26.0.1` 才出现的 `HdsTabsFloatingStyle.barBackgroundColor` 放入 API23 分支。公开 OpenHarmony API26 的 `uiMaterial.ImmersiveMaterial` / `systemMaterial` 是另一套接口，本次未调用。

[官方 OpenHarmony Tabs 文档](https://raw.githubusercontent.com/openharmony/docs/master/zh-cn/application-dev/reference/apis-arkui/arkui-ts/ts-container-tabs.md) 提供通用布局参考；[官方 lazy import 文档](https://raw.githubusercontent.com/openharmony/docs/master/zh-cn/application-dev/arkts-utils/arkts-lazy-import.md) 说明延迟加载在 API12 起支持并有 API12 配置条件。本项目本次未使用 lazy import，通过 EntryAbility 的 `loadContent` 隔离高页面，保留最低 API12。已核实的本地声明路径、行号与版本依据集中在 [验证记录](VALIDATION.md)。

## 账号会话与原生状态桥接设计

“我的”提供原生账号面板与登录、注册、重置密码、刷新状态入口。`PortalControl.openAccount()` 在现有主控制器打开官网 `/account/login?tab=1`，关闭旧子窗口；注册与重置密码进入官网真实路由。`refreshAccount(reload?: boolean): Promise<AccountProfile>` 与 `WebPortal.onAccountChanged(profile)` 桥接 `unknown/guest/signedIn`、昵称、头像和实际 `profileUrl`。管理账号跟随观察到的官网个人主页链接。

[SiteAccount](../entry/src/main/ets/services/SiteAccount.ets) 只读公开 DOM。历史 [header bundle](https://qishuibizhi.com/_next/static/chunks/2smt-r6ln9c_4.js) 曾渲染个人主页链接；当前设备认证入口为本页开头记录的 `button.header-account.header-account-avatar`。检测兼容真实链接与按钮公开语义，访客需明确登录标记，缺失或矛盾证据保持未知；响应式隐藏副本仅适用严格 header/menu-toggle 例外。profileUrl 仅接受官网 HTTPS、无 userinfo、默认/443 端口；没有实际主页链接时不猜测 URL。2.2.5 原生头像另外接受公开 header img 中通过可信 CDN 精确白名单验证的 HTTPS 地址，并通过 PublicImageLoader 的明确应用 UA 加载 bytes；不可信或加载失败才退回原生人像图标。

页面完成、活动子窗口、手动刷新、关闭前和应用返回前台更新状态。水合检测最多四轮，每轮 JavaScript 最多 500ms、轮间 250ms，代次使导航前的响应失效；关闭子窗口还校验控制器身份，防止异步等待期间关闭新弹窗。`WebCookieManager.saveCookieAsync()` 请求保存会话，关闭时该操作另限 500ms，不读取 Cookie 内容。登录凭据、验证码、错误反馈由官网表单处理；没有读取输入框、浏览器存储或私有页面状态，没有凭空构造退出接口。

2.2.4 已实机通过原生登录与重启保持；2.2.5 实际头像、已登录与默认红色显示已有实机截图，切换账号隔离仍待设备验收。注册、密码重置、登录子窗口和退出需分别实际验证，不从已有会话推断通过，也不推断未观察到的会员信息、云端历史或自动同步效果。

## 2.0.2 安全区与导航（历史）

设备 2.0.1 的 UITest 证据为：屏幕 1280×2832，根 Stack bounds `[0,136][1280,2734]`；ArkUI 自动安全区与已有手动 padding 叠加，导致导航偏高。2.0.2 在根 Stack 使用 `expandSafeArea` 扩展 SYSTEM / CUTOUT 全边，继续由手动 safe padding 安排内容与系统区域的距离。

悬浮导航高度从 70 改为 54vp、底部距离从 `safeBottom + 12` 改为 `safeBottom + 5`，内容底部预留从 94 改为 68vp。视觉采用 `COMPONENT_THIN` 模糊、85% 不透明度主题背景、细亮边及柔和阴影。这些是 API 12 可用效果组合，没有使用或宣称 HarmonyOS 6 专属原生光感 API。2.0.2 尚未签装到真机，最终安全区、触摸范围和视觉效果仍需设备验收。

## 公开内容目录

2.3.0 以本页开头的会话隔离与准备协议为当前设计；下面保留脚本职责说明。`SiteCatalog.ets` 生成在网站同源页面执行的脚本：

- `extractionScript()`：只读公开 DOM，获取真实卡片标题、缩略图、来源 URL、选中频道及站点标注尺寸。
- `categoryScript(name)`：只接受手机壁纸、电脑壁纸、头像，点击 `.home-tabs button[role="tab"]`；已选中的频道直接返回。
- `loadMoreScript()`：滚动 `document.scrollingElement`，触发网站正常的底部加载。
- `openCardScript(thumbnail)`：在同一会话里定位对应公开卡片，点击正常的预览按钮。
- `closeCardScript()`：返回原生页面时关闭站点详情弹层。网站子窗口同时通过 `PortalControl.dismiss` 关闭，避免返回后残留遮罩。

脚本校验 HTTPS 与站点主机，不读取 Cookie、浏览器存储、私有 React 状态或安全接口响应，不生成下载票据。没有独立详情链接时保存真实来源页，不构造虚假详情路由。缩略图 URL 和已加载内容都来自网页公开内容；不在源码中内置假壁纸。

2.3.0 将网页提取批次和原生活跃会话分离：即使 DOM 的本次可见集合发生变化，原生会话仍稳定保留已见卡片并追加新 ID，不再每轮把有效条目前置或按缓存上限裁切。活跃会话最多 2000 条，持久化快照最多 500 条；首页、搜索与分类的频道/查询身份分别隔离。空列表阶段按明确准备、匹配、加载及空态协议做有限重试；断网或采集失败显示缓存/重试入口。发现页搜索使用 SiteSearch 官网完整图片结果；收藏页在本机筛选，搜索和分类结果不混入推荐缓存。

## 模型

`models/Wallpaper.ets` 导出：

- `Wallpaper`：`id`、`title`、`thumbnail`、`url`、`originalUrl`、`category`；`width`、`height` 为站点标注尺寸，缺失时回退图片尺寸。`url` 是公开详情或实际来源页，不是授权原图地址。
- `AppSettings`：默认 `accentColor = '#FF2442'`、`themeMode = 'system'`、`adaptiveGrid = true`、`gridColumns = 2`、`compactMode = false`。`gridColumns` 保留手动选择；默认由自适应模式计算实际列数。

卡片及详情图上叠加已有尺寸元数据；预览图片来自缩略图，保存预览不会生成或替代授权原图，尺寸标签不会写入文件。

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

缓存最多 500 条，收藏没有 500 条限制；单份数据约 4 Mi 码元上限，超限抛错。保存失败通过 Promise 拒绝传回调用方。原生收藏操作采用立即更新界面的方式，持久化失败会恢复原状态并显示提示。

## 下载与文件

`PublicImageLoader` 自 2.0.1 起统一通过 NetworkKit 匿名获取公开缩略图。2.0.2 引入真实应用 UA 修复，当前 2.3.0 保留策略并更新标识为 `User-Agent: QishuiWallpaper/2.3.0 (HarmonyOS; public-thumbnail)`；不添加 Referer、Cookie 或 Authorization，保留 URL 的公开图片变换参数和原主机，不解析或绕过挑战页面。检查 HTTP 200、5 MiB 响应上限、JPEG/PNG/WebP/GIF 文件头与 5000 万源像素上限；HTTP 567 等非 200 响应不缓存，结束时释放 HTTP 资源。任务并发最多 3、排队最多 24，压缩字节 LRU 最多 8 MiB 且 48 项；不缓存共享 PixelMap。每个消费者最多解码 1024×1024 RGBA 且保持宽高比，必须释放自己的 PixelMap。

UA 选择依据来自设备公开目录缓存中的实际失败 URL：4 张 hbimg 图片在匿名、原 URL 与 Accept 不变时，精确默认 UA `libcurl-agent/1.0` 均返回 HTTP 567 / TencentEdgeOne / text/html（7351 或 7352 字节）；应用 UA 均返回 HTTP 200 / WebP（依次 51858、46048、36418、56600 字节）。dtstatic 对照在两种 UA 下均为 HTTP 200 / JPEG（46511 字节）。这是一组公开缩略图的可复现网络对照，不能推断所有图片永久可用或 2.0.2 真机已经验证通过。

公开 OpenHarmony 5.0 release tag 的 [constant.cpp](https://raw.githubusercontent.com/openharmony/communication_netstack/OpenHarmony-5.0.0-Release/frameworks/js/napi/http/constant/src/constant.cpp) 提供默认 UA 常量，[http_exec.cpp](https://raw.githubusercontent.com/openharmony/communication_netstack/OpenHarmony-5.0.0-Release/frameworks/js/napi/http/http_exec/src/http_exec.cpp) 展示使用路径。这些是公开 OpenHarmony 参考源码，不是该闭源手机系统同一 build 的证明，也不能代替设备实际请求头证据。

`PublicThumbnail` 仅可见时请求；离屏、销毁或 URL 更新时取消 HTTP/排队并释放资源，通过 generation 丢弃过期结果。失败显示原因与独立重试按钮。`WallpaperDataSource` 配合 WaterFlow 的 LazyForEach / cachedCount(2)，避免为至多 500 条缓存同时创建图片；追加、更新、删除通知保持数据与索引一致，筛选或重排时重新载入。

`PreviewDownload` 共用上述链路，把受限 PixelMap 重新编码 JPEG。保存单并发，先写 `.part` 并核实完整写入，成功后改名为带“预览”的文件；失败清理临时文件并释放文件、编码器与 PixelMap。源图不会被标为原图。

`WebPortal` 的 WebDownloadDelegate 保留网站实际下载流程；下载临时文件同样先用 `.part`，完成后改名。`DownloadStore` 扫描应用私有壁纸目录、排除临时文件、按修改时间排序，使用 DocumentViewPicker 和文件复制导出。只申请 INTERNET 权限，不申请全盘文件访问。

## 回归验证

2.2.0 的最终集成回归、构建、真实公开网络对照和设备验收边界见 [验证记录](VALIDATION.md)。原图下载使用实际 ArkTS 服务转译、HTTP/文件系统故障注入；DOM 定位在 vm 执行真实生成脚本，Home 测试调用实际方法，SDK/DOM/ArkUI 边界仍属模拟。源码、Git 历史 bundle 与 unsigned HAP 从 v2.2.0 交付。


2.1.0 最终集成构建于 2026-11-25 成功退出（`BUILD SUCCESSFUL in 5 s 243 ms`）；四个测试脚本合计 **40/40 通过**：11 项持久化、6 项数据源、11 项图片服务、12 项账号桥接。2.1.0 尚未完成真机验收，历史 2.0.1 截图不能当作新版材质、布局、图片与账号状态的验收证据。交付 unsigned HAP，用户应使用原有签名覆盖安装，不卸载、不清数据。

以下测试数量与设备记录属于历史版本：

`tools/test-services.mjs` 使用 Node 24 的 `stripTypeScriptTypes` 转译实际模型和服务，无第三方测试依赖。Preferences mock 限制每值 8192 UTF-8 字节、模拟 UTF-8 转码、分开内存缓存和已提交数据，并支持重启与故障注入。10 项测试覆盖默认/损坏数据、设置校验、缓存去重及上限、长中文/emoji 收藏、队列失败恢复、两阶段 flush 失败后的旧磁盘快照恢复。

2.0.2 实际执行 `node --test tools/test-services.mjs tools/test-wallpaper-data-source.mjs tools/test-public-images.mjs`，27/27 通过，包含 10 项持久化、6 项懒加载数据源、11 项图片与预览服务回归。图片服务现有测试新增真实应用 UA 断言，以及 HTTP 567 不缓存、HTTP 资源释放场景；模拟 SDK 不替代真实设备布局、解码或网络验证。构建任务已以退出码 0 结束，发布流程仍需校核最终日志与产物。

用户已自行签装 2.0.1，HDC 确认 2000001；本次 2.0.2 未签名、未真机安装，仍由用户用原签名覆盖安装。本轮调试未安装、卸载或清除数据；临时 `aa attach` 已 detach，3 条 fport 已移除，仅复制公开目录缓存，没有读取 Cookie 或账户存储。

网站公开 DOM、频道、分页与图片源的实际浏览器验证，以及设备验收边界，见 `VALIDATION.md`。
