# Coda 增强版：总清单（直接拿去构建的总和）

- **基础版本**：官方 Coda 0.1.7（commit `1e8deb6`），移植参考 91vrvd/Coda v1.2.1 / v1.2.0 / v1.1.1 的公开说明，按 0.1.7 已有代码重新实现，未整段照抄大段第三方代码。
- **这份代码就是最终交付物**：同一份 `~/workspace/coda` 完整代码，全部增强功能都已原地写进去了。**不用自己替换任何文件、不用打补丁**——直接按下面“在 Mac 上构建”一节构建即可。
- **没改的东西**：bundle ID、签名、许可证（AGPL-3.0-or-later）均未改；没有删除原有功能；没有内置自定义音源脚本、第三方插件、预设仓库地址。
- **状态：全部未用 Xcode 编译验证，需用户在 Mac 上构建验证。**未构建、未安装、未测试、未部署、未连真机/模拟器。不要把本文档理解为“已验证通过”。

各组详细说明见 `ENHANCED-v1.md`、`ENHANCED-v2-bottombar.md`、`ENHANCED-v4-headphone-resume.md`、`ENHANCED-v5-fused-likes.md`、`ENHANCED-v6-motion-cover.md`、`ENHANCED-v7-audio-effects.md`、`ENHANCED-v8-custom-toolbar.md`、`ENHANCED-v9-aggregated-roaming.md`、`ENHANCED-v10-settings-redesign.md`、`ENHANCED-v11-performance-fixes.md`、`ENHANCED-v12-entry-button-ui.md`、`ENHANCED-v13-gapless.md`。

## 已做功能逐项清单（含入口与默认状态）

### v1：91vrvd Issues 四项（`ENHANCED-v1.md`）

| 功能 | 入口 | 默认状态 |
| --- | --- | --- |
| #22 底栏歌词实时显示 | 设置 → 通用/外观 → “底栏歌词” | 关闭 |
| #20 歌词永不自动全屏 | 设置 → 通用/外观 → “歌词永不自动全屏” | 关闭 |
| #18 收藏同步到所有已登录平台 | 无开关，点红心即同步到其他已登录平台 | 始终生效 |
| #19 账号管理展开/收起 | 设置页顶部“账号管理”标题栏右侧按钮 | 展开 |

### v2：Apple Music 风格滚动收缩底栏 + 底部导航三选一（`ENHANCED-v2-bottombar.md`）

| 功能 | 入口 | 默认状态 |
| --- | --- | --- |
| 底部导航三选一（标准 / Apple Music / Safari） | 设置 → 通用 → “底部导航”（仅 iOS） | 标准 |
| Apple Music 风格：下滚 140pt 满收缩、上滚 90pt 展开，宽度收窄最多 16% | 同上选 Apple Music | — |
| Safari 风格：左推荐、右音乐库圆形按钮 + 中间播放胶囊 | 同上选 Safari | —（没有探索按钮） |

### v4：耳机摘戴自动续播（`ENHANCED-v4-headphone-resume.md`）

| 功能 | 入口 | 默认状态 |
| --- | --- | --- |
| 摘下耳机暂停、15 分钟内戴上自动续播（iPhone / iPad / Mac） | 设置 → 通用/外观 → “耳机”分区 | 开启 |

手动暂停、睡眠定时、系统中断、别的 App 出声时不续播；单只取下 AirPods 通常监测不到（iOS 无公开入耳检测 API）。

### v5：全平台收藏歌单（自动同步跟随）+ 打开应用自动刷新同步（`ENHANCED-v5-fused-likes.md`）

| 功能 | 入口 | 默认状态 |
| --- | --- | --- |
| 全平台我喜欢融合歌单（整张播放、按平台筛选） | 音乐库页“全平台我喜欢”；设置根页 → “音乐库与收藏” → “全平台收藏歌单” | 默认只融入各平台「我喜欢」 |
| 设置里勾选任意平台任意歌单融入 | 融合歌单设置页，按平台逐个勾选 | 其他歌单默认不融入 |
| 查看方式：穿插混排 / 按平台分组 / 按原顺序 | 融合歌单页顶部或设置页 | 穿插混排 |
| 打开应用自动刷新同步 | 融合歌单设置页 → “打开应用时自动刷新同步” | 关闭 |

