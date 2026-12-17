// SPDX-License-Identifier: GPL-3.0-only
// Adapted from MeloX a41ea0e1 and 8dc11423 (GPL-3.0-only). See ThirdPartyNotices/MeloX.md.
@preconcurrency import AVFoundation

enum AudioPlaybackState: Equatable { case idle, loading, paused, playing }

@MainActor
final class AudioPlaybackDeck: NSObject, @preconcurrency AudioPlayerDelegate {
    var onStateChanged: (() -> Void)?
    var onSeekCompleted: (() -> Void)?
    var onEnded: (() -> Void)?
    var onFailure: ((Error) -> Void)?

    /// 增强版 无缝切歌：排在同一 player 里的下一首开始无缝播放时触发。
    var onGaplessAdvanced: ((Int) -> Void)?

    private(set) var state: AudioPlaybackState = .idle
    private(set) var itemIdentifier: Int?
    private(set) var itemID: UUID?
    private(set) var error: Error?
    private(set) var channelCount: AVAudioChannelCount = 2
    private var player: AudioPlayer?
    private var loadContinuation: CheckedContinuation<Bool, Never>?
    /// The item still waiting for its first audio, while a start deadline runs.
    private var startingID: UUID?
    private var source: URL?
    private var finishedPosition: TimeInterval?
    private var currentEntryID: AudioEntryId?
    /// 增强版 无缝切歌：排在同一 player 里等无缝衔接的下一首（条目 id、
    /// 歌曲 id、地址）。`AudioEntryProvider` 建条目时用的就是地址本身，
    /// 所以衔接完成时按地址认出它。
    private var queuedGapless: (entryID: AudioEntryId, identifier: Int, url: URL)?
    /// 增强版 无缝切歌：淡出任务（双 deck 无缝交接时把出局 deck 淡出）。
    private var fadeOutTask: Task<Void, Never>?
    private var initialSeek: TimeInterval?
    private var isSeeking = false
    private var wantsPlayback = false
    private var playbackRate: Float = 1
    private var outputVolume: Float = 1
    var httpDataSink: ((HTTPAudioDataChunk) -> Void)?
    var sampleSink: ((AVAudioPCMBuffer) -> Void)?
    /// 增强版 无缝切歌：主 deck 是否正在把当前流写入缓存（有写入器时，
    /// 下一首流不能排进同一个 player，否则会串到当前这首的缓存里）。
    var hasActiveHTTPDataSink: Bool { httpDataSink != nil }
    /// 增强版 无缝切歌：是否有一首歌排在同一 player 里等无缝衔接。
    var hasQueuedGapless: Bool { queuedGapless != nil }
    /// The three-band EQ AutoMix moves during a hand-over; flat otherwise.
    private let autoMixEqualizer = AutoMixEqualizerProcessor()
    /// 增强版 专业音效 / 均衡器：10 段 EQ + 混响 + 声场延迟，挂在 AutoMix EQ 之后。
    /// 关闭时不挂接，原声直通；每个 deck 各有一份，随 player 一起新建/释放。
    private let audioEffects = AudioEffectsProcessor()

    var hasCurrentItem: Bool { itemID != nil }
    var sourceURL: URL? { source }
    var isReady: Bool { state == .playing || state == .paused }
    var currentPlaybackTime: TimeInterval? {
        guard let player, !isSeeking, initialSeek == nil, loadContinuation == nil else { return nil }
        return finishedPosition ?? max(player.progress, 0)
    }
    func playbackDuration(referenceDuration: TimeInterval) -> TimeInterval? {
        Self.validatedDuration(player?.exactDuration, referenceDuration: referenceDuration)
    }

    /// Some external streams contain bogus packet/frame counts. Even a parser's
    /// "exact" duration must agree with the catalog before replacing its clock.
    /// Shorter media remains valid (for example a 30-second preview).
    static func validatedDuration(_ duration: TimeInterval?, referenceDuration: TimeInterval) -> TimeInterval? {
        guard let duration, duration.isFinite, duration > 0 else { return nil }
        if referenceDuration.isFinite, referenceDuration > 0,
           duration > referenceDuration + max(30, referenceDuration * 0.2) {
            return nil
        }
        return duration
    }
    var rate: Float {
        get { state == .playing ? playbackRate : 0 }
        set {
            if newValue == 0 { pause() }
            else {
                playbackRate = newValue
                player?.rate = newValue
                play()
            }
        }
    }
    var volume: Float {
        get { outputVolume }
        set {
            outputVolume = newValue
            if isReady { player?.volume = newValue }
        }
    }

