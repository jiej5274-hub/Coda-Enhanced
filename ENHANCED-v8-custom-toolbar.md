# Coda 增强版 v8：播放页自定义功能栏（只含已增加功能）

- 基础：官方 Coda 0.1.7（commit `1e8deb6`）+ 增强版 v1 / v2 / v4 / v5（含“打开应用自动刷新同步”）/ v6 / v7。
- 移植来源：91vrvd/Coda v1.1.1 的自定义功能栏。公开搜索未直接定位到其功能栏的具体实现文件，只找到第三方移植说明里的一句描述（“播放器底栏新增「专业音效 / EQ」入口并支持功能栏自定义排序”），因此按该描述的通用形式——播放页快捷入口 + 设置里勾选显示/隐藏与排序——在 0.1.7 已有代码里重新实现，未整段照抄大段第三方代码，保留 AGPL-3.0 声明。
- 状态：**未用 Xcode 编译验证，需用户在 Mac 上构建验证。**未构建、未安装、未测试、未部署（任务明确要求不构建、不部署、不连真机/模拟器；与 `~/workspace/coda/AGENTS.md` 里“修改后默认构建部署”的约定冲突时，以任务要求为准）。

## 清点：已增加到 0.1.7 的功能（候选池，以本地文档为准）

| 来源 | 已增加的功能 |
| --- | --- |
| v1 #22 | 底栏歌词（`showMiniPlayerLyrics`，默认关闭） |
| v1 #20 | 歌词永不自动全屏（`neverAutoFullscreenLyrics`，默认关闭） |
| v1 #18 | 收藏同步到所有已登录平台（点红心时自动同步，无开关、无页面） |
| v1 #19 | 账号管理展开/收起（`accountsSectionExpanded`，默认展开） |
| v2 | 底部导航三选一（`bottomBarStyle`：标准 / Apple Music / Safari，默认标准，仅 iOS） |
| v4 | 耳机摘戴自动续播（`headphoneAutoPauseResume`，默认开启） |
| v5 | 全平台收藏歌单（融合歌单页、`FusedLikesSortMode`、歌单勾选） |
| v5 新增设定 | 打开应用自动刷新同步（`fusedLikesAutoRefreshOnLaunch`，默认关闭） |
| v6 | 动态封面（`motionCoverEnabled`，默认关闭）、锁屏全屏动态封面（`lockScreenFullMotionCover`，默认关闭，仅 iOS）、无视频时轻呼吸动效（`motionCoverBreathingFallback`，默认开启） |
| v7 | 专业音效 / 38 套预设 + 10 段 EQ（`AudioEffectsStore`，默认关闭） |
| v9（并行进行中） | 聚合漫游电台（说明文档 `ENHANCED-v9-aggregated-roaming.md` 尚未落地，见下文） |

## 改了哪些文件

| 文件 | 改动 |
| --- | --- |
| `Sources/Coda/Features/Player/CustomToolbar.swift`（新建） | `CustomToolbarItem` 枚举（11 项候选：标题、图标、说明、页面/开关/循环三类、目的地）、`BottomBarStyle.next()` 循环切换、设置页 `CustomToolbarSettingsView`（勾选显示/隐藏、上移/下移排序、恢复默认） |
| `Sources/Coda/Core/Storage/SettingsManager.swift` | 新增 `customToolbarItems`（`settings.customToolbarOrder`，存 rawValue 数组，默认三项）及 `isCustomToolbarItemVisible` / `setCustomToolbarItemVisible` / `resetCustomToolbarItems`；初始化时按存的顺序恢复，只保留本平台可用的项并去重 |
| `Sources/Coda/Features/Pages/SettingsView.swift` | 新增 `SettingsPage.customToolbar`；设置根页加“自定义功能栏”入口行（状态行显示已显示的项数） |
| `Sources/Coda/Features/Player/NowPlayingView.swift` | `NowPlayingTrackMoreMenu` 增加 `customToolbarSection`（菜单里的“增强功能”分组）与 `customToolbarRow` / `toggleBinding`；菜单里的开关直接绑定原有设置项 |

没有改 bundle ID、签名、许可证；没有内置自定义音源脚本、第三方插件、预设仓库地址。

## 功能栏位置与默认项

- **位置**：播放页「···」更多菜单（`NowPlayingTrackMoreMenu`）末尾的“增强功能”分组。iOS 用 `Menu`、Mac 用弹出菜单，同一份代码，三端都有；点开菜单就能看到，不另占一行情，不破坏原有播放页布局，窄屏不会溢出。iPhone 竖屏、iPhone 横屏、iPad 分栏、Mac 大画布与窄窗口都走这同一个菜单入口。
- **默认显示三项**：专业音效、全平台我喜欢、动态封面。其余默认隐藏，用户可在设置里自己加回来。
- **自定义入口**：两处。播放页「···」菜单分组末尾的“自定义功能栏…”；设置根页的“自定义功能栏”行（状态行显示已显示的项数）。设置页里每项都有勾选开关与说明，勾选即显示、取消即隐藏；已显示的项可用右侧上移/下移按钮调整顺序；底部有“恢复默认”按钮。改动立即生效，重启后仍在（`settings.customToolbarOrder`）。