去重按标题 + 主歌手 + 版本标签 + 时长严格匹配，Live / Remix / 现场 / 混音视为不同歌曲自动保留。**同步跟随靠刷新触发，不是实时推送**；打开应用/回到前台自动刷新时 10 分钟内不重复刷，无网/低数据模式静默跳过，融合歌单页显示上次自动刷新时间。融合歌单是本地拼出来的视图，不是可保存到某平台的真实歌单。

### v6：iOS 26+ 锁屏全屏动态封面 & 多区动态封面增强（`ENHANCED-v6-motion-cover.md`）

| 功能 | 入口 | 默认状态 |
| --- | --- | --- |
| 动态封面（按 cn → hk → us 逐区匹配，Mac / iPad 适配） | 设置 → 通用/外观 → “动态封面” | 关闭 |
| 锁屏全屏动态封面（仅 iOS 26+） | 设置 → 通用 → “锁屏全屏动态封面”，需同时开动态封面 | 关闭 |
| 无视频时轻呼吸动效兜底 | 设置 → 通用/外观 → “无视频时轻呼吸动效” | 开启 |

**如实说明**：公开 API 只能往锁屏传静态封面，锁屏上是动态视频的画面帧（1080×1440），不是正在播放的视频；视频本身只在 App 内播放页播放。iOS 26 锁屏是否真以该帧全屏显示、切歌跟随是否及时，需 iOS 26 真机确认；26 以下回落静态封面。多区匹配最多是单区 3 倍的请求量与等待时间，视频约 10 MB 仅下载一次，低数据模式不下载。

### v7：38 套专业音乐音效 + 10 段均衡器（`ENHANCED-v7-audio-effects.md`）

| 功能 | 入口 | 默认状态 |
| --- | --- | --- |
| 专业音效（38 套预设 + 10 段 EQ 31 Hz–16 kHz ±12 dB + 混响/声场 + 自定义预设保存/改名/删除） | 设置根页 → “播放”组 → “专业音效” | 关闭（关闭时 DSP 节点不挂接，原声直通，零额外 CPU） |

38 套分 6 组：原声与校准 6（原声直通、苹果母带 Hi-Fi、哈曼 2019、iPhone / MacBook / AirPods 校准）、人声 5、重低音 5、空间声场 6、场景 8、风格 8。**8D 是静态延迟 + 混响的近似，不是真旋转声场**；哈曼 2019 / 苹果母带 / 设备校准只是按公开目标曲线方向做的近似，不是逐设备实测调音。切歌、换音源、换音质不掉预设；音效只作用于实时播放，不写入下载文件。

### v8：播放页自定义功能栏（只含已增加功能）（`ENHANCED-v8-custom-toolbar.md`）

| 功能 | 入口 | 默认状态 |
| --- | --- | --- |
| 播放页「···」更多菜单末尾“增强功能”分组 | 播放页「···」菜单；设置根页 → “播放”组 → “自定义功能栏”里勾选/排序/恢复默认 | 默认显示专业音效、全平台我喜欢、动态封面三项 |

候选 11 项，全部是已增加的功能：专业音效、全平台我喜欢、聚合漫游、动态封面、锁屏全屏动态封面、无视频时轻呼吸动效、底部导航（循环切换）、底栏歌词、歌词永不自动全屏、耳机摘戴自动续播、打开应用自动刷新同步。开关类与设置页共用同一份状态。形式是菜单分组，不是播放页常驻一行情。

### v9：跨平台「聚合漫游」电台（`ENHANCED-v9-aggregated-roaming.md`）

| 功能 | 入口 | 默认状态 |
| --- | --- | --- |
| 聚合漫游电台（换台 / 换一批 / 自动续播，私人漫游 / 每日推荐两种内容源） | 音乐库页“聚合漫游”；设置根页 → “音乐库与收藏” → “聚合漫游”；播放页「···」菜单 → 增强功能 → 聚合漫游（需在自定义功能栏里勾选） | 默认全部已登录平台参与，电台内容默认私人漫游优先 |

