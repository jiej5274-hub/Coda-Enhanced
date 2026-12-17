# v13：无损 0ms 真无缝切歌（从 91vrvd/Coda v1.2.1 移植）

- **参考实现**：`https://github.com/jiej5274-hub/Coda`（91vrvd/Coda v1.2.1 的 fork，main 分支）。移植前逐个文件直接读过 fork 原文核对（不是凭 CHANGELOG 猜的），按本地 0.1.7 的代码结构适配，没有大段照抄。
- **状态：未用 Xcode 编译验证、未真机实测。**下面“0ms”是代码层面的采样级衔接设计，不是实测结论。

## 是什么

开启后，下一首歌在上一首结束前就备好，切歌时不断气：Live 演唱会、概念专辑这种首尾相连的歌，上一首最后一帧播完，下一首同一时刻接上，中间没有停顿、没有重新加载、没有交叉淡化、没有变速。

- 上一首结束前 **0.14 秒**唤醒、重叠 **0.08 秒**、等功率淡化（`AutoMixFadeEnvelope` 的 smoothstep S 曲线，防爆音），双向速率均为 1。
- 提前 **15 秒**准备下一首（解析地址、下载/取缓存、排队），所以 0.14 秒的唤醒点来得及。
- 比 AutoMix 更省电：不分析音频、不变速、不跑交叉淡化。

## 开关在哪

| 项目 | 内容 |
| --- | --- |
| 入口 | 设置 → 播放 → AutoMix 分组 → **“无间隙播放（0ms 无缝衔接）”**（在 AutoMix 开关上面一行） |
| 设置键 | `settings.gaplessPlaybackEnabled`（`SettingsManager.Keys.gaplessPlayback`） |
| 默认 | **关闭**，旧版本升级后行为不变 |
| 与 AutoMix 的关系 | **双向互斥**：开无缝即关 AutoMix，开 AutoMix 即关无缝；两个开关的 `didSet` 里互相把对方关掉。旧存量里若两个都开着，启动时以 AutoMix 为准（无缝关） |

## 怎么实现的（两条路，按情况自动选）

### 1. 单引擎（首选）：下一首排进同一个 player

本地文件、或没有流缓存写入器的在线歌，走这条路：

- `AutoMixPlaybackCoordinator.prepareDeckIfNeeded` 里，计划是无缝计划、且下一首是本地文件（`url.isFileURL`）或没有流缓存写入器（`streamCache == nil`）时，调 `AudioPlaybackEngine.queueGapless`，把下一首直接排进主 deck 自己的 `AudioPlayer` 队列（`AudioPlayer.queue(url:)`，本地本来就有）。
- 渲染链路不断：当前条目最后一帧播完时，已预缓冲好的下一首在同一个渲染回调里接上，0ms 间隙，不用多一个 `AVAudioEngine`。
- 排队时频谱通道与流缓存写入器要清掉：单引擎衔接不需要它们，留着反而会把下一首的流写进当前这首的缓存。
- 下一首开始播放时，`AudioPlaybackDeck.audioPlayerDidStartPlaying` 按条目 id 认出它就是排队的那首（`AudioEntryProvider` 建条目用的就是地址本身，`AudioEntryId(id: url.absoluteString)`，`removeFromQueue` 也是这么认的），换上新歌的标识与地址，发 `onGaplessAdvanced`，协调器清掉准备状态、把接管与完成回调一起发给 `PlayerService`，播放器接管新歌。
- 旧歌播完时 player 本来就会先发“播完”回调，但那时 `stopReason` 还是 `.none`（只有真正播到流尽头、引擎停下来时才是 `.eof`），deck 里 `stopReason == .eof` 的守卫挡住了它，不会误触发一次普通切歌——这点 fork 与本地是一样的写法，不用另加守卫。

### 2. 双 deck（回落）：下一首在待命 deck 上备好，0.08 秒交接