    /// - Parameter startTimeout: fails the item, as a player error would, when
    ///   no audio has started this long after loading began.
    func load(_ source: URL, identifier: Int? = nil,
              startAt: TimeInterval = 0, autoplay: Bool = false, bufferDuration: TimeInterval = 8,
              startTimeout: TimeInterval? = nil) async -> Bool {
        clear()
        let id = UUID()
        itemID = id
        if let startTimeout {
            startingID = id
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(startTimeout * 1_000_000_000))
                guard let self, self.startingID == id, self.itemID == id else { return }
                self.failStart(URLError(.timedOut), stopsPlayer: true)
            }
        }
        itemIdentifier = identifier
        self.source = source
        wantsPlayback = autoplay
        // Starting from 0 does not need an initial seek; forcing seek(to: 0)
        // tears down the freshly opened AudioFileStream and triggers a second
        // HTTP GET from byte 0 right after the first audio arrives.
        initialSeek = startAt > 0 ? startAt : nil
        isSeeking = startAt > 0
        transition(to: .loading)
        let format = await AudioPlaybackFormat.load(from: source)
        // The start deadline may have passed while the format was read.
        guard itemID == id, error == nil, !Task.isCancelled else { return false }
        let player = AudioPlayer(
            configuration: AudioPlayerConfiguration(
                bufferSizeInSeconds: max(bufferDuration, 8),
                secondsRequiredToStartPlaying: 0.3, gracePeriodAfterSeekInSeconds: 0.1),
            outputFormat: format, httpDataSink: httpDataSink)
        self.player = player
        channelCount = format?.channelCount ?? 2
        player.volume = 0
        player.delegate = self
        autoMixEqualizer.attach(to: player)
        // 增强版 专业音效 / 均衡器：新 player 建好后按当前音效设置接线；
        // 关闭时不挂节点，原声直通。切歌、换音源、换音质都会新建 player，
        // 所以每次 load 都重接一次，预设不会掉。
        applyAudioEffects()
        if let sampleSink {
            player.frameFiltering.add(entry: "coda.spectrum") { buffer, _ in sampleSink(buffer) }
        }
        return await withCheckedContinuation { continuation in
            loadContinuation = continuation
            player.play(url: source)
        }
    }

    func play() {
        wantsPlayback = true
        #if os(iOS)
        zzTrace("deck.play playerState=\(String(describing: player?.state)) progress=\(String(describing: player?.progress))")
        #endif
        if player?.state == .stopped { seek(to: 0) }
        player?.resume()
        // resume() can fail while the system audio session is unavailable.
        // Only report playing once the underlying player accepted the resume.
        if isReady, let player, player.state != .paused { transition(to: .playing) }
    }

    /// Resumes without the restart `play()` gives a finished item.
    func resumeInPlace() {
        wantsPlayback = true
        player?.resume()
        if isReady, let player, player.state != .paused { transition(to: .playing) }
    }

    func play(atRate rate: Float) { self.rate = rate }

    /// 增强版 无缝切歌：把下一首歌排进同一个 `AudioPlayer`，做采样级
    /// 0ms 无缝衔接。渲染链路不断：当前条目最后一帧播完时，已预缓冲
    /// 好的下一首在同一个渲染回调里接上，没有停顿、没有重启。
    /// 一次只能排一首；已有一首在排队时返回 false。
    func queueGapless(_ url: URL, identifier: Int) -> Bool {
        guard let player, isReady, queuedGapless == nil else { return false }
        // 本地 `AudioPlayer.queue(url:)` 不返回条目 id；`AudioEntryProvider`
        // 建条目时用的就是地址本身（见 provideAudioEntry），所以直接按地址拼。
        let entryID = AudioEntryId(id: url.absoluteString)
        player.queue(url: url)
        queuedGapless = (entryID: entryID, identifier: identifier, url: url)
        return true
    }

    /// 增强版 无缝切歌：取消排队等衔接的下一首。`clearQueuedEntries`
    /// 会把待播与已预缓冲的条目都清掉，只是不碰正在播的条目。
    func cancelGaplessQueue() {
        guard queuedGapless != nil else { return }
        queuedGapless = nil
        player?.clearQueuedEntries()
    }

    /// 增强版 无缝切歌：双 deck 无缝交接时把出局 deck 在指定时长内淡出。
    /// fork 用 `AudioPlayer.setRenderGain` 做采样级淡出；本地没有 render
    /// 级增益接口，这里用播放器音量分 4 步递减近似，0.08 秒的尾巴上
    /// 几乎听不出差别。淡出中途 deck 被清掉时任务即取消。
    func fadeOut(duration: TimeInterval) {
        guard let player, isReady else { return }
        fadeOutTask?.cancel()
        let startVolume = player.volume
        guard startVolume > 0, duration > 0 else {
            player.volume = 0
            return
        }
        fadeOutTask = Task { @MainActor [weak self] in
            let steps = 4
            for step in 1...steps {
                try? await Task.sleep(for: .milliseconds(Int(duration * 1000) / steps))
                guard !Task.isCancelled, let self, let player = self.player else { return }
                player.volume = startVolume * Float(steps - step) / Float(steps)
            }
        }
    }

    func setAutoMixEqualizer(lowGain: Float, midGain: Float, highGain: Float) {
        autoMixEqualizer.setGains(low: lowGain, mid: midGain, high: highGain)
    }

    /// 增强版 专业音效 / 均衡器：把 `AudioEffectsStore` 的当前设置推到本 deck。
    /// 开启时挂接节点并写参数，关闭时摘掉节点恢复原声直通。
    /// 播放中开关会重接链路，切换瞬间可能有极短静默，属预期行为。
    func applyAudioEffects() {
        let store = AudioEffectsStore.shared
        if store.isEnabled {
            guard let player else { return }
            audioEffects.attach(to: player, snapshot: store.snapshot)
        } else {
            audioEffects.detach(from: player)
        }
    }

    func resetAutoMixEqualizer() { setAutoMixEqualizer(lowGain: 0, midGain: 0, highGain: 0) }

    func pause() {
        wantsPlayback = false
        // A muted initial load or seek keeps decoding until it can settle at the requested sample.
        if !isSeeking, loadContinuation == nil {
            player?.pause()
            if hasCurrentItem { transition(to: .paused) }
        }
    }

    func seek(to seconds: TimeInterval) {
        guard let player else { initialSeek = max(seconds, 0); return }
        // 增强版 无缝切歌：跳转后剩余时长变了，排队等衔接的下一首作废，
        // 由协调器按新的剩余时长重新准备。
        cancelGaplessQueue()
        isSeeking = true
        finishedPosition = nil
        player.volume = 0
        transition(to: .loading)
        if player.state == .stopped, let source {
            initialSeek = max(seconds, 0)
            currentEntryID = nil
            player.play(url: source)
            return
        }
        player.seek(to: max(seconds, 0))
        player.resume()
    }

    func clear() {
        itemID = nil
        itemIdentifier = nil
        source = nil
        finishedPosition = nil
        currentEntryID = nil
        // 增强版 无缝切歌：deck 清掉时排队等衔接的下一首与淡出任务一起作废。
        queuedGapless = nil
        fadeOutTask?.cancel()
        fadeOutTask = nil
        player?.delegate = nil
        player?.stop()
        player = nil
        initialSeek = nil
        isSeeking = false
        wantsPlayback = false
        playbackRate = 1
        error = nil
        startingID = nil
        resetAutoMixEqualizer()
        // 增强版 专业音效 / 均衡器：旧 player 即将被丢弃，节点随之释放，
        // 这里只清处理器引用（不对其做 detach），下一首 load 时按当前设置重接。
        audioEffects.resetForNewPlayer()
        loadContinuation?.resume(returning: false)
        loadContinuation = nil
        transition(to: .idle)
    }

    private func transition(to newState: AudioPlaybackState) {
        guard state != newState else { return }
        state = newState
        onStateChanged?()
    }

    func audioPlayerDidStartPlaying(player: AudioPlayer, with entryId: AudioEntryId) {
        guard player === self.player else { return }
        // 增强版 无缝切歌：排队的下一首在同一 player 里接续开始时
        //（entryId 就是排队的那首），把它认作无缝衔接完成：换上新歌
        // 的标识与地址（itemID 换新的，旧歌的待处理 seek 即失效），
        // 通知引擎接管新歌；不要把它当成一次新的 load。
        if let queued = queuedGapless, queued.entryID == entryId {
            queuedGapless = nil
            currentEntryID = entryId
            itemID = UUID()
            itemIdentifier = queued.identifier
            source = queued.url
            finishedPosition = nil
            initialSeek = nil
            isSeeking = false
            onGaplessAdvanced?(queued.identifier)
            return
        }
        currentEntryID = entryId
        guard let target = initialSeek else { return }
        initialSeek = nil
        player.seek(to: target)
    }

    func audioPlayerStateChanged(player: AudioPlayer,
                                 with newState: AudioPlayerState, previous: AudioPlayerState) {
        guard player === self.player else { return }
        switch newState {
        case .playing:
            guard initialSeek == nil, !player.isSeeking, player.state == .playing else { return }
            let completedSeek = isSeeking
            isSeeking = false
            if !wantsPlayback { player.pause() }
            player.volume = outputVolume
            transition(to: wantsPlayback ? .playing : .paused)
            startingID = nil
            loadContinuation?.resume(returning: true)
            loadContinuation = nil
            if completedSeek { onSeekCompleted?() }
        case .bufferring, .running:
            transition(to: .loading)
        case .paused:
            if !isSeeking { transition(to: .paused) }
        case .ready, .stopped, .error, .disposed:
            break
        }
    }

    func audioPlayerDidFinishPlaying(player: AudioPlayer, entryId: AudioEntryId,
                                     stopReason: AudioPlayerStopReason, progress: Double, duration: Double) {
        #if os(iOS)
        zzTrace("deck.didFinish reason=\(stopReason) progress=\(progress) duration=\(duration) same=\(player === self.player) entryMatch=\(currentEntryID == entryId)")
        #endif
        guard player === self.player, currentEntryID == entryId, stopReason == .eof else { return }
        finishedPosition = progress
        isSeeking = false
        wantsPlayback = false
        loadContinuation?.resume(returning: false)
        loadContinuation = nil
        transition(to: .paused)
        onEnded?()
    }
    func audioPlayerUnexpectedError(player: AudioPlayer, error: AudioPlayerError) {
        guard player === self.player else { return }
        failStart(error, stopsPlayer: false)
    }

    /// The item cannot play: a player error, or no audio before the start deadline.
    private func failStart(_ error: Error, stopsPlayer: Bool) {
        startingID = nil
        if stopsPlayer {
            player?.delegate = nil
            player?.stop()
        }
        self.error = error
        isSeeking = false
        wantsPlayback = false
        transition(to: .paused)
        loadContinuation?.resume(returning: false)
        loadContinuation = nil
        onFailure?(error)
    }
    func audioPlayerDidFinishBuffering(player: AudioPlayer, with entryId: AudioEntryId) {}
    func audioPlayerDidCancel(player: AudioPlayer, queuedItems: [AudioEntryId]) {}
    func audioPlayerDidReadMetadata(player: AudioPlayer, metadata: [String: String]) {}
}


/// The deck's three-band hand-over EQ (MeloX `AudioEqualizerProcessor`,
/// without the user equalizer Coda does not offer).
@MainActor
final class AutoMixEqualizerProcessor {
    private var equalizer: AVAudioUnitEQ?

    func attach(to player: AudioPlayer) {
        let equalizer = AVAudioUnitEQ(numberOfBands: 3)
        for (band, frequency) in zip(equalizer.bands, [120.0, 1_500, 7_000]) {
            band.filterType = .parametric
            band.frequency = Float(frequency)
            band.bandwidth = 1.4
            band.gain = 0
            band.bypass = false
        }
        self.equalizer = equalizer
        player.attach(nodes: [equalizer])
    }

    func setGains(low: Float, mid: Float, high: Float) {
        guard let equalizer else { return }
        for (band, gain) in zip(equalizer.bands, [low, mid, high]) { band.gain = gain }
    }
}