只取各平台官方接口（私人漫游、推荐歌曲、每日推荐），未登录平台跳过，不弹登录。**没有按曲风（华语/电子/摇滚…）的电台**：0.1.7 的电台接口只提供上述三种，没有按曲风取歌的接口。

### v10：全面重构设置页（`ENHANCED-v10-settings-redesign.md`）

只改 `SettingsView.swift` 一个代码文件，`SettingsManager` 未动，全部设置键、默认值、存储方式不变，升级后原来设置不丢失、不重置。

根页新分组（按顺序）：账号 / 播放（AutoMix、专业音效、自定义功能栏）/ 音乐库与收藏（全平台收藏歌单、聚合漫游，唯一入口）/ 通用（iOS）/ 外观（Mac）/ 内容与音源 / 数据与同步 / 更多。通用/外观页内分区：外观 / 设备行为（iOS）/ 歌词 / 耳机 / 底部导航（iOS）/ 动态封面（原 iOS 分区名“实验性功能”改为“动态封面”，内容不变）。全平台收藏歌单入口从通用/外观页移到根页，仍是唯一入口。

### v11：真机卡顿与后台高 CPU 代码级修复（`ENHANCED-v11-performance-fixes.md`）

| 修复点 | 改法 |
| --- | --- |
| 锁屏已播放时间每 tick 跨进程写回 | `NowPlayingManager.updateElapsed` 节流到每秒最多一次，速率变化/跳变 ≥ 1 秒立即推送 |
| 低电量下动态封面视频继续解码 | 低电量时停视频解码，关低电量后恢复 |
| 流光背景低电量下仍 30fps Metal 渲染 | 低电量时不建 display link，只留静态帧 |
| 呼吸兜底停/恢复条件各处自写、Mac 窗口遮挡时不停 | 新增 `PerformanceGates.VisualWorkGate` 统一判断（播放中、前台、窗口可见、非低电量、非减弱动态） |
| 拖 EQ 滑杆每 tick 重载混响 | 混响出厂预设只在变化时载入，`wetDryMix` 仍每 tick 更新 |
| 时长漂移 0.1 秒就重发整份锁屏元数据 | 阈值改为 1 秒 |
| 失败重试退避工具 | 新增 `ExponentialBackoff`（1/2/4/8/16 秒，上限 60 秒，最多 5 次），本次只提供工具，未改现有重试点 |

**“根治”不在本次承诺内**：以上是代码级修复，未做真机 profiling，是否根治以真机实测（Instruments Time Profiler / Energy Log / 电池用量）为准。附带修正：v5 留下的笔误 `FusedLikesStore.isSameRecording` 里未定义的 `bArtists` 已改为 `artistsB`，否则整个 target 编译失败（本次对账已在代码里确认该修正存在）。

### v12：新增功能入口按钮 UI 优化（参考 v1.1.1）（`ENHANCED-v12-entry-button-ui.md`）

只优化入口按钮的 UI，不新增功能、不改功能逻辑、不改设置键、不改默认值、不改跳转目标。

新增功能入口统一为三段式：彩色图标底（`Theme.accent` 底 + 白色图标）+ 标题 + 一行小字说明 + 右侧状态文字。状态内容：专业音效显示当前预设或“已关闭”、全平台我喜欢显示当前查看方式、聚合漫游显示当前电台、开关行显示“已开启/已关闭”、自定义功能栏显示已显示项数。覆盖设置根页四行、通用/外观页新增功能开关行、音乐库快捷入口（图标强调色，“更多”菜单里附带状态）、播放页「···」菜单增强功能分组、各子设置页“打开……”入口行。底部导航的分段选择器未加图标，状态由底部小字承担。未用 Xcode 编译验证，未在真机上看过实际效果，iOS 16 手指点击需真机确认。

### v13：无损 0ms 真无缝切歌（从 91vrvd/Coda v1.2.1 移植）（`ENHANCED-v13-gapless.md`）

| 功能 | 入口 | 默认状态 |
| --- | --- | --- |
| 无间隙播放（0ms 无缝衔接） | 设置 → 播放 → AutoMix 分组 → “无间隙播放（0ms 无缝衔接）” | 关闭，与 AutoMix 双向互斥 |

