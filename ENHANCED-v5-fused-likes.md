# 增强版 v5：全平台收藏歌单（自动同步跟随）

基于官方 Coda 0.1.7（commit `1e8deb6`），移植 91vrvd/Coda v1.2.1 公开说明里的第 5 项功能：把已登录全部平台的「我喜欢的音乐」融合成一张完整歌单，切号、刷新、点红心/取消红心自动实时同步跟随。

**未用 Xcode 编译验证，需在 Mac 上构建验证。**不要声称已编译、已安装或已测试通过。

## 改了哪些文件

| 文件 | 改动 |
|---|---|
| `Sources/Coda/Core/Storage/FusedLikesStore.swift`（新建） | 融合歌单的数据源：加载被勾选的歌单、去重、混排、同步跟随 |
| `Sources/Coda/Features/Pages/FusedLikesView.swift`（新建） | 融合歌单页 `FusedLikesView` 与设置页 `FusedLikesSettingsView` |
| `Sources/Coda/Core/Storage/SettingsManager.swift` | 新增 `FusedLikesSortMode`（显示方式）与歌单勾选的持久化设置 |
| `Sources/Coda/Features/Pages/SettingsView.swift` | 新增 `SettingsPage.fusedLikes`；通用/外观页加“全平台收藏歌单”入口 |
| `Sources/Coda/Features/Navigation.swift` | 新增 `Destination.fusedLikes`，路由到融合歌单页 |
| `Sources/Coda/Features/Pages/LibraryView.swift` | 音乐库快捷入口加“全平台我喜欢” |
| `Sources/Coda/Features/Player/NowPlayingAddToPlaylistColumn.swift` | 只加了注释：说明融合歌单沿用 #18 的同步，不另起一套 |

没有改 bundle ID、签名、许可证；没有内置自定义音源脚本、第三方插件、预设仓库地址。91vrvd 的融合实现文件未在公开搜索中直接定位到，本次是按其公开说明 + 0.1.7 已有代码（`LikedSongsView`、`AggregateMode`、`SearchIdentity`、`RecordingTitle`）重新实现，未整段照抄大段第三方代码，保留 AGPL-3.0。

## 融合歌单入口与设置勾选方式

- **音乐库入口**：音乐库页账号区快捷入口新增“全平台我喜欢”（心形图标），点开即融合歌单，可播放整张歌单；页内顶栏也可按平台筛选只看某一平台的版本。
- **设置入口**：设置 → 通用（iOS）/ 外观（Mac）→“全平台收藏歌单”，打开独立设置页；页内有“打开全平台我喜欢”按钮。
- **勾选歌单**：设置页按平台列出全部歌单（各平台「我喜欢」排在最前），逐个勾选/取消。默认只融入各平台的「我喜欢的音乐」；其他歌单默认不融入，勾选后融进来，取消勾选后移出。勾选状态存在 UserDefaults（`settings.fusedLikesExtraPlaylists` / `settings.fusedLikesExcludedLikedPlaylists`，存“平台:歌单 id”），重启后仍在。歌单列表来自各平台资料库，刚创建或导入的歌单可用页底“刷新歌单列表”刷新。

## 去重规则

- 同一首歌在多个平台出现时只保留一条代表版本（按用户排好的平台顺序取最前面的平台版本），但会记下它在哪些平台出现过，行内红心与来源标记据此显示。
- 去重键 = 标题底本 + 主歌手 + 版本标签；再用 `SearchIdentity` 的严格规则校验（标题底本、版本标签、主歌手、专辑、时长都对得上），专辑缺失时回落到标题/歌手/时长 + 版本标签。时长容差 3 秒，Live 版 1 秒。
- **Live / Remix / 现场 / 混音等版本视为不同歌曲**：版本标签不同则去重键不同，自动保留，不误删。例如原版与 Live 版会各占一条。

## 混排与查看方式

三种方式在融合歌单页顶部的分段选择器与设置页里切换，默认**穿插混排**：

- **穿插混排**：各平台按名次轮换取一首（A 一首、B 一首……），不是按平台分块堆在一起。
- **按平台分组**：各平台歌单按原顺序依次拼接，界面按平台分段显示，每段是该平台自己的版本与原顺序。
- **按原顺序**：各平台歌单按原顺序依次拼接成一张平铺列表。

