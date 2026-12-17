# Coda 增强版 v11：根治多项真机卡顿与后台高 CPU（代码级修复）

- 基础：官方 Coda 0.1.7（commit `1e8deb6`）+ 增强版 v1 / v2 / v4 / v5 / v6 / v7（另有并行的 v8 自定义功能栏、v9 聚合漫游、v10 设置页重构，本次未碰它们的范围；设置页结构未动，`SettingsView.swift` 未改）。
- 移植来源：91vrvd/Coda 关于卡顿与后台高 CPU 没有公开的逐项修复清单，本次未找到其具体实现文件；修复方向取自上游 0.1.7 之后版本发布说明里公开的同类做法（进度 30Hz、后台停动画与歌词、转场时去歌词模糊、角标合成为单图绘制），再按 0.1.7 本地代码重新实现，未整段照抄大段第三方代码，保留 AGPL-3.0 声明。
- 状态：**未用 Xcode 编译验证，未做真机 profiling，需用户在 Mac 上构建并在真机上验证。**未构建、未安装、未测试、未部署。
- 范围：只做性能修复，不删功能，不改任何功能的开关默认值与行为；正常播放、歌词同步、红心同步、音效、动态封面、融合歌单自动刷新全部保留。

## 改了哪些文件

| 文件 | 改动 |
| --- | --- |
| `Sources/Coda/Core/Player/PerformanceGates.swift`（新建） | 统一的视觉工作开关 `VisualWorkGate`、带上限的失败退避 `ExponentialBackoff` |
| `Sources/Coda/Core/Player/NowPlayingManager.swift` | `updateElapsed` 锁屏写回节流（每秒最多一次），切歌/停止时节流状态归零 |
| `Sources/Coda/Features/Player/NowPlayingMotionCover.swift` | 动态封面视频低电量时暂停解码；呼吸兜底接入 `VisualWorkGate`，Mac 窗口最小化/遮挡时也停 |
| `Sources/Coda/Features/Player/NowPlayingFluidBackground.swift` | 流光背景低电量时停掉逐帧 Metal 渲染，只留静态帧 |
| `Sources/Coda/Core/Player/Streaming/AudioEffectsProcessor.swift` | 混响出厂预设只在变化时载入，不再每 tick 重载 |
| `Sources/Coda/Core/Player/PlayerService.swift` | 时长漂移触发锁屏元数据重发的阈值由 0.1 秒改为 1 秒 |
| `Sources/Coda/Core/Storage/FusedLikesStore.swift` | 顺手修正 v5 留下的笔误：`bArtists` → `artistsB`（见“附带修正”） |

没有改 bundle ID、签名、许可证；没有删功能。

## 逐项修复

### 1. 锁屏已播放时间每 tick 写回系统（后台高 CPU / 跨进程写入）

- **现象**：播放时锁屏与控制中心的进度在走，但后台 CPU 一直偏高。
- **根因推断**：`PlayerService` 的时钟采样在歌词可见时 33ms 一次（30Hz），`samplePlaybackClock` 在进度漂移 > 0.45 秒时调 `NowPlayingManager.updateElapsed`，后者每次都把整份 `nowPlayingInfo` 字典写回 `MPNowPlayingInfoCenter`（跨进程写入），还每次重设 `playbackState`。锁屏并不需要高于 1 秒的精度。
- **改法**：`updateElapsed` 节流——速率变化（播放/暂停/中断）、已播放时间跳变 ≥ 1 秒（拖动进度、切歌）立即推送，其余调用只更新本地字典，最多每秒写回一次；暂停且进度不动时不再重复写回。切歌（`updateMetadata`）与停止（`clear()`）时节流状态归零，下一首不受上一首的窗口影响。
- **恢复条件**：下一次满足任一立即推送条件（速率变、跳变 ≥ 1 秒、满 1 秒）时恢复写回；锁屏进度最多滞后 1 秒。
- **如何验证**：真机播放一首歌，锁屏进度仍每秒前进；暂停后锁屏立即变暂停态；拖动进度后锁屏进度立即跳变；Instruments 的 Time Profiler 里 `MPNowPlayingInfoCenter` 相关写入次数明显下降。

### 2. 动态封面视频在低电量模式下继续解码

- **现象**：低电量模式下播放带动态封面的歌，后台/前台耗电仍高。
- **根因推断**：`LoopingVideoView.apply()` 只看 `playing`，低电量时 `AVQueuePlayer` + `AVPlayerLooper` 继续解码循环视频；v6 只停了呼吸兜底，没停视频本身。
- **改法**：iOS 与 Mac 两个 `LoopingVideoView` 的 `apply()` 改为 `playing && !isLowPowerModeEnabled` 才播放；监听 `NSProcessInfoPowerStateDidChange`，低电量开/关时重新求值。
- **恢复条件**：关闭低电量后通知触发 `apply()`，正在播放时视频恢复；切歌、回到前台同样会重新求值。
- **如何验证**：真机开低电量播放带动态封面的歌，视频停在静态帧、封面仍在；关低电量后视频恢复循环；Xcode Energy Log 里低电量时段的能耗下降。

