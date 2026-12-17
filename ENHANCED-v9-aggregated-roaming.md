# Coda 增强版 v9：跨平台「聚合漫游」电台

- 基础：官方 Coda 0.1.7（commit `1e8deb6`）+ 增强版 v1 / v2 / v4 / v5（含打开应用自动刷新同步）/ v6 / v7 / v8（自定义功能栏）/ v10（设置页重构）。
- 移植来源：91vrvd/Coda v1.2.0 的公开说明（第 22 项）——“推荐页新增跨平台多源「聚合漫游」；新增多平台自由组合的「聚合漫游」电台”。91vrvd 具体的漫游实现文件未在公开搜索中直接定位到，本次是按其公开描述 + 0.1.7 已有代码（私人漫游、推荐歌曲、每日推荐、播放队列）重新实现，未整段照抄大段第三方代码，保留 AGPL-3.0 声明。
- 状态：**未用 Xcode 编译验证，需用户在 Mac 上构建验证。**未构建、未安装、未测试、未部署。
- 范围：只做聚合漫游电台。**不做**本机音频扫描、**不做**自定义音源一键测速排序（用户此前取消了那一组，后来只重新点名要聚合漫游这一项）。

## 改了哪些文件

| 文件 | 改动 |
| --- | --- |
| `Sources/Coda/Core/Storage/AggregatedRoamingStore.swift`（新建） | `RoamingStation`（全部平台 / 单个平台）与 `AggregatedRoamingStore`：按平台取漫游、穿插混排去重、换台/换一批/自动续播 |
| `Sources/Coda/Features/Pages/AggregatedRoamingView.swift`（新建） | `AggregatedRoamingView`（漫游页：换台、电台内容、曲目列表）与 `RoamingSettingsView`（电台内容、参与平台勾选） |
| `Sources/Coda/Core/Storage/SettingsManager.swift` | 新增 `RoamingContentKind`（私人漫游 / 每日推荐，默认私人漫游优先）与参与平台勾选（`settings.roamingContentKind` / `settings.roamingExcludedProviders`，默认全部已登录平台参与） |
| `Sources/Coda/Features/Pages/SettingsView.swift` | 新增 `SettingsPage.roaming`；设置根页“音乐库与收藏”组加“聚合漫游”入口（v10 预留的位置，不另开新组，通用页里不重复放） |
| `Sources/Coda/Features/Navigation.swift` | 新增 `Destination.roaming`，路由到漫游页 |
| `Sources/Coda/Features/Pages/LibraryView.swift` | 音乐库快捷入口加“聚合漫游” |
| `Sources/Coda/Core/Player/PlayerService.swift` | 新增 `appendToPlayNext(_:)`：把一批歌追加到“下一首播放”，不弹提示、不立即切歌，供漫游自动续播用 |
| `Sources/Coda/Features/Player/CustomToolbar.swift` | `CustomToolbarItem.aggregatedRoaming.destination()` 由返回 nil 改为返回 `.roaming`（v8 预留的接线点，见下文） |

没有改 bundle ID、签名、许可证；没有内置自定义音源脚本、第三方插件、预设仓库地址。

## 入口和用法

- **音乐库入口**：音乐库页账号区快捷入口新增“聚合漫游”（收音机图标），点开即漫游页，可播放整批漫游。
- **设置入口**：设置根页 → “音乐库与收藏”组 → “聚合漫游”，打开独立设置页；页内有“打开聚合漫游”按钮。
- **自定义功能栏入口**：播放页「···」更多菜单 → “增强功能”分组里有“聚合漫游”（v8 已把它列入候选，本次把 `destination()` 接到漫游页）。默认不显示——默认只显示专业音效、全平台我喜欢、动态封面三项；在设置 → “自定义功能栏”里勾选“聚合漫游”后出现，可用右侧上下按钮调整顺序，改动立即生效，重启后仍在。

## 换台、换一批与连续播放

- **换台**：漫游页顶部横向滚动的电台 chips：全部平台（混合）或单个已登录平台。点一个台就取该台的一批歌；正在播漫游时切台，立即从新台的第一首开始播。当前台会持久记住，下次打开还是这个台。
- **电台内容**：漫游页与设置页里的分段选择器：私人漫游 / 每日推荐。私人漫游优先时，各平台先取私人漫游电台，没有漫游接口的平台用推荐歌曲或每日推荐补齐；每日推荐优先时反过来。换内容源时按新优先级重取一批；正在播漫游时立即从新一批开始播。
- **连续播放**：点顶栏“全部播放”或点列表里任意一首，从该批开始按队列连续播；上一首/下一首、喜欢、收藏都走已有的播放队列与现有逻辑。播到队列只剩 3 首以内时，漫游在后台自动再取一批（排除本台已播过的歌）追加到“下一首播放”与列表末尾，不打断正在播的歌；没有新歌时不追加、不清空已有列表。
- **换一批**：顶栏「···」菜单或列表底部的“换一批”按钮，重新取一批（排除本台已播过的歌）；正在播漫游时立即从新一批的第一首开始播。每日推荐一天内是同一批，排除已播后没有新歌时用原批顶上，不出空页。
- **刷新**：下拉刷新或顶栏「···」→“刷新”，重新取一批替换浏览列表；正在播的队列不受影响（播完当前队列后，从新列表点播），自动续播也不停。

## 参与平台勾选方式