下一首提前 15 秒备好，上一首结束前 0.14 秒唤醒、重叠 0.08 秒、等功率淡化、速率均为 1。本地文件或无流缓存写入器的在线歌走单引擎（下一首直接排进同一个 player，采样级 0ms 衔接）；在线歌且主 deck 有流缓存写入器时回落双 deck（待命 deck 备好，0.08 秒交接）。手动切歌时先试提拔已备好的无缝过渡，提不起来走普通切歌；手动提拔时上一首不算完整收听。试听、单曲循环、个人 FM、离线队列、汽水 feed 结尾、睡眠定时本首结束、切音质、有待处理 seek 时不走无缝。刻意没搬 fork 的 `setRenderGain` 采样级淡出（本地没有 render 级增益接口，出局 deck 淡出用播放器音量 4 步递减近似）与 `cachedChunkReader`（本地解析已优先取下载/缓存副本）。**“0ms”是代码层面的采样级衔接设计，未用 Xcode 编译验证、未真机实测**；歌本身首尾静音、编码器延迟仍会影响听感。

**注意**：v13 是在总对账之后加的，下面的“对账结果”一节核对的是 v1–v12，不含 v13。v13 新增的设置键是 `settings.gaplessPlaybackEnabled`，与已有键无重名；改动的 9 个文件见 `ENHANCED-v13-gapless.md`。

## 明确没做的功能

以下一律没做，即使 91vrvd 的 1.2.1 / 1.1.1 里有也不做：

- 本机音频扫描（用户明确取消，之后也未重新点名）
- 自定义音源一键测速排序 / 音源优选（用户明确取消，之后也未重新点名）
- 变调/变速（含半音/音分升降调、BPM/调性识别、共振峰等）
- K 歌（含伴奏/分轨）
- Folia
- 按曲风的电台（见 v9 限制）
- Safari 风格底栏的“探索”按钮、CodaTweak 的“胶囊上滑进探索、左右滑切歌”手势（v2 未移植）
- 设置页搜索、最近使用等 91vrvd 未定位到的细节（v10 未做）

## 对账结果（本次总对账，纯文本核对，未编译）

### 检查了哪些共享文件

