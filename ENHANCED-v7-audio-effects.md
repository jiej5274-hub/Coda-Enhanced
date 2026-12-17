# Coda 增强版 v7：38 套专业音乐音效 + 10 段均衡器

- 基础：官方 Coda 0.1.7（commit `1e8deb6`）+ 增强版 v1/v2/v4/v5/v6。
- 移植来源：91vrvd/Coda v1.2.1 的公开说明（“38 套专业音乐音效 + 10 段均衡器”）。
  91vrvd 的具体实现文件未在公开搜索中直接定位到，本次实现是按其公开说明 +
  0.1.7 已有音频链路（双 Deck + `AudioPlayer` 手动渲染 + AutoMix 3 段 EQ）重写，
  未整段照抄大段第三方代码，保留 AGPL-3.0 声明。
- 状态：**未用 Xcode 编译验证，需用户在 Mac 上构建验证。**未构建、未安装、未测试、未部署。
- 范围：只做音效与 10 段 EQ。**不做**变调/变速、K 歌、Folia、伴奏/分轨。

## 改了哪些文件

| 文件 | 改动 |
| --- | --- |
| `Sources/Coda/Core/Player/AudioEffects.swift`（新建） | 38 套内置预设数据表、10 段 EQ 频率表、混响/声场模型、`AudioEffectsStore`（开关、选中预设、逐段手调、自定义预设的 UserDefaults 持久化） |
| `Sources/Coda/Core/Player/Streaming/AudioEffectsProcessor.swift`（新建） | DSP 节点：10 段 `AVAudioUnitEQ` + `AVAudioUnitReverb` + `AVAudioUnitDelay`，挂接/摘除/写参数、防爆音 globalGain 补偿 |
| `Sources/Coda/Core/Player/Streaming/AudioPlaybackDeck.swift` | 每个 deck 各挂一份处理器；`load` 时按当前设置重接，`clear` 时清引用；新增 `applyAudioEffects()` |
| `Sources/Coda/Core/Player/AutoMix/AudioPlaybackEngine.swift` | 新增 `applyAudioEffects()`，把设置推到两个 deck（主 deck + AutoMix 待命 deck） |
| `Sources/Coda/Core/Player/PlayerService.swift` | 新增 `refreshAudioEffects()`，由 `AudioEffectsStore` 在设置变化时调用 |
| `Sources/Coda/Features/Pages/AudioEffectsView.swift`（新建） | 设置页“专业音效”：总开关、预设列表、10 段 EQ 滑杆、混响/声场滑杆、自定义预设保存/改名/删除 |
| `Sources/Coda/Features/Pages/SettingsView.swift` | 设置页新增 `SettingsPage.audioEffects`，根页加“专业音效”入口行（状态行显示当前预设或“已关闭”） |

未改 `SettingsManager.swift`（避免与并行任务同时改同一文件冲突；音效持久化键全部以 `audioEffects.` 开头，由 `AudioEffectsStore` 自管）。未改 bundle ID、签名、许可证，未删除原有功能，未内置自定义音源脚本、第三方插件、预设仓库地址。

## 入口和用法

设置根页 → “专业音效”（AutoMix 旁边，状态行显示当前预设或“已关闭”）。

- **总开关**：默认关闭。关闭时 DSP 节点不挂接，原声直通，零额外 CPU；开启时才接入 EQ/混响/声场节点。
- **选预设**：按分组点选，立即生效，切歌、换音源、换音质时不掉预设（每次新建 player 都按当前设置重接）。
- **逐段手调**：10 段 EQ 滑杆（31 Hz / 62 Hz / 125 Hz / 250 Hz / 500 Hz / 1 kHz / 2 kHz / 4 kHz / 8 kHz / 16 kHz，±12 dB，步进 0.5 dB）及混响、声场宽度滑杆；一动手调，预设名后标“已自定义”，点“恢复到预设原始参数”可撤销。
- **自定义预设**：在“我的预设”区输入名字点“保存当前参数”；点行内“改名”可改名，左滑可删除；选中自定义预设后手调、改名、删除都即时生效并持久保存。
- **暂停时不耗电**：暂停时播放引擎不渲染，DSP 不跑；恢复播放时节点已在链路上，直接生效，无需重新开启。

91vrvd 的播放页「··· → 音效」入口在 0.1.7 里对应的是 v1.1.1 才有的可自定义功能栏，
本次不另起功能栏，统一走设置页入口。

## 38 套预设清单