只改显示方式时直接重排已缓存的列表，不重新联网。搜索框与排序（原顺序/标题等）与「我喜欢」页一致：搜索只收窄显示的行，播放仍排整张排序后的歌单。

## 同步跟随是怎么做的

不另起一套同步，分两层，都复用增强版 v1 #18 的思路：

1. **点红心/取消红心**：收藏面板的 `toggleLiked` 本来就会调用 `syncLikeToOtherPlatforms`，把变化同步到所有已登录且支持收藏的平台（未登录平台跳过）。融合歌单的刷新键包含 `account.libraryRevision` 与 `account.sessionRevision`，红心变化后融合歌单随之重载。行内红心图标本身只是展示，点红心仍走收藏面板。
2. **从其他入口带进来的变化**（如在平台原生端点红心、切号后刷新）：`FusedLikesStore` 每次刷新后比较前后两次合并结果——某平台的红心在该平台消失了，就把其他平台上仍留着的同一首歌跟着取消；某平台新点了红心，就同步给其他已登录但还没有这首歌的平台。目标平台上的同一首歌用与 `AddToPlaylistContent.target(on:)` 相同的一套严格匹配（标题、歌手、时长）查找，找不到不猜；只在当前状态与目标不一致时才操作。

防误操作守则（都在 `FusedLikesStore.propagateChanges` 与 `refresh` 里）：

- 只同步“上一次合并里已经存在、且变化平台上一次和这一次都加载成功”的录音——加载失败不会被误判成取消红心。
- 切号（或增减已登录平台）后先按新账号重建基准，本次不同步，避免把换号后的歌单差异误判成取消红心。
- 每刷新一次最多同步 10 首；同步本身会触发下一次刷新，但变化已同步完后不再有差异，不会来回同步。

## 已知限制

- **未用 Xcode 编译验证**，需用户在 Mac 上构建验证。重点看：新文件是否被两个 target（Mac / iOS）都收录、分组模式的 `MusicTrackPanel` 分段显示、设置页从音乐库打开的路由。
- **跨平台匹配不到同一首歌时**：该平台不参与该首歌的去重（融合歌单里可能出现两条），也不参与该首歌的同步跟随；播放与红心本身不受影响。匹配严格（要求标题、歌手、时长对得上，专辑不同也可能判为不同录音），翻唱、不同专辑版本、时长差超过容差的同一首歌可能被当成两首歌。
- **刷新失败时**：某平台歌单加载失败，该平台的歌暂时不进入融合歌单，页顶会显示该平台的失败信息（其他平台正常显示），下拉刷新可重试；失败平台的红心变化本次不同步，下次刷新成功后按“新点/取消红心”规则补同步。全部平台都失败时显示错误页与重试按钮。
- **同步跟随不是实时推送**：靠刷新触发（打开融合歌单、下拉刷新、切号、点红心后重载）。在平台原生端改红心后，需要回到融合歌单刷新一次才会同步到其他平台。
- 融合歌单本身不是一张可保存到某个平台的真实歌单：它是在本地把各平台歌单拼出来的视图，播放队列是跨平台的混合队列；从融合歌单里把一首歌“移除”没有单独入口，取消红心（走收藏面板）才是同步的移除方式。
- 首次加载某平台、或某平台歌单之前加载失败过，本次刷新不触发该平台的补同步（防误判），下次刷新时才会按正常规则同步。

## 新增设定：打开应用自动刷新同步

### 改了哪些文件

| 文件 | 改动 |
|---|---|
| `Sources/Coda/Core/Storage/FusedLikesStore.swift` | 新增 `maybeAutoRefreshOnActivation()`（后台自动刷新）、`lastAutoRefreshAt`（上次成功时间）、10 分钟节流与进行中守则、`networkAllowsAutoRefresh()`（NWPathMonitor 判断无网/低数据模式） |
| `Sources/Coda/Core/Storage/SettingsManager.swift` | 新增 `fusedLikesAutoRefreshOnLaunch`（`settings.fusedLikesAutoRefreshOnLaunch`），默认关闭 |
| `Sources/Coda/Features/Pages/FusedLikesView.swift` | 设置页新增“打开应用时自动刷新同步”开关；融合歌单页显示方式下方显示“上次自动刷新”时间 |
| `Sources/Coda/Features/MainWindow.swift` | 启动 `.task` 在 `account.bootstrap()` 后调一次；iOS `scenePhase` 回到前台时调一次；Mac `NSApplication.didBecomeActiveNotification` 回到前台时调一次 |
| `Sources/Coda/Features/IOSMainWindow.swift` | 启动 `.task` 在 `account.bootstrap()` 后调一次；`scenePhase` 回到前台时调一次（iPhone） |

