# Coda 增强版 v6：iOS 26+ 锁屏全屏动态封面 & 多区动态封面增强

- 基础：官方 Coda 0.1.7（commit `1e8deb6`）+ 增强版 v1 / v2 / v4（见 `ENHANCED-v1.md`、`ENHANCED-v2-bottombar.md`、`ENHANCED-v4-headphone-resume.md`）。
- 移植来源：91vrvd/Coda v1.2.0 的公开说明只有一句话（“支持 iOS 26+ 锁屏大封面全屏与动态视频封面；动态封面支持 `cn → hk → us` 多区匹配、Mac/iPad 适配与无官方视频时的轻呼吸动效兜底”），未找到其具体实现文件，因此按该描述 + 0.1.7 已有代码（`MotionCoverMatcher` / `MotionCoverStore` / `NowPlayingMotionCover` / `NowPlayingManager`）重新实现，未整段照抄大段第三方代码，保留 AGPL-3.0 声明。
- 状态：**未用 Xcode 编译验证，需用户在 Mac 上构建验证。**未构建、未安装、未测试、未部署。
- 范围：只做这一项。未碰音乐库、歌单、收藏、「我喜欢」相关文件（同期并行的全平台收藏歌单任务在改那些文件）。

## 改了哪些文件

| 文件 | 改动 |
| --- | --- |
| `Sources/Coda/Core/MotionCover/MotionCoverStore.swift` | 多区匹配：`MotionCoverFetcher.find` 按 `cn → hk → us` 逐区尝试，返回命中分区；`MotionCoverStore.Entry` 新增 `region` 字段（旧缓存无该字段时按 nil 解码）；`page` 改为按指定分区请求、重定向跟随一次 |
| `Sources/Coda/Core/Storage/SettingsManager.swift` | `motionCoverEnabled` 改为全平台（原先只限 iOS）；新增 `lockScreenFullMotionCover`（iOS、默认关闭）、`motionCoverBreathingFallback`（全平台、默认开启） |
| `Sources/Coda/Features/Pages/SettingsView.swift` | Mac 外观页新增“动态封面”“无视频时轻呼吸动效”；iOS 实验性分区扩展到 iPad，新增“锁屏全屏动态封面”“无视频时轻呼吸动效” |
| `Sources/Coda/Features/Player/NowPlayingMotionCover.swift` | 全文件改为全平台：`MotionCover` / `MotionCoverModel` 不再只限 iOS；`LoopingVideo` 在 Mac 用 NSView + 子 `AVPlayerLayer` 实现；iOS 仍用 UIView；`NowPlayingMotionCover` 新增 `fillsWindow`（Mac 大画布铺满窗口）；新增 `MotionCoverBreathingFallback` 轻呼吸兜底视图 |
| `Sources/Coda/Features/Player/NowPlayingView.swift` | `motionCoverEnabled` 放开到 iPad；Mac 新增动态封面加载任务与大画布 overlay；iOS / Mac 背景层在无视频时挂轻呼吸兜底 |
| `Sources/Coda/Core/Player/NowPlayingManager.swift` | iOS 26+ 时把动态视频的画面帧作为锁屏全屏封面；切歌/暂停时跟随更新；停止时取消任务 |

每处改动都在代码里用“增强版 动态封面多区 / 锁屏全屏”中文注释标明。

## 开启方式

- 动态封面总开关：设置 → 通用（iOS / iPad）→ 实验性功能 → “动态封面”；Mac：设置 → 外观 → “动态封面”。**默认关闭**，与 0.1.7 实验性功能一致。
- 锁屏全屏：iOS 设置 → 通用 → 实验性功能 → “锁屏全屏动态封面”，默认关闭，需同时开启“动态封面”才生效。
- 轻呼吸兜底：设置 → 通用 / 外观 → “无视频时轻呼吸动效”，默认开启。

## 多区匹配顺序

`cn → hk → us`，逐区尝试，规则：