10 段增益均为常规 EQ 曲线经验值（dB），不是任何厂商的私有调音数据；
“哈曼 2019”“苹果母带”等只是按公开目标曲线方向做的近似，真机听感以实测为准。

| 分组 | 预设 |
| --- | --- |
| 原声与校准（6） | 原声直通、苹果母带 Hi-Fi、哈曼 2019、iPhone 校准、MacBook 校准、AirPods 校准 |
| 人声（5） | 人声增强、清晰人声、播客人声、甜美女声、浑厚男声 |
| 重低音（5） | 重低音、超重低音、电子低音、嘻哈低音、舞曲低音 |
| 空间声场（6） | 3D 空间、8D 环绕、空间声场、立体声加宽、耳机环绕、影院环绕 |
| 场景（8） | 音乐厅、录音室、演唱会、影院、酒吧、户外、夜店、教堂 |
| 风格（8） | 流行、摇滚、爵士、古典、电子、民谣、R&B、轻音乐 |

- **校准类适用条件**：iPhone / MacBook / AirPods 校准是按设备类型做的通用曲线，
  不是按具体型号逐台测量的；换设备、换耳机后建议重新试听，觉得不对就换回“原声直通”。
  哈曼 2019 是按哈曼目标曲线方向（低频抬升 + 高频抬升）的近似，不是哈曼官方数据。
- **混响**：场景/空间类预设带混响量（小房间/中房间/中音乐厅/大音乐厅/教堂），
  其余预设混响为 0；混响量可在 EQ 页单独调。
- **8D 环绕**：是静态延迟 + 混响实现的环绕感近似，不是真头部追踪旋转声场，
  听感上声场拉宽、乐器拉开距离，但不会像真 8D 那样绕头转。

## DSP 链路（关键实现位置）

```
rateNode → AutoMix 3 段 EQ → 10 段 EQ → 混响 → 声场延迟 → mainMixerNode
```

- `AudioPlayer.attach(nodes:)` 的接线顺序即节点顺序，音效节点挂在 AutoMix EQ 之后，
  AutoMix 切歌时的 3 段 EQ 包络不受影响。
- **防爆音**：不单独挂 AUPeakLimiter。91vrvd 说明里提到的底层问题正是双重限幅叠加
  会让音质发干发扁，所以这里不做第二层限幅、额外前级增益归零；只在 EQ 总体抬升
  超过 +3 dB 时，用 EQ 自身的 `globalGain` 做等量补偿，保证输出不削波，
  关音效时 `globalGain` 回到 0。`AVAudioUnitTimePitch` 的 overlap 等变调参数未动，
  不在本次范围。
- **AutoMix 待命 deck**：`AudioPlaybackEngine.applyAudioEffects()` 同时推两个 deck，
  切歌交接时新 deck 已带音效，不会出现前半首有音效、后半首没音效。
- **锁屏/后台**：锁屏与后台播放走同一条 Deck 链路，音效一致；暂停时引擎不渲染，
  DSP 不跑；与其他 App 同时播放（`mixWithOtherApps`）时，系统不把 Coda 当作
  Now Playing 应用，音效仍只作用于 Coda 自己的输出。

## 已知限制 / 未验证项

- **未用 Xcode 编译验证**，需用户在 Mac 上构建验证；以下均为按代码推断，未真机确认。
- **各预设在真机上的听感差异**：增益表是经验曲线，不同设备（手机扬声器 vs 耳机、
  不同型号 AirPods、不同 Mac）听感差异大；“哈曼 2019 / 苹果母带 / 设备校准”
  只是方向性近似，不是逐设备实测调音，建议以耳朵为准，觉得不对就换预设或关音效。
- **8D 不是真旋转声场**：见上文，静态延迟 + 混响的近似实现。
- **播放中开关音效**：开关瞬间会重接链路，可能有极短静默，属预期行为；
  切歌时重接在新 player 建好、开播之前，不影响正在播的歌。
- **与 AutoMix 的叠加**：AutoMix 切歌过渡期间，3 段 AutoMix EQ 包络与 10 段音效 EQ
  是串联叠加的，过渡瞬间低频会被双重压低（AutoMix 包络本身的设计），属原有行为，
  不是本次引入的。
- **下载/离线文件**：音效只作用于实时播放链路，不写入下载文件；离线文件本身的
  音频数据不变，播放时同样走音效链路。
- **与并行任务的边界**：未碰音乐库、歌单、收藏、动态封面、锁屏相关文件；
  `SettingsView.swift` 只加了音效入口行与新页面分支，未改其他设置项。
