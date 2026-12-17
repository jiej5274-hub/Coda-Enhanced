import AVFoundation
import SwiftUI
#if os(macOS)
import AppKit
#endif

// 增强版 动态封面多区 / 锁屏全屏：本文件原先只限 iOS（#if os(iOS)），
// 动态封面只在 iPhone 竖屏生效。现改为全平台：iPhone、iPad 与 Mac 共用
// 同一套 MotionCover / MotionCoverModel，视频层在 iOS 用 UIView、
// 在 Mac 用 NSView 实现（见 LoopingVideo / LoopingVideoView）。

/// A motion cover on disk and the colour the page continues in below it.
struct MotionCover: Equatable {
    let url: URL
    let base: Color

    /// The video's bottom edge, darkened until white text reads on it.
    static func load(_ url: URL) async -> MotionCover? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.maximumSize = CGSize(width: 240, height: 320)
        guard let frame = try? await generator.image(at: .zero).image else { return nil }
        let strip = CGRect(x: 0, y: frame.height * 9 / 10, width: frame.width, height: max(1, frame.height / 10))
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let edge = frame.cropping(to: strip),
              let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .medium
        context.draw(edge, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return MotionCover(url: url, base: readable(pixel.prefix(3).map { Double($0) / 255 }))
    }

    /// Scales the colour down to a relative luminance of 0.16, where white
    /// text keeps a contrast of 5:1. Darker colours stay as they are.
    static func readable(_ rgb: [Double]) -> Color {
        let linear = rgb.map { pow($0, 2.2) }
        let luminance = 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
        let scale = luminance > 0.16 ? pow(0.16 / luminance, 1 / 2.2) : 1
        return Color(red: rgb[0] * scale, green: rgb[1] * scale, blue: rgb[2] * scale)
    }
}

/// The motion cover of the song that is playing: nil until it is matched and
/// saved, so the page starts with the still cover.
@MainActor
final class MotionCoverModel: ObservableObject {
    @Published private(set) var cover: MotionCover?
    @Published private var isReady = false
    private var album: AlbumRef?
    private let store: MotionCoverStore

    init() { store = .shared }

    /// Runs inside the view's task; a track change cancels the wait, not the
    /// lookup itself.
    func load(_ track: Track?) async {
        guard let track else { album = nil; return show(nil) }
        let saved = store.cached(for: track)
        album = track.album
        // The next song of the album keeps the video running.
        if let saved, saved == cover?.url { return objectWillChange.send() }
        show(nil)
        if saved == nil {
            // Skipping through songs should not search for each of them.
            do { try await Task.sleep(for: .milliseconds(600)) } catch { return }
        }
        guard let url = await store.video(for: track), !Task.isCancelled else { return }
        let loaded = await MotionCover.load(url)
        guard !Task.isCancelled else { return }
        show(loaded)
    }

    /// Whether the video can stand in for this song's cover right now; false
    /// for the moment between a track change and the lookup it starts.
    func isReady(for track: Track?) -> Bool {
        isReady && cover != nil && album != nil && album == track?.album
    }

    func markReady(_ cover: MotionCover) {
        if self.cover == cover { isReady = true }
    }

    private func show(_ cover: MotionCover?) {
        guard self.cover != cover else { return }
        isReady = false
        self.cover = cover
    }
}