没有改 bundle ID、签名、许可证；没有另起一套启动流程，触发点全部复用已有的启动任务与场景激活监听。

### 开关位置与默认状态

- **开关位置**：设置 → 通用（iOS）/ 外观（Mac）→“全平台收藏歌单”→“打开应用时自动刷新同步”。
- **默认关闭**：旧版本升级后行为与原来完全一致，不会自动刷；用户手动打开才生效。开关状态存在 UserDefaults，重启后仍在。

### 触发时机

开启后，以下时机都会在后台自动触发一次融合歌单刷新（重新加载各平台被勾选歌单、去重、混排，并走已有的 `FusedLikesStore.propagateChanges` 补同步逻辑）：

- **打开应用**：启动任务里 `account.bootstrap()` 完成后调一次。iPhone 走 `IOSMainWindow` 的启动任务，Mac / iPad 走 `MainWindow` 的启动任务；iPad 上两个启动任务都会调，店内节流与进行中守则保证只刷一次。
- **回到前台**：iPhone 走 `IOSMainWindow` 的 `scenePhase == .active` 监听，iPad 走 `MainWindow` 的 `scenePhase` 监听，Mac 走 `NSApplication.didBecomeActiveNotification`。

调用方只管起 Task，不阻塞启动、不弹全屏加载；刷新进行中用户打开融合歌单页时，看到的是与手动加载相同的加载状态，不会多一个全屏遮罩。

### 节流与失败处理

- **10 分钟节流**：距上次自动刷新尝试不足 10 分钟时跳过，不会每次切回前台都刷；正在刷时重复触发直接返回，不叠加。尝试时间存在 UserDefaults，重启后节流仍然生效。
- **未登录时跳过**：未登录任何平台时不刷；歌单列表尚未就绪时也不误判，下次回到前台再试。
- **低数据模式 / 无网络时跳过**：用 `NWPathMonitor` 一次性判断，无网（`status != .satisfied`）或系统低数据模式（`isConstrained`）时跳过，静默失败，不弹窗；蜂窝网络本身不跳过。2 秒内拿不到网络状态时放行本次刷新，让它自己按失败处理。
- **失败处理**：自动刷新失败时不弹窗；某平台加载失败，该平台本次不参与去重与同步（沿用 v5 的防误操作守则，不误判为取消红心），失败信息沿用 v5 已有的页顶提示样式（`PanelRefreshFailure`），打开融合歌单页时可见；全部平台都失败时打开页后显示错误页与重试按钮。失败不更新“上次自动刷新”时间，下次回到前台（满 10 分钟后）或手动下拉时再重试。
- **上次刷新时间**：只有全部平台都成功时才更新；融合歌单页在显示方式选择器下方显示“上次自动刷新：×月×日 ××:××”，手动刷新不更新这个时间。

### 已知限制

- **未用 Xcode 编译验证**，需用户在 Mac 上构建验证。重点看：启动任务与 `scenePhase` / `didBecomeActiveNotification` 的接线、`NWPathMonitor` 的一次性判断、设置页开关与融合歌单页的上次时间显示。
- **同步跟随仍不是实时推送**：自动刷新只是在打开应用 / 回到前台时多刷一次；在平台原生端改红心后，仍要等下一次自动刷新（或手动打开融合歌单）才会同步到其他平台；距上次自动刷新不足 10 分钟时回到前台不会立刻再刷。
- **启动时登录尚未完成会跳过**：启动任务在 `account.bootstrap()` 之后才触发，正常登录流程不受影响；如启动时账号尚未就绪，本次跳过，下次回到前台（满 10 分钟后）或打开融合歌单页时再刷。
- **Mac 睡眠唤醒不单独触发**：Mac 只有回到前台（应用重新成为活跃应用）时才触发，睡眠唤醒后如应用本就处于前台，不会额外刷一次。