### 3. 流光背景在低电量模式下仍以 30fps 做 Metal 渲染

- **现象**：低电量模式下播放页背景仍在流动，耗电高。
- **根因推断**：`FluidBackgroundNativeView` 低电量时只把 drawable 尺寸压到 640，但 `CADisplayLink` 仍以 30fps 跑，每帧照常做 Metal 渲染与频谱读取。
- **改法**：`updateLink()` 增加低电量门：低电量时不建 display link，只留静态帧；监听 `NSProcessInfoPowerStateDidChange`（`powerStateDidChange`），关闭低电量后重建链路恢复；`drawFrame()` 仍可在静态更新时画一帧。
- **恢复条件**：关闭低电量后通知或下一次 `update()` 重建链路；播放/暂停、切歌同样会重新求值。
- **如何验证**：真机开低电量进播放页，背景静止为静态封面色；关低电量后背景恢复流动；后台切回前台后背景正常。

### 4. 呼吸兜底的停/恢复条件各处自写一份，且 Mac 窗口遮挡时不停

- **现象**：Mac 上播放页窗口最小化或被遮挡后，呼吸动效仍在跑。
- **根因推断**：`MotionCoverBreathingFallback.active` 只看了播放、减弱动态、场景、低电量，没看窗口可见性；各处（视频、背景、呼吸）的停条件写法不一，容易漏。
- **改法**：新增 `PerformanceGates.swift` 的 `VisualWorkGate.shouldAnimate`（播放中、前台、窗口可见、非低电量、非减弱动态五者同时成立才动），呼吸兜底改用它，并观察 `MainWindowVisibility.shared.isVisible`。触发条件与恢复条件见文件头注释。
- **恢复条件**：回到前台、窗口重新可见、恢复播放、低电量关闭时，`active` 重新求值，`onChange` 恢复呼吸。
- **如何验证**：Mac 最小化播放页窗口后呼吸停止，恢复窗口后呼吸继续；iOS 切到后台再回来呼吸正常。

### 5. 拖动 EQ 滑杆时每 tick 重新配置混响单元

- **现象**：在“专业音效”页拖动 10 段 EQ 滑杆时有卡顿感。
- **根因推断**：`AudioEffectsProcessor.apply(snapshot:)` 每次都调 `AVAudioUnitReverb.loadFactoryPreset`，而 `apply` 在逐段手调的每一 tick、每次切歌建 deck 时都会跑；`loadFactoryPreset` 会重新配置混响单元，10 段增益与混响量本身只是写几个参数。
- **改法**：缓存上一次载入的预设（`loadedReverbPreset` / `reverbPresetLoaded`），预设不变时跳过 `loadFactoryPreset`，只更新 `wetDryMix`（拖动仍实时跟手）；`detach` / `resetForNewPlayer` 时缓存失效，下次挂接新单元时重新载入一次。
- **恢复条件**：换预设时缓存比对发现变化，立即载入新预设；不依赖任何定时恢复。
- **如何验证**：真机在音效页连续拖动 EQ 滑杆，拖动跟手、无明显掉帧；切换混响预设（小房间 → 大音乐厅）仍立即生效。

### 6. 时长漂移 0.1 秒就重发整份锁屏元数据

- **现象**：播放 VBR 等时长会漂移的音源时，后台偶有额外 CPU 尖峰。
- **根因推断**：`PlayerService.samplePlaybackClock` 在 `engine.playbackDuration` 与当前 `duration` 差 > 0.1 秒时就调 `updateMetadata`，后者重建封面加载任务并重写整份锁屏元数据；0.1 秒的精度对锁屏总时长没有意义。
- **改法**：阈值改为 1 秒。真实时长变化（换音源、换音质导致的总时长变化通常远大于 1 秒）仍会跟上。
- **恢复条件**：时长差再次超过 1 秒时立即重发，不依赖定时恢复。
- **如何验证**：播放 VBR 歌曲，锁屏总时长稳定显示，不再反复刷新；切换音质后总时长仍正确更新。

### 7. 失败重试的退避工具（本次只提供，不改现有重试点）

- **现象**：多处网络失败重试若无上限，会在弱网下形成重试风暴。
- **根因推断**：各重试点自写间隔，容易写成固定间隔无限重试。
- **改法**：`PerformanceGates.swift` 新增 `ExponentialBackoff`：首次 1 秒、每次翻倍、上限 60 秒、最多 5 次，超限返回 nil 停手；成功后 `reset()`。本次未改动现有重试调用点（动态封面已有 5 分钟失败缓存、融合歌单已有 10 分钟节流，见下节），只把工具备好供后续接线。
- **如何验证**：后续接线时在弱网下观察重试间隔为 1 / 2 / 4 / 8 / 16 秒后停止，不再无限重试。

## 已检查、无需改动（代码上已有处理）

