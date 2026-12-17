# Coda 增强版 v4：耳机摘戴自动续播（基于官方 0.1.7，commit 1e8deb6）

> 移植 91vrvd/Coda v1.1.1 的“摘下耳机暂停 · 戴上自动续播（iPhone / iPad / Mac 全端）”。
> 只做这一项，不碰底栏、播放栏、本地扫描、漫游电台、音源测速相关文件；
> 未改 bundle ID、签名、许可证，未删除原有功能。

## 改了哪些文件

| 文件 | 改动 |
| --- | --- |
| `Sources/Coda/Core/Player/HeadphoneAutoResume.swift`（新建） | 新增 `HeadphoneAutoResumeMonitor`：15 分钟续播窗口、iOS 路由判断、Mac 输出设备种类判断；耳机之间切换不暂停不续播 |
| `Sources/Coda/Core/Player/PlayerService.swift` | 路由监听改走监测器；Mac 监听默认输出设备变化；手动暂停/睡眠定时/系统中断开始/主动开始新播放时取消续播窗口；新增 `pauseForHeadphoneRemoval()`、`tryResumeAfterHeadphoneReconnect()`、`handleMacOutputDeviceChanged()` |
| `Sources/Coda/Core/Storage/SettingsManager.swift` | 新增持久化设置 `headphoneAutoPauseResume`（`settings.headphoneAutoPauseResume`），默认开启 |
| `Sources/Coda/Features/Pages/SettingsView.swift` | 通用/外观页新增独立“耳机”分区与开关 |

每处改动都在代码里用“增强版 耳机摘戴自动续播”中文注释标明。

## 开启方式

- 设置 → 通用（iOS / iPadOS）或外观（Mac）→ “耳机”分区 → 打开“摘下耳机暂停，戴上自动续播”。
- 默认开启。0.1.7 里没有 91vrvd 的「车载蓝牙、锁屏歌词与统计」分区，所以放在通用/外观页的独立“耳机”分区。
- 关闭开关后：摘下耳机仍按原有行为暂停（旧设备丢失时暂停），但不再记录续播窗口、戴上后也不自动续播；关闭时已在等待的窗口即失效。

## 行为边界

### 会自动暂停
- iOS / iPadOS：播放中，之前在耳机上（有线耳机、蓝牙 A2DP/LE/HFP、带麦耳机、USB 音频），路由离开耳机（双耳 AirPods 都取下、拔下有线耳机、断开蓝牙耳机）。
- macOS：播放中，默认输出设备从耳机类（内置 3.5mm 耳机孔、蓝牙、USB 音频）切到非耳机类（内置扬声器等）。

### 会自动续播（必须同时满足）
1. 开关开启；
2. 本次暂停就是因摘耳机记下的窗口，且在 15 分钟内；
3. 耳机回连（iOS 是新设备可用路由变化；Mac 是默认输出设备切回耳机类）；
4. 当前处于暂停状态且有歌；
5. 没有别的 App 在出声（iOS 用 `AVAudioSession.isOtherAudioPlaying` 判断）。

### 不会自动续播
- **手动暂停**：点暂停按钮、锁屏/控制中心/耳机线控暂停、睡眠定时停播，都会取消续播窗口。
- **别的 App 在出声**：电话、微信语音、短视频等正在出声时不抢声；且本次回连机会视为已消耗，不会在对方停播后突然续播。
- **系统中断**：来电等中断开始时取消窗口，续播由系统中断结束时的 `shouldResume` 负责，不双重恢复。
- **窗口过期**：摘下超过 15 分钟再戴上，不续播。
- **主动开始新播放**：用户主动换歌/换列表播放时，旧窗口作废。
- **耳机之间切换**：AirPods 换有线耳机、蓝牙换 USB 等，不暂停也不续播。
- **不触发车载驾驶模式**：本功能只判断耳机，从不唤起驾驶模式；戴耳机时不会误弹驾驶模式。

## 实现位置（关键接线）

- iOS 路由：`PlayerService` 初始化时原有的 `AVAudioSession.routeChangeNotification` 监听改走
  `HeadphoneAutoResumeMonitor.handleRouteChange(reason:previousRoute:currentRoute:wasPlaying:)`；
  与耳机无关的路由丢失（如音箱/AirPlay 断开）保留原有“旧设备丢失时暂停”行为。
- Mac 输出：`PlayerService` 初始化时订阅 `AudioOutputController.shared.$currentDeviceID`
  （启动时跳过初始值，先记当前种类作基线），变化时走
  `HeadphoneAutoResumeMonitor.handleOutputDeviceChange(previousKind:currentKind:wasPlaying:)`；
  耳机孔识别复用已有的 `AudioOutputDevice.kind`（内置设备 dataSource `'hdpn'` 即耳机孔）。
- 续播：`PlayerService.tryResumeAfterHeadphoneReconnect()`；有已加载条目时直接
  `engine.play()`，恢复的会话无条目时按原位置 `startPlaying(track, resumeAt: progress)`。

## 已知限制（未验证的部分）

- **本机未用 Xcode 编译验证**：本次只做了纯文本读写，未构建、未跑测试、未部署到真机/模拟器。
  Swift 写法按现有代码对齐，但仍需用户在 Mac 上构建验证，确认无编译错误、开关与
  暂停/续播在真机上正常。
- **AirPods 入耳检测**：iOS 没有公开的入耳检测 API。单只取下通常只切单声道、路由不变，
  监测不到；只有双耳都取下（路由离开耳机）才触发暂停/续播。
- **蓝牙/USB 设备无法与音箱区分**：蓝牙音箱同样走 A2DP，USB 音箱与 USB 耳机同样是 USB 音频。
  断开蓝牙/USB 音箱也会按耳机处理（暂停并可在 15 分钟内回连续播），行为上与耳机一致，
  但严格说不是“只针对耳机”。
- **Mac 耳机孔监听的限制**：3.5mm 耳机插拔靠默认输出设备种类变化判断；若系统未切换默认
  输出（例如手动固定了输出设备），插拔可能监测不到。外接声卡/扩展坞的耳机孔按其
  驱动上报的种类判断，未必识别为耳机。
- **手动续播后残留窗口**：用户手动点播放恢复后，旧窗口理论上还剩一点时间；但续播只在
  “暂停中 + 耳机回连”时触发，正在播放时不会触发，手动再暂停时窗口也会被取消，
  因此不会因此突然续播。
- **与并行任务的边界**：本任务未改底栏、播放栏、本地扫描、漫游电台、音源测速相关文件；
  `SettingsManager.swift` 与 `SettingsView.swift` 只追加了本功能的设置项，
  改动前已重读最新内容，未覆盖其他任务的设置。