在线歌、且主 deck 正在把当前流写入缓存（有流缓存写入器，排进同一个 player 会串到当前这首的缓存里）时，走这条路：

- 下一首按无缝计划在待命 deck 上加载、备好；引擎的 100ms 时钟在上一首播到 `duration − 0.14 秒` 时启动交接。
- `AutoMixDeckTransitionController.startGapless`：接手 deck 以满音量立即播放（1 倍速），出局 deck 在 0.08 秒内淡出、90ms 后清掉；全程不碰出局 deck 的速率与播放（`play()` 会把已停的 deck 从 0:00 重播，所以不能调它），不做 EQ、不显示 AutoMix 横幅、不发布横幅进度。
- 出局那首播完时如果无缝计划还没开始（比如实际时长比歌单时长短），`finishIfOutgoingEnded` 直接让待命 deck 接管，不等 0.14 秒的唤醒点。
- 手动点下一首时，`PlayerService.advanceToNext` 先试 `promotePreparedIfReady`：待命 deck 上已备好的无缝过渡立即提拔（`handoffGapless`，增益立即换手，零延迟）；单引擎排队的歌提不起来（player 队列只有当前条目播完才前进），返回 false 后走普通切歌。

### 手动切歌不算完整收听

手动提拔切歌时，上一首是用户切掉的，不应记一次完整收听：`PlayerService` 里 `isManualGaplessPromote` 标记在提拔前后开关，`adoptAutoMixTrack` 里 `scrobbleIfNeeded(completed: !isManualGaplessPromote)`。提拔是同步的（直接交接并调用接管），标记在调用前后开关即可。

## 改了哪些文件（9 个）

| 文件 | 改动 |
| --- | --- |
| `Sources/Coda/Core/Player/Streaming/Playback/AudioPlayer/AudioPlayer.swift` | 新增公开方法 `clearQueuedEntries()`：丢掉所有还在排队的条目（待播与已预缓冲的），不碰正在播的条目。用来取消一首已排队等无缝衔接的下一首 |
| `Sources/Coda/Core/Player/Streaming/AudioPlaybackDeck.swift` | 新增 `onGaplessAdvanced` 回调；`queuedGapless`（排队等衔接的下一首）、`hasActiveHTTPDataSink`、`hasQueuedGapless`；`queueGapless`（同一 player 内排队）、`cancelGaplessQueue`、`fadeOut`（双 deck 交接时把出局 deck 淡出）；`seek` 开头先取消排队（跳转后剩余时长变了，排队作废）；`clear` 时排队与淡出任务一起作废；`audioPlayerDidStartPlaying` 里排队的下一首接续开始时认作衔接完成 |
| `Sources/Coda/Core/Player/AutoMix/AudioPlaybackEngine.swift` | 新增 `onGaplessAdvanced`；`hasPreparedAutoMix` 包含“主 deck 里排队等衔接的下一首”；`queueGapless`（本地文件、或主 deck 无流缓存写入器时才排）、`cancelGaplessQueue`、`promotePreparedGapless`；`cancelAutoMix` 先取消单引擎排队；deck 的 `onGaplessAdvanced` 转发给协调器 |
| `Sources/Coda/Core/Player/AutoMix/AutoMixDeckTransitionController.swift` | `prepare` 的守卫放宽到 `plan.duration > 0 \|\| plan.isGapless`；`resumeIncomingIfNeeded` 跳过无缝计划；`start()` 里无缝计划走 `startGapless`，不做 EQ、不发 `onTransitionBegan`；`runEnvelope` 里无缝计划跳过 EQ 与横幅进度；`finishIfOutgoingEnded` 的无缝分支（进行中走 `finishGapless`，还没开始走 `handoffGapless`）；新增 `promotePreparedGapless` / `handoffGapless` / `startGapless` / `finishGapless` |
| `Sources/Coda/Core/Player/AutoMix/AutoMixTransitionPlanner.swift` | `AutoMixTransitionPlan` 新增默认 `false` 的 `isGapless`（带默认值，现有构造调用不用改）；新增 `gapless(outgoingDuration:)`：`kind .fixed`、唤醒点 `max(时长 − 0.14, 0)`、重叠 0.08 秒、起始 0、速率均为 1、等功率淡化、`isGapless: true` |
| `Sources/Coda/Core/Player/AutoMix/AutoMixPlaybackCoordinator.swift` | `prepareIfNeeded(..., gaplessOnly:)`：无缝模式提前 15 秒准备（`latestPreloadLeadTime` 与触发线都是 15 秒），无缝计划不做音频分析、直接出 `gapless` 计划；`prepareDeckIfNeeded` 里单引擎分支（本地文件或无流缓存写入器时排队，成功即备好，不再走双 deck）；新增 `promotePreparedIfReady(for:wantsPlayback:)`；`bindEngine` 里新增 `engine.onGaplessAdvanced` 绑定（清状态、发接管与完成回调）；`onAutoMixPlaybackHandoff` 的处理按 fork 对齐：不再要求 `transitionHasBegun`，接管到时在这里把它置 true——无缝交接不发 `onTransitionBegan`，旧守卫会把无缝的接管漏掉 |
| `Sources/Coda/Core/Storage/SettingsManager.swift` | 新增键 `settings.gaplessPlaybackEnabled`；新增 `gaplessPlaybackEnabled`（默认关）与 `automixEnabled` 的双向互斥；启动时两个都开以 AutoMix 为准 |
| `Sources/Coda/Features/Pages/AutoMixSettingsSection.swift` | AutoMix 分组里 AutoMix 开关上方加“无间隙播放（0ms 无缝衔接）”开关；只加开关，未动 v10 的分组结构 |
| `Sources/Coda/Core/Player/PlayerService.swift` | `setUpAutoMix` 改为 `Publishers.CombineLatest` 同时监听两个开关，任一变化取消当前准备、任一开着重新准备；`prepareAutoMixIfNeeded` 里 `gaplessOn = !automixOn && gaplessPlaybackEnabled`，传 `gaplessOnly`；`advanceToNext` 手动切歌时先试提拔已备好的无缝过渡；新增 `isManualGaplessPromote`，手动提拔时上一首不算完整收听 |