- 某个区拿到视频立刻停下，命中分区记入缓存条目（`Entry.region`），日志里会写“已匹配动态封面（Apple Music 专辑 …，分区 …）”。
- 某个区“找到专辑但无动态视频”或“没匹配到”时继续试下一个区，不直接放弃。
- 某个区网络失败时记下错误继续试下一个区；三个区都失败才按网络失败处理（5 分钟内不再重试，与原有失败缓存一致）。
- 全部区都“找到专辑但无视频”记为无视频（7 天内不再查）；全部区都没匹配到记为未匹配（1 天内不再查）。缓存仍按专辑键保存，与原有逻辑一致。

原版行为对比：原版只从 `cn` 起步、靠重定向学习分区，cn 没有就直接放弃；现在 cn 没有还会试 hk、us。

## iOS 26+ 锁屏全屏动态封面

- 播放时锁屏用动态视频的画面帧作为高分辨率封面（1080×1440），iOS 26 的锁屏全屏封面展示会用它全屏显示；切歌时 `updateMetadata` 重新走一遍，暂停时封面保留、画面帧不继续更新。
- **如实说明**：公开 API（`MPNowPlayingInfoCenter`）只能传静态封面，无法把视频本身放到锁屏，所以锁屏上是动态视频的画面帧，不是正在播放的视频；视频本身只在 App 内播放页播放。不要把这点理解为“锁屏在播视频”。
- iOS 26 以下、开关关闭、动态封面关闭或匹配不到视频时，全部回落到原有静态封面，不崩溃、不改原有锁屏行为。

## Mac / iPad 适配

- iPad：动态封面开关的实验性分区从“只限 iPhone”放开到 iPad；竖屏（高大于宽）播放页同样用 3:4 画幅的动态封面，横屏仍走原有常规布局。
- Mac：`motionCoverEnabled` 改为全平台设置；打开播放页时同样查找动态封面，视频铺满播放页大画布（`fillsWindow: true`，高度 = 窗口高度，宽幅裁切）；视频层用 NSView + 子 `AVPlayerLayer` 实现，静音、循环、不抢外放、不阻止屏幕锁定，与 iOS 版行为一致。
- Mac 窄窗口仍用原有迷你播放栏 + 导航栏，动态封面只在播放页大画布生效。

## 无官方视频时的轻呼吸动效兜底

- 没有官方动态视频时（匹配不到、或切歌后查找中的短暂空窗），播放页背景层显示封面原图的轻呼吸动效：缓慢缩放 1.0 → 1.06、明暗呼吸 ±0.04，6 秒一轮，不黑屏、不静止死图。
- 只在播放中、未开启减弱动态、当前场景活跃且未开启低电量模式时动；暂停、切到后台、低电量模式或减弱动态开启时停在静态帧，避免发热耗电。
- 兜底只影响画面，不影响播放、歌词与锁屏。

## 已知限制 / 未验证项

- **未用 Xcode 编译验证**，需用户在 Mac 上构建验证；以下均为按代码推断，未真机确认。
- **锁屏全屏在真机上的表现**：iOS 26 锁屏全屏封面是否以该帧全屏显示、以及暂停/切歌时是否立即跟随，需在 iOS 26 真机上确认；26 以下一定回落到静态封面。
- **多区匹配的耗时与流量**：cn 没命中时会再试 hk、us，最多 3 倍于单区查找的请求量与等待时间；每张专辑的视频约 10 MB，仅下载一次，低数据模式下不下载（与原有逻辑一致）。
- **切歌空窗**：切歌后查找中的约 600ms 内，呼吸兜底会先出现，视频到后再切换为视频；同专辑内切歌不重新查找，视频保持连续。
- **Mac 耳机孔/外接屏**：与动态封面无关；Mac 视频层在窗口最小化、被遮挡时由系统暂停视频播放，恢复后继续。
- **与同期任务的边界**：未改音乐库、歌单、收藏、「我喜欢」相关文件；`SettingsManager.swift` 与 `SettingsView.swift` 改动前已重读最新内容，只追加了本功能的设置项，未覆盖底栏三选一、耳机续播、全平台收藏歌单的设置。