| 文件 | 核对结果 |
| --- | --- |
| `Sources/Coda/Core/Storage/SettingsManager.swift`（全文） | 全部增强设置键无重名：`settings.showMiniPlayerLyrics`、`settings.neverAutoFullscreenLyrics`、`settings.accountsSectionExpanded`、`settings.bottomBarStyle`、`settings.headphoneAutoPauseResume`、`settings.fusedLikesSortMode` / `settings.fusedLikesExtraPlaylists` / `settings.fusedLikesExcludedLikedPlaylists` / `settings.fusedLikesAutoRefreshOnLaunch`、`settings.motionCover` / `settings.lockScreenFullMotionCover` / `settings.motionCoverBreathingFallback`、`settings.roamingContentKind` / `settings.roamingExcludedProviders`、`settings.customToolbarOrder`；默认值与各组文档一致（底栏歌词关、永不全屏关、账号展开、底栏标准、耳机开、融合穿插混排、自动刷新关、动态封面关、锁屏全屏关、呼吸兜底开、漫游私人漫游优先、功能栏默认 3 项）；音效持久化键以 `audioEffects.` 开头由 `AudioEffectsStore` 自管，不在 `SettingsManager` 里，无冲突；漫游当前电台键 `settings.roamingStation` 由 `AggregatedRoamingStore` 自管。**对账之后 v13 又加了一个键 `settings.gaplessPlaybackEnabled`（默认关，与 AutoMix 互斥），与上述键无重名** |
| `Sources/Coda/Features/Pages/SettingsView.swift`（全文） | `SettingsPage` 全部 case 齐全（general、shortcuts、autoMix、customSources、plugins、storage、sync、runLog、about、licenses、fusedLikes、audioEffects、customToolbar、roaming），`SettingsPageView` 的 switch 全部有分支；根页分组与 v10 文档一致，播放组（AutoMix、专业音效、自定义功能栏）、音乐库与收藏组（全平台收藏歌单、聚合漫游）都在；通用/外观页分区与 v10 文档一致，全平台收藏歌单入口已移到根页，通用页不再重复放 |
| `Sources/Coda/Features/Navigation.swift`（全文） | `Destination.fusedLikes` → `FusedLikesView()`、`Destination.roaming` → `AggregatedRoamingView()` 均有路由；其余原有路由未动 |
| `Sources/Coda/Features/Pages/LibraryView.swift`（全文） | 音乐库快捷入口“全平台我喜欢”（`.fusedLikes`）与“聚合漫游”（`.roaming`）都在，无重复、无冲突 |
| `Sources/Coda/Core/Player/PlayerService.swift`（抽查） | 已确认：`refreshAudioEffects()`（v7）、`appendToPlayNext(_:)`（v9）、`headphoneMonitor` 及 `pauseForHeadphoneRemoval()` / `tryResumeAfterHeadphoneReconnect()` / `handleMacOutputDeviceChanged()`（v4）都在；`samplePlaybackClock` 的时长漂移阈值（v11 称已改为 1 秒）本次未定位到具体行，见遗留问题 |
| `Sources/Coda/Core/Storage/FusedLikesStore.swift`（全文） | `bArtists` → `artistsB` 笔误修正已在代码里（`isSameRecording`，含 v11 注释）；自动刷新 `maybeAutoRefreshOnActivation()`、10 分钟节流、`lastAutoRefreshAt`、去重与 `propagateChanges` 防误守则都在 |
| `Sources/Coda/Features/Player/CustomToolbar.swift`（全文） | 11 项候选齐全；`aggregatedRoaming.destination()` 已返回 `.roaming`（v8 文档里“待 v9 落地后接线”已兑现，菜单里不再是空项）；默认 3 项与 v8 文档一致 |
| `Sources/Coda/Core/Player/NowPlayingManager.swift`（前 180 行） | v11 锁屏写回节流状态（`lastElapsedPushAt` / `lastElapsedPushed` / `lastRatePushed`）在，切歌时节流归零在；v6 锁屏动态封面画面帧任务（`motionArtworkTask`）在 |
| `Sources/Coda/Core/Player/Streaming/AudioEffectsProcessor.swift`（全文） | v11 混响预设缓存（`loadedReverbPreset` / `reverbPresetLoaded`）在，预设不变时跳过 `loadFactoryPreset`；v7 防爆音 `globalGain` 补偿在 |
| `Sources/Coda/Core/Player/PerformanceGates.swift`（全文，新建） | `VisualWorkGate` 与 `ExponentialBackoff` 都在 |
| `Sources/Coda/Core/Storage/AggregatedRoamingStore.swift`（全文，新建） | 电台、换台/换一批/自动续播、参与平台勾选、`settings.roamingStation` 都在；复用 `FusedLikesStore.merge` 去重 |
| 新文件是否都存在（目录核对） | 都在：`HeadphoneAutoResume.swift`、`FusedLikesStore.swift`、`FusedLikesView.swift`、`AudioEffects.swift`、`AudioEffectsProcessor.swift`、`AudioEffectsView.swift`、`CustomToolbar.swift`、`AggregatedRoamingStore.swift`、`AggregatedRoamingView.swift`、`PerformanceGates.swift`；被改的原有文件都在：`SettingsManager.swift`、`SettingsView.swift`、`Navigation.swift`、`LibraryView.swift`、`PlayerService.swift`、`GlassTabBar.swift`、`PlayerBar.swift`、`NowPlayingView.swift`、`NowPlayingMotionCover.swift`、`NowPlayingFluidBackground.swift`、`NowPlayingManager.swift`、`MotionCoverStore.swift`、`MainWindow.swift`、`IOSMainWindow.swift`、`ScenePreservingScrollView.swift`、`MusicAccountsSection.swift`、`NowPlayingAddToPlaylistColumn.swift`、`AudioPlaybackDeck.swift`、`AudioPlaybackEngine.swift` |

### 发现的问题与处理