## 哪些场景不走无缝（按 fork 的排除条件）

以下情况不备无缝计划、不断气，播完按普通流程切歌：

- 试听片段（VIP 试听）：`autoMixTarget()` 排除 `isTrial`
- 单曲循环：`autoMixTarget()` 排除 `repeatMode == .one`，协调器也守卫 `repeatsCurrentSong`
- 个人 FM：`autoMixTarget()` 排除 `isFMMode`（FM 按需取歌）
- 离线队列（无网时只播下载）：`autoMixTarget()` 排除 `usesOfflineQueue`
- 汽水 feed 结尾 / 正在加载汽水场景：`autoMixTarget()` 排除 `pendingQishuiScene` 与 feed 结尾
- 睡眠定时“播完本首就停”：`autoMixTarget()` 排除 `sleepTimer.state == .endOfCurrentTrack`
- 正在切音质（`isSwitchingAudioQuality`）：不备，等切完再说
- 有待处理的 seek（`pendingSeek != nil`）：跳转后剩余时长变了，不备，等 seek 完成
- AutoMix 开着：互斥，无缝不开
- 没在播放：协调器要求 `isPlaying && engine.state == .playing`
- 下一首解析失败 / 备好又失败：按原有 AutoMix 失败处理，`attempt` 保留不每 tick 重试，播完普通切歌
- 单引擎排队失败（在线歌且主 deck 有流缓存写入器）：回落双 deck；双 deck 也没备好时播完普通切歌
- 手动切歌时单引擎排队提不起来：走普通切歌（见上）

## 刻意没从 fork 搬过来的东西