- 设置 → 聚合漫游：按平台列出全部已登录平台，逐个勾选/取消。默认全部已登录平台都参与；取消勾选后该平台的漫游不再混进来，换台列表里也不再出现它。勾选状态存在 UserDefaults（`settings.roamingExcludedProviders`，存平台 id），重启后仍在。
- 没有漫游或推荐接口的平台在设置页里置灰并注明“暂不支持聚合漫游”，勾选不了；漫游页里也会注明该平台暂不支持。
- 未登录、未启用的平台直接跳过，不弹登录；没有登录任何平台时漫游页显示“暂无可漫游的平台”。

## 各平台漫游是怎么取的

每批按电台取各平台的歌，各平台并行取，慢的平台不拖住其他平台；取回来按用户排好的平台顺序，用全平台收藏歌单同一套合并规则（`FusedLikesStore.merge`，穿插混排）去重后拼成一批：同一首歌在多个平台出现时只留一条，Live / Remix 等版本标签不同的保留。

每个平台按“电台内容”设置排优先级，只取官方接口：

| 优先级 | 私人漫游优先 | 每日推荐优先 |
| --- | --- | --- |
| 1 | 私人漫游（`PlatformPersonalFM`） | 推荐歌曲（`PlatformRecommendedSongs`） |
| 2 | 推荐歌曲（`PlatformRecommendedSongs`） | 每日推荐（`PlatformDailySongs`，即 `MusicLibrary.dailyRecommendSongs`） |
| 3 | 每日推荐（`PlatformDailySongs`） | 私人漫游（`PlatformPersonalFM`） |

- 平台由插件注册，能力以注册时的 descriptor 为准，不硬编码“网易云有漫游、QQ 没有”这类平台对照表；新平台装上插件、注册了漫游或推荐接口就能参与聚合。
- 取漫游时直接走 capability，不走 `MusicLibrary.personalFM()`：后者会按 `MusicProviderContext.fmProvider` 把请求拐到正在播私人 FM 的那个平台，聚合漫游必须按平台逐个取，不能被拐走。
- 某平台取失败（网络、登录过期等），该平台的歌不进列表，页顶显示该平台的失败信息（其他平台正常显示），下拉刷新可重试；失败不清空已有列表。全部平台都失败时显示错误页与重试按钮。

## 给自定义功能栏留的入口目标

- 页面：`AggregatedRoamingView`；路由：`Destination.roaming`；设置页：`SettingsPage.roaming`（`RoamingSettingsView`）。
- 设置键名：电台内容 `settings.roamingContentKind`（`RoamingContentKind`：`roaming` / `recommended`，默认 `roaming`）；参与平台排除列表 `settings.roamingExcludedProviders`（存平台 id，默认空）；当前电台 `settings.roamingStation`（`"all"` 或平台 id，默认 `"all"`，由 `AggregatedRoamingStore` 自管）。
- 自定义功能栏接线已在本组完成：`CustomToolbar.swift` 里 `CustomToolbarItem.aggregatedRoaming.destination()` 返回 `.roaming`，菜单按用户排好的顺序显示；默认不显示，在“自定义功能栏”设置页勾选后出现。

## 已知限制 / 未验证项

- **未用 Xcode 编译验证**，需用户在 Mac 上构建验证。重点看：新文件是否被 Mac / iOS 两个 target 都收录、`MusicLibrary.capability` 在 `MusicProviderContext.scope` 里的调用、自动续播的 `$currentTrack` 订阅、设置页与漫游页的路由。
- **按曲风（华语/电子/摇滚…）的电台没有**：0.1.7 的电台接口只提供私人漫游、推荐歌曲、每日推荐三种，没有按曲风取歌的接口；汽水听歌场景与 QQ 听歌模式是各平台自己的独立入口（走各自的 feed / FM 机制），没有混进聚合漫游。页里的“电台内容”（私人漫游 / 每日推荐）是内容来源维度，不是曲风维度。如需曲风电台，需各平台提供对应接口后再接。
- **自动续播的触发条件**：只在当前播的歌是本轮漫游交给播放器的歌、且队列里只剩 3 首以内时续；下一首是用户手动插进来的歌时不续；用户从别处开始播放（搜索结果、歌单等）后，漫游不往里续歌。刷新替换浏览列表后，正在播的队列与自动续播不受影响。
- **换一批/换台会打断当前播放**：正在播漫游时点“换一批”、切台或换电台内容，会立即从新一批的第一首开始播，当前这首歌不接着播完；只是浏览列表、不点播放时不影响播放。
- **每日推荐内容一天内不变**：选“每日推荐”优先时，一天内每次取到的都是同一批推荐；“换一批”排除已播后没有新歌时会用原批顶上。想听新歌时选“私人漫游”优先（漫游是无尽电台，每次取新的一批）。
- **浏览列表有上限**：自动续播不断追加时，列表最多保留 300 首，播过的旧歌从列表头上裁掉（正在播的歌与它后面的歌不受影响）；播放队列本身不受这个上限影响。
- **与并行任务的边界**：本次改了 `SettingsView.swift`（v10 重构后的新结构，只加了 `SettingsPage.roaming`、路由 case 与根页“音乐库与收藏”组里的一行入口，未动 v10 的分组）与 `CustomToolbar.swift`（只改了 `aggregatedRoaming` 的 `destination()` 一行与相关注释，未动其他项）；未碰本机音频扫描、自定义音源测速、变调/变速、K 歌、Folia 相关代码。