- **未发现功能互相覆盖或设置键冲突**：各组设置键、默认值、路由、入口经全文核对均无重名、无重复入口、无互相覆盖。
- **已修 1 处（本次对账，纯文本）**：`SettingsView.swift` 根页里 v10 留下的一段注释仍写着“聚合漫游的入口预留在……对应 case 落地后加一行即可”，但 v9 落地时入口已经加进去了，注释与代码不符。已把该注释改为“聚合漫游入口已落地，在‘音乐库与收藏’组与全平台收藏歌单同组”。只改注释，未改任何代码逻辑。
- **v8 文档已过时 1 处（文档层面，未改代码）**：`ENHANCED-v8-custom-toolbar.md` 里“聚合漫游待 v9 落地后接线、目前不显示”一段，在 v9 落地后已不适用——代码里 `destination()` 已返回 `.roaming`，菜单里勾选后即显示。以代码与 `ENHANCED-v9-aggregated-roaming.md` 为准，v8 文档的该段请按此理解（本次未改 v8 文档原文）。

### 遗留未修项（未编译、未逐行通读的部分）

- **全部未用 Xcode 编译验证**：本次对账只做了纯文本读写与逐行核对，没有构建、没有跑测试、没有部署。以下风险点只能在构建时确认：新文件是否被 Mac / iOS 两个 target 都收录（见下节构建说明：核心代码走 SwiftPM 的 `CodaCore` target，按目录自动收录，理论上无需手动登记，但仍需构建确认）、`SettingsView.swift` 的多尾随闭包与可选 Binding 写法、`CustomToolbar` 菜单里的环境对象注入、`MotionCoverFetcher.find` 返回元组后的解构、`NowPlayingManager` 里 `PlatformImage(cgImage:)` 等。
- `PlayerService.swift` 全文 3278 行，本次只抽查了 v4 / v7 / v9 的接线处；v11 称“时长漂移触发锁屏元数据重发的阈值由 0.1 秒改为 1 秒”，本次未定位到该行，请在构建/真机验证时以 v11 文档的验证方法确认。
- `NowPlayingView.swift` 全文很大，本次只确认文件存在且有 v8 改动时间戳，未逐行通读；播放页「···」菜单里“增强功能”分组的接线以 v8 文档与 `CustomToolbar.swift` 为准，构建时重点验证菜单里的开关与页面跳转。
- v10 文档里提到它“进行中用了一次终端命令（`ls` / `grep`，只读查看）”，与本次“只用纯文本读写”的任务要求不符，特此记录；本次对账未用任何终端命令。

## 在 Mac 上构建（不用自己替换文件）

这份 `~/workspace/coda` 就是完整工程，直接构建即可。核心代码在 `Sources/Coda`，属于根 `Package.swift` 的 `CodaCore` target（按目录自动收录新增的 `.swift` 文件），iOS 端通过 `ios/CodaIOS.xcworkspace` 依赖该包，因此**新增文件不需要手动登记到工程文件里**，也不需要把单个文件拷来拷去。

### Mac

```sh
cd ~/workspace/coda
swift build          # 只构建 macOS 可执行文件
make app             # 构建并打包成 .app（Scripts/build-app.sh）
```

或用 Xcode 打开根目录的 `Package.swift`，选 `Coda` scheme 构建运行。首次构建需联网拉取 Sparkle 依赖（版本已由 `Package.resolved` 锁定）。

### iPhone / iPad

用 Xcode 打开 `ios/CodaIOS.xcworkspace`，选 `CodaIOS` scheme 构建（详见 `ios/README.md`）。真机安装需填自己的开发团队与设备，命令与设备约定见 `ios/README.md` 与 `AGENTS.md`；本次任务不做部署，只写构建方法，具体安装步骤以那两份文件为准。

## 已知限制（构建前请先读）

- **全部未用 Xcode 编译验证**：每组文档都写明了这一点；构建时如遇编译错误，先看各组文档“已知限制 / 未验证项”里列出的重点检查点（新文件收录、路由、条件编译、环境对象注入等）。
- **卡顿修复未真机 profiling**：v11 是代码级修复，是否根治以真机 Instruments / 电池用量实测为准，不要理解为“卡顿已根治”。
- **同步跟随不是实时推送**：v5 靠刷新触发，v5 自动刷新只是在打开应用/回到前台时多刷一次。
- **锁屏是画面帧不是视频、8D 是近似、预设是经验曲线**：见 v6、v7 各节的如实说明。
- **仓库内 `AGENTS.md` 要求改完默认构建部署**，本次任务明确要求不构建、不部署、不连真机/模拟器，以任务要求为准；用户在 Mac 上自行构建验证。