| fork 有的 | 本地没搬 | 原因 |
| --- | --- | --- |
| `AudioPlayerRenderProcessor.applyGainRamp` / `AudioPlayer.setRenderGain`（采样级增益淡出） | 没搬 | 本地没有 render 级增益接口；双 deck 交接只用现成的 smoothstep `AutoMixFadeEnvelope`，出局 deck 的 0.08 秒淡出用播放器音量分 4 步递减近似（`AudioPlaybackDeck.fadeOut`），0.08 秒的尾巴上几乎听不出差别 |
| `cachedChunkReader`（待命 deck 读已缓存的流片段） | 没搬 | 本地解析下一首时已优先取下载/缓存副本（`resolveAutoMixIncomingSource`），不需要再给待命 deck 一个读缓存的回调 |
| fork 的 `AudioPlayer.queue(url:)` 返回 `AudioEntryId` | 没搬 | 本地 `queue(url:)` 返回 Void；条目 id 直接按 `url.absoluteString` 拼，`AudioEntryProvider` 建条目用的就是地址本身（`removeFromQueue` 也是这么认的），衔接完成时能对上 |
| fork 引擎时钟只在有备好的过渡时才轮询 | 没搬 | 本地引擎时钟本来就是常驻 100ms 轮询（`startClock` 在 `load` 时启动），行为未变；无缝交接的 0.14 秒唤醒点靠它触发 |

## 与其他功能的关系

- **专业音效 / 10 段 EQ**：未动。无缝衔接只换“哪首歌在播”，不碰音效链路；每个 deck 的音效节点随 player 新建时重接（v7 已有），切歌不掉预设。
- **AutoMix**：共用同一套协调器/双 deck 骨架，只是多一个 `gaplessOnly` 分支；互斥保证同一时间只有一种衔接在跑。
- **耳机摘戴自动续播（v4）**：未动。无缝衔接是“播完自动进下一首”，耳机续播是“戴上恢复播放”，两条线不交叉。
- **设置页 v10 分组**：未动，只在 AutoMix 分组里加了一个开关。
- **自定义功能栏（v8）**：未动，无缝切歌没有进功能栏候选（它是设置开关，不是播放页操作）。

## 已知限制 / 未验证项（构建与真机时重点看）

- **未用 Xcode 编译验证、未真机实测**：以上全部是代码层面的移植，是否编得过、0ms 是否真听不到间隙、Live 演唱会的衔接是否不断气，都要用户在 Mac 上构建、真机上听过才算数。
- **“0ms”是代码层面的采样级衔接设计**：单引擎是同一渲染回调里换条目，双 deck 是 0.08 秒重叠交接；实际听感还受歌曲本身首尾静音、编码器延迟（MP3 帧延迟等）、网络抖动影响——歌本身开头有 200ms 静音的话，听起来还是有空档，那不是衔接的问题。
- **淡出是近似**：双 deck 交接时出局 deck 的淡出是播放器音量 4 步递减，不是 fork 的采样级 `setRenderGain`；0.08 秒很短，理论上听不出，但没实测过。
- **单引擎衔接的“播完”回调靠 `stopReason` 区分**：旧歌播完时 player 先发“播完”回调，此时 `stopReason` 还是 `.none`（只有真正播到流尽头、引擎停下来时才是 `.eof`），deck 的守卫挡住了它；这点与 fork 写法一致，但本地 `AudioPlayer` 的 `processFinishPlaying` 与 fork 的是同一结构，仍需真机确认衔接瞬间没有一次多余的切歌。
- **`PlayerService` 的 `advanceToNext` 提拔分支**：只在“手动切歌、正在播放、无缝开着”时走；自动播完不走这条线（自动播完靠 0.14 秒唤醒点与排队）。
- **无缝计划不跑音频分析**：`gaplessOnly` 时跳过 `AutoMixAudioAnalyzer`，所以 smart 模式的节拍对齐、变速都不参与——这是设计如此（无缝就是不要变速、不要交叉淡化）。
