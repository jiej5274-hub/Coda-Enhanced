# 增强版 v2：Apple Music 风格滚动收缩底栏 + 底部导航三选一

- 基础：官方 Coda 0.1.7（commit `1e8deb6`）+ 增强版 v1（见 `ENHANCED-v1.md`）。
- 移植来源：91vrvd/Coda v1.2.0/v1.2.1 的公开说明。核查发现 91vrvd v1.2.1 的 `GlassTabBar.swift` 里并无 `BottomBarStyle` / `AppleMusic` 相关实现（与 0.1.7 基本相同），因此按其 Release/Issue 描述与 CodaTweak 三档底栏的行为描述，在 0.1.7 代码里重新实现，未整段照抄大段第三方代码，保留 AGPL-3.0 声明。
- 状态：**未用 Xcode 编译验证，需用户在 Mac 上构建验证。**未构建、未安装、未测试、未部署（本次任务明确要求不构建、不部署、不连真机/模拟器；与 `AGENTS.md` 里“修改后默认构建部署”的约定冲突时，以任务要求为准）。

## 改了哪些文件

| 文件 | 改动 |
|---|---|
| `Sources/Coda/Core/Storage/SettingsManager.swift` | 新增 `BottomBarStyle` 枚举（standard / appleMusic / safari，中文名“标准 / Apple Music / Safari”，各带一行设置页小字说明）；新增持久化设置 `bottomBarStyle`（UserDefaults 键 `settings.bottomBarStyle`，默认 `.standard`，旧版本升级后行为不变） |
| `Sources/Coda/Features/Player/PlayerBar.swift` | `MiniPlayerLyricLine` 由 `private` 改为 internal，供 Apple Music 风格胶囊复用同一份底栏歌词行逻辑 |
| `Sources/Coda/Features/GlassTabBar.swift` | 新增 `BottomBarCollapseState`（滚动驱动的收缩状态）、`BottomBarScrollProbe`（仅 iOS，KVO 跟踪主滚动视图偏移）、`BottomBarStyleChrome`（三选一入口）、`AppleMusicBottomChrome`（统一液态玻璃胶囊）、`SafariBottomChrome`（三胶囊）、`UnifiedTabRow`（无玻璃面的导航行，复用原有单元格/指示 pill/横拖手势） |
| `Sources/Coda/Features/Shared/ScenePreservingScrollView.swift` | 纵向主滚动视图内容里挂 `BottomBarScrollProbe`（只在 `axes.contains(.vertical) && isPrimaryContent` 时启用） |
| `Sources/Coda/Features/Pages/SettingsView.swift` | iOS 通用设置页新增“底部导航”分段选择器（标准 / Apple Music / Safari）及对应小字说明；Mac 不加（Mac 不用该底栏） |
| `Sources/Coda/Features/IOSMainWindow.swift` | `tabInterface`：非标准样式时所有 iOS 版本走自定义底栏（标准样式保持 iOS 26 原生 TabView）；`MiniPlayerAccessoryModifier` 在非标准样式时关闭，避免出现两个迷你播放栏；`customTabInterface` 底部改用 `BottomBarStyleChrome` |
| `Sources/Coda/Features/MainWindow.swift` | `compactBottomChrome` 改为独立的 `CompactBottomChromeView`（直接观察 `SettingsManager.bottomBarStyle`，切换时只重绘底栏，不触发布局主窗口导航树重绘）；iOS 非标准样式用统一样式胶囊，Mac 窄窗口仍用原有形态 |

## 每个样式的效果和开启方式

设置 → 通用 → “底部导航”，三选一，立即生效，重启后保持。默认“标准”，原有行为不变。

### 标准（默认）

原版底栏：导航与迷你播放栏分开显示。iOS 26 用系统 TabView + 底部附件迷你播放栏，iOS 26 以下用自定义底栏（`GlassTabBar` + `IOSMiniPlayerBar`）。

### Apple Music