/// Motion artwork across the top of the page, dissolving into its own colour
/// behind the song title and the controls.
struct NowPlayingMotionCover: View {
    let cover: MotionCover
    let playing: Bool
    let onReady: () -> Void
    /// 增强版 动态封面多区 / 锁屏全屏：Mac 大画布时为 true，视频铺满整个
    /// 播放页窗口；iPhone / iPad 竖屏为 false，保持原来的 3:4 画幅。
    var fillsWindow: Bool = false

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            // Apple's phone cut is 3:4; a square video is cropped to it.
            // Mac 大画布则铺满窗口高度。
            let height = fillsWindow ? geometry.size.height : min(width * 4 / 3, geometry.size.height)
            ZStack(alignment: .top) {
                cover.base
                LoopingVideo(url: cover.url, playing: playing, onReady: onReady)
                    .frame(width: width, height: height)
                    .mask {
                        LinearGradient(stops: [.init(color: .black, location: 0.58),
                                               .init(color: .black.opacity(0.82), location: 0.70),
                                               .init(color: .black.opacity(0.28), location: 0.85),
                                               .init(color: .clear, location: 0.97)],
                                       startPoint: .top, endPoint: .bottom)
                    }
                // Status bar and grabber stay visible on a bright video.
                LinearGradient(colors: [.black.opacity(0.28), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 110)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 增强版 动态封面多区 / 锁屏全屏：无官方动态视频时的轻呼吸动效兜底。
/// 用封面原图做缓慢缩放（1.0 → 1.06）与明暗呼吸（6 秒一轮），代替静止
/// 死图，不黑屏。只在播放中、未减弱动态、当前场景活跃且未开启低电量
/// 模式时动；暂停、后台、低电量或减弱动态时停在静态帧，避免发热耗电。
struct MotionCoverBreathingFallback: View {
    let artwork: PlatformImage
    let colors: ArtworkColors
    let playing: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var visibility = MainWindowVisibility.shared
    @State private var breathing = false

    // 增强版 性能修复 卡顿/后台CPU：停/恢复条件集中在 VisualWorkGate，
    // 不再各处自写一份。Mac 窗口最小化或被遮挡时也停（之前只看场景），
    // 回到前台/窗口重新可见/低电量关闭时 active 重新求值恢复。
    private var active: Bool {
        VisualWorkGate.shouldAnimate(playing: playing, isForeground: scenePhase == .active,
                                     isWindowVisible: visibility.isVisible,
                                     isLowPowerModeEnabled: ProcessInfo.processInfo.isLowPowerModeEnabled,
                                     reduceMotion: reduceMotion)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                colors.primary
                Image(platformImage: artwork)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .scaleEffect(breathing ? 1.06 : 1.0)
                    .brightness(breathing ? 0.04 : 0)
                    .clipped()
                    .animation(active ? .easeInOut(duration: 6).repeatForever(autoreverses: true) : .default,
                               value: breathing)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { breathing = active }
        .onChange(of: active) { isActive in breathing = isActive }
    }
}

private struct LoopingVideo: PlatformViewRepresentable {
    let url: URL
    let playing: Bool
    let onReady: () -> Void

    #if os(macOS)
    func makeNSView(context: Context) -> LoopingVideoView { LoopingVideoView(url: url) }

    func updateNSView(_ view: LoopingVideoView, context: Context) {
        view.onReady = onReady
        view.playing = playing
    }

    static func dismantleNSView(_ view: LoopingVideoView, coordinator: ()) { view.stop() }
    #else
    func makeUIView(context: Context) -> LoopingVideoView { LoopingVideoView(url: url) }

    func updateUIView(_ view: LoopingVideoView, context: Context) {
        view.onReady = onReady
        view.playing = playing
    }

    static func dismantleUIView(_ view: LoopingVideoView, coordinator: ()) { view.stop() }
    #endif
}

/// A silent looping video that keeps out of the app's own playback: no sound,
/// no AirPlay video, and no hold on the screen's auto-lock.
/// 增强版 动态封面多区 / 锁屏全屏：Mac 版用 NSView + 子 AVPlayerLayer
/// 实现同一行为（iOS 仍用 UIView 的 layerClass 方式）。
#if os(macOS)
final class LoopingVideoView: NSView {
    var onReady: () -> Void = {}
    var playing = false { didSet { if playing != oldValue { apply() } } }

    private let player = AVQueuePlayer()
    private let playerLayer = AVPlayerLayer()
    private var looper: AVPlayerLooper?
    private var readiness: NSKeyValueObservation?
    private var activation: NSObjectProtocol?
    /// 增强版 性能修复 卡顿/后台CPU：低电量状态变化的监听。
    private var powerState: NSObjectProtocol?

    init(url: URL) {
        super.init(frame: .zero)
        wantsLayer = true
        player.isMuted = true
        player.allowsExternalPlayback = false
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.audiovisualBackgroundPlaybackPolicy = .pauses
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        playerLayer.videoGravity = .resizeAspectFill
        playerLayer.player = player
        layer?.addSublayer(playerLayer)
        readiness = playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] layer, _ in
            guard layer.isReadyForDisplay else { return }
            DispatchQueue.main.async { self?.onReady() }
        }
        // The system pauses video players in the background and leaves them so.
        activation = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.apply()
        }
        // 增强版 性能修复 卡顿/后台CPU：低电量开/关时重新求值，见 apply()；
        // 关闭低电量后视频恢复播放，不用等切歌。
        powerState = NotificationCenter.default.addObserver(
            forName: Notification.Name.NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            self?.apply()
        }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    deinit {
        if let activation { NotificationCenter.default.removeObserver(activation) }
        if let powerState { NotificationCenter.default.removeObserver(powerState) }
    }

    override func layout() {
        super.layout()
        // init 时 layer 未必已就绪，layout 时再确认挂载一次。
        if playerLayer.superlayer == nil { layer?.addSublayer(playerLayer) }
        playerLayer.frame = bounds
    }

    private func apply() {
        // 增强版 性能修复 卡顿/后台CPU：低电量时暂停视频解码，只留静态封面；
        // 低电量关闭（通知见 init）或回到前台时 apply() 重新求值恢复播放。
        playing && !ProcessInfo.processInfo.isLowPowerModeEnabled ? player.play() : player.pause()
    }

    func stop() {
        looper?.disableLooping()
        player.pause()
        player.removeAllItems()
        playerLayer.player = nil
    }
}
#else
final class LoopingVideoView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }

    var onReady: () -> Void = {}
    var playing = false { didSet { if playing != oldValue { apply() } } }

    private let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?
    private var readiness: NSKeyValueObservation?
    private var activation: NSObjectProtocol?
    /// 增强版 性能修复 卡顿/后台CPU：低电量状态变化的监听。
    private var powerState: NSObjectProtocol?

    init(url: URL) {
        super.init(frame: .zero)
        player.isMuted = true
        player.allowsExternalPlayback = false
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.audiovisualBackgroundPlaybackPolicy = .pauses
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        let layer = layer as! AVPlayerLayer
        layer.videoGravity = .resizeAspectFill
        layer.player = player
        readiness = layer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] layer, _ in
            guard layer.isReadyForDisplay else { return }
            DispatchQueue.main.async { self?.onReady() }
        }
        // The system pauses video players in the background and leaves them so.
        activation = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.apply()
        }
        // 增强版 性能修复 卡顿/后台CPU：低电量开/关时重新求值，见 apply()；
        // 关闭低电量后视频恢复播放，不用等切歌。
        powerState = NotificationCenter.default.addObserver(
            forName: Notification.Name.NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            self?.apply()
        }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    deinit {
        if let activation { NotificationCenter.default.removeObserver(activation) }
        if let powerState { NotificationCenter.default.removeObserver(powerState) }
    }

    private func apply() {
        // 增强版 性能修复 卡顿/后台CPU：低电量时暂停视频解码，只留静态封面；
        // 低电量关闭（通知见 init）或回到前台时 apply() 重新求值恢复播放。
        playing && !ProcessInfo.processInfo.isLowPowerModeEnabled ? player.play() : player.pause()
    }

    func stop() {
        looper?.disableLooping()
        player.pause()
        player.removeAllItems()
        (layer as? AVPlayerLayer)?.player = nil
    }
}
#endif
