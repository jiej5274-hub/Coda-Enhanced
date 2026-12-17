# Coda 增强版 v1（基于官方 0.1.7，commit 1e8deb6）

> 范围只做 91vrvd/Coda Issues 里的 4 项：#22、#20、#18、#19。没有做其他功能，没有改 bundle ID、签名、许可证，没有删除原有功能。

## 改了哪些文件

| 文件 | 改动 |
| --- | --- |
| `Sources/Coda/Core/Storage/SettingsManager.swift` | 新增 3 个设置：`showMiniPlayerLyrics`（#22，默认关闭）、`neverAutoFullscreenLyrics`（#20，默认关闭）、`accountsSectionExpanded`（#19，默认展开），均持久化到 UserDefaults |
| `Sources/Coda/Features/Pages/SettingsView.swift` | 通用设置页新增“底栏歌词”和“歌词永不自动全屏”两个开关（Mac 在“外观”区，iOS 在“通用”区） |
| `Sources/Coda/Features/Player/PlayerBar.swift` | 新增 `MiniPlayerLyricLine`：底栏实时歌词行；`AdaptiveCapsulePlayerBar` 与 `DockedPlayerBar` 的副标题在开关开启时显示当前歌词行，否则仍显示歌手 — 专辑 |
| `Sources/Coda/Features/Player/NowPlayingView.swift` | #20：上滑回调与 3 秒闲置自动隐藏在开关开启时都不生效；开启开关时立即显示控制栏 |
| `Sources/Coda/Features/Player/NowPlayingAddToPlaylistColumn.swift` | #18：`toggleLiked` 在收藏/取消收藏后同步到其他已登录平台，并汇总提示 |
| `Sources/Coda/Features/Pages/MusicAccountsSection.swift` | #19：账号管理标题栏加“收起/展开”按钮，收起时隐藏账号卡片与登录/导入导出操作 |

每处改动都在代码里用“增强版 #22 / #20 / #18 / #19”中文注释标明。

## 每个功能怎么开

### #22 底栏歌词实时显示
- 开启：设置 → 通用（iOS）或外观（Mac）→ 打开“底栏歌词”。
- 效果：底栏第二行显示当前播放歌曲的实时歌词行，跟随 `LyricsCursor.activeIndex` 变化；没有歌词、未在播放或开关关闭时，仍显示原来的歌手 — 专辑。
- 默认关闭，原有底栏行为不变。

### #20 歌词固定不全屏的开关
- 开启：设置 → 通用（iOS）或外观（Mac）→ 打开“歌词永不自动全屏”。
- 效果：歌词页上滑不再自动隐藏控制栏（此前上滑累计 200pt 会经 `LyricsInterfaceScrollObserver` → `setPortraitControlsVisible(false)` 隐藏控制栏，即 Issue 所说的“全屏”）；3 秒闲置自动隐藏也不再生效。
- 控制栏仍可调出：点按歌词空白处可手动切换控制栏的显示/隐藏；下滑同样会重新显示控制栏。
- 说明：0.1.7 源码里没有找到已有的“永不自动全屏”设置，本次是新增该开关并让它真正生效。如果用户之前在其他版本（如 1.2.1 分支）里见过同名设置，行为以本次为准。

### #18 收藏同步到所有已登录平台
- 无需开启，点收藏面板里的「我喜欢」即生效。
- 效果：先在当前平台收藏/取消收藏，再逐个同步到其他已登录且支持收藏的平台；未登录平台直接跳过，不弹窗要求登录。
- 提示：全部成功时显示“已收藏到全部 N 个平台的「我喜欢」”；有失败时显示“已收藏到 N 个平台，部分平台失败”；只有一个平台时提示与原来一致。

### #19 账号管理展开/收起
- 位置：设置页顶部“账号管理”标题栏右侧，有“收起/展开”按钮（与 Mac 的“排序”按钮并排）。
- 效果：收起后隐藏账号卡片与登录账号/导出/导入操作，只留标题栏；状态保存在设置里，重启后仍记住，默认展开。

## 已知限制（未验证的部分）

- **本机未用 Xcode 编译验证**：本次只做了纯文本读写，未构建、未跑测试、未部署到真机/模拟器。改动涉及的 Swift 语法均按现有代码的写法对齐，但仍需用户在 Mac 上构建验证，确认无编译错误、开关与提示正常工作。
- **#22 的覆盖范围**：歌词行接在 `PlayerBar.swift` 的两个共用底栏（`DockedPlayerBar`、Apple Music 风格的 `AdaptiveCapsulePlayerBar`）上。iPhone 紧凑布局若走另一条迷你播放栏，需要在真机上确认是否显示；如未显示，需再把 `MiniPlayerLyricLine` 接到那条底栏上。
- **#18 的同步依赖歌曲匹配**：其他平台的同一首歌靠现有 `target(on:)` 严格匹配（标题/歌手/时长），匹配不到会记为失败；其他平台资料库尚未加载完成时也可能记为部分失败。同步是逐个平台串行进行的，平台多时会有短暂等待（期间面板显示加载中）。
- **#20 只覆盖竖屏/横屏播放页的控制栏自动隐藏**：手动点按空白处隐藏控制栏的功能保留；Mac 端没有这套竖屏自动隐藏逻辑，开关在 Mac 上主要起标识作用。
- **#19 收起时**：账号卡片不渲染，但设置页的账号刷新任务仍在后台执行，收起不影响登录状态。