- 迷你播放胶囊与底部导航在**同一个**液态玻璃容器里：上层是播放行（封面 + 歌名/副标题 + 上一首/播放/下一首），下层是导航行（推荐 / 探索 / 音乐库）。
- 滚动时底栏**连续**收缩/展开：向下滚满 140pt 后完全收缩为只剩播放胶囊，向上滚 90pt 展开；收缩过程中导航行高度与不透明度连续变化，容器宽度同时收窄最多 16%，是同一段连续变形，不是两个独立视图来回切换。
- 收缩进度由主滚动视图的 `contentOffset` 连续驱动（`BottomBarScrollProbe` KVO，只读偏移量，不改写、不接管手势），不用定时器跳变；展开/收起用 `interactiveSpring` 弹簧跟随滚动；滚到顶部强制完全展开；触底时偏移量不再变化，收缩值自然停住，不回弹抖动。
- 点播放行打开正在播放页，上滑手势同样可打开；导航行支持点按切换与横拖切换，重复点当前 tab 回到顶部（与原有行为一致）。
- 减弱动态效果开启时，连续变形改为在半程切换展开/收缩。

### Safari

三个独立的液态玻璃元素：左“推荐”圆形按钮、右“音乐库”圆形按钮，中间是 0.1.7 已有的播放胶囊（`IOSMiniPlayerBar` 的 legacyOverlay 形态）。不随滚动收缩。点左右按钮切换推荐/音乐库，点中间胶囊进正在播放页。

## 与增强版 v1 的兼容

- #22 底栏歌词：Apple Music 风格开启且“底栏歌词”开关开启时，播放行副标题显示当前歌词行（跟随 `LyricsCursor.activeIndex`），与标准底栏同一份 `MiniPlayerLyricLine` 逻辑；开关关闭时显示歌手名。Safari 风格中间胶囊沿用原有迷你播放栏，同样支持。
- #20 / #18 / #19 不受影响（未改动相关代码）。

## iOS 26 以下的回落

- 玻璃效果走已有的 `FloatingGlassSurface`：iOS 26 用原生 `glassEffect`，26 以下回落到 `compatGlass` / `LegacyGlassBackground`，无新增的版本分支崩溃点。
- 点击命中按 `AGENTS.md` 的 iOS 16 规则处理：Safari 圆形按钮加了与可见外形一致的 `.contentShape(Circle())`；播放行封面按钮加了 `.contentShape(Rectangle())`；统一胶囊外层用了已有的 `blocksTouchPassThrough(in: Capsule())`；导航行复用原有 `GlassTabBar` 的单元格结构。

## 已知限制 / 未验证项

- **未用 Xcode 编译验证**，需用户在 Mac 上构建验证；以下均为按代码推断，未真机确认。
- **iPad**：紧凑窗口（`compactBottomChrome`）生效，宽窗口仍走 `LandscapeChromeBar`，三选一不影响宽窗口。iPad 紧凑窗口的底栏宿主是固定 130pt 高的边界，统一样式胶囊较矮时贴底显示；内容预留高度仍按 130pt 计算，收缩后页面底部会多留一点空白。
- **Mac**：窄窗口仍用原有迷你播放栏 + 导航栏，三选一不生效；设置页 Mac 不显示该选择器。
- **Safari 风格没有“探索”按钮**：底部只有推荐与音乐库，探索页需先切回标准或 Apple Music 风格。CodaTweak 的“胶囊上滑进探索、左右滑切歌”手势未移植。
- **Form / List 页**（`nativeTabBarScrolling()` 的页，如部分设置页）没有挂滚动探针，Apple Music 底栏在这些页不随滚动收缩。
- **iPhone 横屏**：无底部导航（原有行为），三选一不生效。
- 滚动探针只在用户滚动时驱动（`isTracking / isDecelerating / isDragging`）；程序触发的滚动（如恢复位置）不会驱动收缩，但回到顶部时仍会强制展开。
- 与同期进行的耳机摘戴自动续播（v4）互不干扰，两者在 `SettingsManager` 里是各自独立的设置项。
