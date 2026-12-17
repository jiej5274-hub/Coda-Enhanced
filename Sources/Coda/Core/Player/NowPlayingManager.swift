import AVFoundation
import Combine
import Foundation
import MediaPlayer

/// System Now Playing integration: media keys, Control Center, lock-screen metadata.
@MainActor
final class NowPlayingManager {
    static let shared = NowPlayingManager()

    private weak var player: PlayerService?
    private var artworkTask: Task<Void, Never>?
    /// 增强版 动态封面多区 / 锁屏全屏：锁屏动态封面画面帧的加载任务。
    private var motionArtworkTask: Task<Void, Never>?
    /// 增强版 性能修复 卡顿/后台CPU：锁屏已播放时间的节流状态。
    /// `updateElapsed` 在歌词可见时随 33ms 时钟采样被调用；每次都把整份
    /// `nowPlayingInfo` 写回 MPNowPlayingInfoCenter 是一次跨进程写入，
    /// 锁屏/控制中心并不需要 30Hz 的精度。以下状态把写入压到每秒最多一次，
    /// 速率变化与大幅跳变（拖动进度）仍立即推送。
    private var lastElapsedPushAt: Date?
    private var lastElapsedPushed: TimeInterval = 0
    private var lastRatePushed: Double = 0
    private var playbackStateCancellables: Set<AnyCancellable> = []
    private var info: [String: Any] = [:]

    private init() {}

    func attach(to player: PlayerService) {
        self.player = player
        playbackStateCancellables.removeAll()
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.addTarget { [weak player] _ in
            PlaybackDiagnostics.note("remote play playing=\(player?.isPlaying == true)")
            guard let player, player.hasCurrentTrack else { return .noActionableNowPlayingItem }
            if !player.isPlaying { player.togglePlayPause() }
            return .success
        }
        center.pauseCommand.addTarget { [weak player] _ in
            PlaybackDiagnostics.note("remote pause playing=\(player?.isPlaying == true)")
            guard let player, player.hasCurrentTrack else { return .noActionableNowPlayingItem }
            if player.isPlaying { player.togglePlayPause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak player] _ in
            PlaybackDiagnostics.note("remote togglePlayPause playing=\(player?.isPlaying == true)")
            guard let player, player.hasCurrentTrack else { return .noActionableNowPlayingItem }
            player.togglePlayPause()
            return .success
        }
        center.nextTrackCommand.addTarget { [weak player] _ in
            player?.next()
            return .success
        }
        center.previousTrackCommand.addTarget { [weak player] _ in
            player?.previous()
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak player] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            player?.seek(to: event.positionTime)
            return .success
        }

        // Like feedback (Control Center long-press / CarPlay; isActive = hearted)
        center.likeCommand.isEnabled = true
        center.likeCommand.localizedTitle = String(localized: "喜欢")
        center.likeCommand.localizedShortTitle = String(localized: "喜欢")
        center.likeCommand.addTarget { [weak player] _ in
            guard let track = player?.currentTrack else { return .noActionableNowPlayingItem }
            Task { @MainActor in
                await AccountStore.shared.toggleLike(trackID: track.id)
                NowPlayingManager.shared.refreshLikeState()
            }
            return .success
        }

        // NB: we deliberately do NOT register skipForward/skipBackward (±15s).
        // Enabling those commands makes iOS show "back 15s / forward 15s" on the
        // lock screen and Dynamic Island *instead of* previous/next track — a
        // podcast-style layout that's wrong for a music player and hid the
        // skip-track buttons (#83, #87). Previous/next above stay the system
        // media buttons everywhere, including CarPlay.

        // Shuffle / Repeat — backs the shuffle and repeat buttons on the CarPlay Now Playing screen.
        center.changeShuffleModeCommand.addTarget { [weak player] event in
            guard let player,
                  let event = event as? MPChangeShuffleModeCommandEvent else { return .commandFailed }
            let wantOn = event.shuffleType != .off
            if player.shuffleEnabled != wantOn { player.toggleShuffle() }
            return .success
        }
        center.changeRepeatModeCommand.addTarget { [weak player] event in
            guard let player,
                  let event = event as? MPChangeRepeatModeCommandEvent else { return .commandFailed }
            // MPRepeatType: .off / .one / .all → RepeatMode: .off / .one / .all
            let target: RepeatMode? = switch event.repeatType {
                case .off:  .off
                case .one:  .one
                case .all:  .all
                default:    nil
            }
            if let target, player.repeatMode != target { player.repeatMode = target }
            return .success
        }

        #if os(macOS)
        // Shuffle is one of the queue orders on macOS (`shuffleEnabled` is
        // derived), so observe the order and map it back to on/off.
        player.$queueOrder
            .map { $0 == .shuffled }
            .removeDuplicates()
            .sink { enabled in
                center.changeShuffleModeCommand.currentShuffleType = enabled ? .items : .off
            }
            .store(in: &playbackStateCancellables)
        #else
        player.$shuffleEnabled
            .removeDuplicates()
            .sink { enabled in
                center.changeShuffleModeCommand.currentShuffleType = enabled ? .items : .off
            }
            .store(in: &playbackStateCancellables)
        #endif