以下热点在读代码时已确认已有处理，本次未重复改，避免改坏：

| 热点 | 已有处理 |
| --- | --- |
| 播放时钟高频采样 | `PlayerService.clockSampleInterval` 已自适应：歌词可见 33ms、平时 200ms、后台 500ms、空闲 1 秒；`PlaybackClock` 与 `PlayerService` 分离，高频进度只重绘 scrubber/歌词 |
| 频谱 FFT 后台空转 | `AudioSpectrum.isSamplingEnabled` 由 `syncSpectrumSamplingEnabled` 在每次时钟采样时同步：iOS 后台 / Mac 窗口不可见时 FFT 跳过；高采样率已有 hop 跳过 |
| 流光背景逐帧渲染 | 已是 30fps 上限、后台挂起（`suspendRendering`）、drawable 尺寸低电量压到 640、封面纹理缓存上限 4 张 |
| 歌词逐行模糊转场卡顿 | 上游做法是转场时暂去逐行模糊；0.1.7 本地 `LyricsScrollInterfaceVisibilityTracker` 与歌词列已有可见性跟踪，本次未发现可安全单点改动的重复模糊，留待真机验证后定点修 |
| 动态封面网络重试 | `MotionCoverStore`：在途请求去重（`inflight`）、失败缓存 5 分钟、无视频缓存 7 天、未匹配缓存 1 天、视频目录上限 300MB 且按最久未用清理 |
| 融合歌单自动刷新 | `FusedLikesStore.maybeAutoRefreshOnActivation`：开关默认关、10 分钟节流、进行中守则、无网/低数据模式跳过、每刷最多同步 10 首 |
| 底栏进度条 | `AppleMusicCapsuleScrubber` 的 tick 间隔已按宽度自适应（0.15–0.5 秒），且只在播放中、非拖动、播放页未打开、窗口可见、非后台时跑 |
| AutoMix 交接进度 | `AutoMixTransitionStatus` 只在整百分比变化时发布，80ms 的引擎回调不直接重绘 |
| 音效关闭时零开销 | `AudioEffectsProcessor` 关闭时节点不挂接、原声直通；暂停时引擎不渲染（v7 已有） |

## 附带修正（与性能无关，构建会失败，不改无法验证本次工作）

- `Sources/Coda/Core/Storage/FusedLikesStore.swift` 的 `isSameRecording` 里，`artistsB` 声明后下一行写成了未定义的 `bArtists`（`guard !artistsA.isDisjoint(with: bArtists)`）。未定义的标识符会让整个 target 编译失败。本次只把这一个标识符改成 `artistsB`，去重逻辑本身不变。**构建时请先确认这一点已在代码里**；若 v5 的原始文件在别的分支仍是 `bArtists`，请以本次修正为准。

## 必须在真机上验证的项（代码上无法确认）

以下只能在真机上用 Instruments / 电池用量确认，**不要把本次工作理解为“卡顿已根治”**：

- Time Profiler：播放 10 分钟，确认 `NowPlayingManager.updateElapsed`、频谱 FFT、流光背景渲染、动态封面视频解码的 CPU 占比是否下降；歌词可见（33ms 采样）与歌词隐藏（200ms）两档分别测。
- Energy Log / 设置 → 电池：锁屏播放 30 分钟与后台播放 30 分钟的耗电，与改前同条件对比；低电量模式下播放带动态封面的歌，确认视频与背景都停在静态帧。
- 卡顿：iPhone / iPad 真机连续切歌 20 次、拖动 EQ 滑杆、打开/关闭播放页，观察掉帧与发热；Mac 窄窗口/宽窗口下播放页滚动是否仍有掉帧。
- 恢复性：低电量开→关、后台→前台、窗口最小化→恢复、暂停→播放，每个组合确认动画/视频/歌词都恢复，不出现“一停就再也不恢复”。
- 锁屏：节流后锁屏进度仍每秒前进，暂停/拖动/切歌立即跟随；低电量下锁屏封面仍为静态封面。

## 已知限制 / 未验证项

- **未用 Xcode 编译验证**，需用户在 Mac 上构建验证。重点看：`PerformanceGates.swift` 是否被 Mac / iOS 两个 target 收录、`Notification.Name.NSProcessInfoPowerStateDidChange` 的写法、`AVAudioUnitReverbPreset` 的可选值比较、`VisualWorkGate` 在呼吸兜底里的接线。
- **未做真机 profiling**：以上“根因推断”均来自读代码与上游公开做法，未用 Instruments 实测；真机热点可能在别处（如某平台 API 的解析、图片解码、歌词逐字渲染），若实测热点不在此处，请按实测结果定点修，不要凭本文档扩范围。
- **“根治”不在本次承诺内**：本次是代码级、可验证的一批修复；是否根治以真机实测为准。
- **与并行任务的边界**：未改 `SettingsView.swift`（v10 设置页重构在动它）、未碰自定义功能栏与聚合漫游的文件；`PlayerService.swift` 只改了时长阈值一行，未动播放逻辑。