## 完整候选清单（只含已增加功能）与每一项点开后的行为

| 项 | 类型 | 点开后的行为 |
| --- | --- | --- |
| 专业音效 | 打开页面 | 打开设置 → 专业音效页（38 套预设 + 10 段 EQ）；菜单行标题附带当前状态，如“专业音效（已关闭）”或“专业音效（流行）” |
| 全平台我喜欢 | 打开页面 | 打开全平台我喜欢融合歌单页，可整张播放 |
| 聚合漫游 | 打开页面 | **待 v9 落地后接线**（见下文）；目前不显示，不放死按钮 |
| 动态封面 | 开关 | 直接开关 `motionCoverEnabled`，与设置页同一份状态 |
| 锁屏全屏动态封面 | 开关 | 直接开关 `lockScreenFullMotionCover`（仅 iOS；Mac 上不显示这一项） |
| 无视频时轻呼吸动效 | 开关 | 直接开关 `motionCoverBreathingFallback` |
| 底部导航 | 循环切换 | 点按循环切换：标准 → Apple Music → Safari → 标准；菜单行显示当前样式（仅 iOS；Mac 上不显示这一项） |
| 底栏歌词 | 开关 | 直接开关 `showMiniPlayerLyrics` |
| 歌词永不自动全屏 | 开关 | 直接开关 `neverAutoFullscreenLyrics` |
| 耳机摘戴自动续播 | 开关 | 直接开关 `headphoneAutoPauseResume` |
| 打开应用自动刷新同步 | 开关 | 直接开关 `fusedLikesAutoRefreshOnLaunch` |

开关类入口与设置页共用同一份状态，不另起一套开关：在菜单里改了，设置页里同步变；反之亦然。

## 聚合漫游（v9）当前状态

- 用户后来单独重新点名只做聚合漫游电台（仍不做本机音频扫描、自定义音源一键测速排序），另一个并行任务正在做聚合漫游本身，说明文档将是 `ENHANCED-v9-aggregated-roaming.md`。
- 本次收尾时该文档**尚未落地**，仓库里也没有聚合漫游的新页面/路由文件，因此“聚合漫游”已列入候选清单与设置页，但 `CustomToolbarItem.destination()` 目前返回 nil，菜单里暂不显示它，**不放死按钮**。
- 待 v9 落地后接线只需改一处：读 `ENHANCED-v9-aggregated-roaming.md` 的入口目标（页面/路由），把 `CustomToolbar.swift` 里 `aggregatedRoaming` 的 `destination()` 改为返回该目的地，即可在菜单里按用户排好的顺序显示。

## 明确没加的项

以下即使 v1.1.1 里有，本次也**故意没加**（用户要求：只放已增加的功能）：

- 变调/变速（含半音/音分升降调、BPM/调性识别、共振峰等）
- K 歌（含伴奏/分轨）
- Folia
- 本机音频扫描（用户此前明确取消，之后也未重新点名）
- 自定义音源一键测速排序 / 音源优选（用户此前明确取消，之后也未重新点名）

另外，已增加但**不适合放进播放页功能栏**的两项，也没做成栏内入口，原因如下：

- v1 #18 收藏同步到所有已登录平台：点红心时自动同步，没有开关、没有页面，做不成一个可点的入口；行为本身不受影响。
- v1 #19 账号管理展开/收起：是设置页账号区的展开状态，与正在播放无关，放进播放页菜单没有意义；设置页里的收起/展开按钮本身不受影响。

## 已知限制 / 未验证项

- **未用 Xcode 编译验证**，需用户在 Mac 上构建验证。重点看：`NowPlayingTrackMoreMenu` 里新增的 `@EnvironmentObject settings` 与 `@ObservedObject audioEffects` 是否在所有调用点都有环境对象注入；`Menu` 里的 `Toggle` 行在 iOS 与 Mac 弹出菜单里的表现；设置页上移/下移按钮与勾选的联动。
- **形式是菜单分组，不是单独一行情**：为不破坏原有播放页布局、不在窄屏溢出，本次把功能栏做在播放页「···」更多菜单里，没有在播放页另加一排常驻按钮。如用户想要一排常驻横向功能栏，需另做一版布局（要改播放页控制区高度计算）。
- **聚合漫游尚未接线**：见上文，待 v9 落地后改 `destination()` 一处即可。
- **iOS 专属项在 Mac 上不显示**：锁屏全屏动态封面、底部导航循环切换只在 iOS 显示；Mac 上即使旧数据里存了这两项，初始化时也会过滤掉。
- **菜单里的开关即时生效**：点按开关后菜单保持打开（iOS `Menu` 内 `Toggle` 的原有行为与“随机播放”开关一致），可连续改多项；页面类入口点开后菜单关闭并跳转。