        player.$repeatMode
            .removeDuplicates()
            .sink { mode in
                center.changeRepeatModeCommand.currentRepeatType = switch mode {
                case .off: .off
                case .one: .one
                case .all: .all
                }
            }
            .store(in: &playbackStateCancellables)
    }

    /// Reflects the current track's hearted state on the like command.
    func refreshLikeState() {
        guard let track = player?.currentTrack else {
            MPRemoteCommandCenter.shared().likeCommand.isActive = false
            return
        }
        MPRemoteCommandCenter.shared().likeCommand.isActive =
            AccountStore.shared.isLiked(track.id)
    }

    func updateMetadata(for track: Track, duration: TimeInterval) {
        info = [
            MPMediaItemPropertyTitle: track.name,
            MPMediaItemPropertyArtist: track.artistNames,
            MPMediaItemPropertyAlbumTitle: track.album.name,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: 0.0,
            MPNowPlayingInfoPropertyPlaybackRate: 1.0,
            // Declare the session as audio so system surfaces treat it as a
            // complete now-playing app (best-effort hardening for #36/#40).
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
        ]
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = .playing
        refreshLikeState()
        // 增强版 性能修复 卡顿/后台CPU：切歌后节流状态归零，下一次
        // updateElapsed 不受上一首的 1 秒窗口影响，立即推送新歌进度。
        lastElapsedPushAt = nil
        lastElapsedPushed = 0
        lastRatePushed = 1.0

        artworkTask?.cancel()
        // 1024px: the lock screen's tap-to-fullscreen artwork presentation
        // needs high-resolution art to engage.
        guard let url = track.album.picUrl?.resizedImageURL(1024) else { return }
        artworkTask = Task { [weak self] in
            let apply: ImageCache.CachedImageHandler = { [weak self] image in
                guard let self, !Task.isCancelled else { return }
                let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
                self.info[MPMediaItemPropertyArtwork] = artwork
                MPNowPlayingInfoCenter.default().nowPlayingInfo = self.info
            }
            if let image = await ImageCache.shared.image(for: url, onCachedImage: apply) {
                apply(image)
            }
        }
        // 增强版 动态封面多区 / 锁屏全屏：iOS 26+ 锁屏全屏动态封面。
        // 公开 API（MPNowPlayingInfoCenter）只能传静态封面，无法把视频本身
        // 放到锁屏；这里把动态视频的画面帧作为高分辨率锁屏封面，iOS 26 的
        // 锁屏全屏封面展示会用它全屏显示，暂停/切歌时 updateMetadata 会
        // 重新走一遍跟随更新。26 以下、开关关闭或动态封面关闭时不执行，
        // 匹配不到视频时保留上面已设置的静态封面。
        #if os(iOS)
        if #available(iOS 26, *) {
            motionArtworkTask?.cancel()
            motionArtworkTask = Task { [weak self, track] in
                guard let self,
                      SettingsManager.shared.motionCoverEnabled,
                      SettingsManager.shared.lockScreenFullMotionCover else { return }
                guard let videoURL = await MotionCoverStore.shared.video(for: track),
                      !Task.isCancelled else { return }
                let generator = AVAssetImageGenerator(asset: AVURLAsset(url: videoURL))
                generator.maximumSize = CGSize(width: 1080, height: 1440)
                generator.appliesPreferredTrackTransform = true
                guard let frame = try? await generator.image(at: CMTime(seconds: 0.5, preferredTimescale: 600)).image,
                      !Task.isCancelled else { return }
                let image = PlatformImage(cgImage: frame)
                let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
                self.info[MPMediaItemPropertyArtwork] = artwork
                MPNowPlayingInfoCenter.default().nowPlayingInfo = self.info
            }
        }
        #endif
    }

    func updateElapsed(_ elapsed: TimeInterval, rate: Double) {
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = elapsed
        info[MPNowPlayingInfoPropertyPlaybackRate] = rate
        let state: MPNowPlayingPlaybackState = rate > 0 ? .playing : .paused
        // 增强版 性能修复 卡顿/后台CPU：节流写回锁屏。
        // 立即推送：速率变化（播放/暂停/中断）、已播放时间跳变 ≥ 1 秒（拖动进度、
        // 切歌）、上次推送已超过 1 秒。其余调用只更新本地字典，不写系统，
        // 锁屏显示的进度最多滞后 1 秒；下一次满足条件时恢复推送，不会停住。
        let now = Date()
        // 暂停且进度没动：锁屏已是暂停态，不再每秒重复写回。
        if rate == lastRatePushed, elapsed == lastElapsedPushed, lastElapsedPushAt != nil { return }
        let rateChanged = rate != lastRatePushed
        let jumped = abs(elapsed - lastElapsedPushed) >= 1.0
        let due = lastElapsedPushAt.map { now.timeIntervalSince($0) >= 1.0 } ?? true
        guard rateChanged || jumped || due else { return }
        lastElapsedPushAt = now
        lastElapsedPushed = elapsed
        lastRatePushed = rate
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = state
    }

    func clear() {
        artworkTask?.cancel()
        artworkTask = nil
        // 增强版 性能修复 卡顿/后台CPU：停止后节流状态归零，避免下一首
        // 刚开始就被上一首的节流窗口挡住。
        lastElapsedPushAt = nil
        lastElapsedPushed = 0
        lastRatePushed = 0
        // 增强版 动态封面多区 / 锁屏全屏：停止后也不再更新锁屏动态封面帧。
        motionArtworkTask?.cancel()
        motionArtworkTask = nil
        info = [:]
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        MPNowPlayingInfoCenter.default().playbackState = .stopped
        MPRemoteCommandCenter.shared().likeCommand.isActive = false
    }
}
