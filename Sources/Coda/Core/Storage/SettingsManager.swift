import Combine
import SwiftUI

enum AudioQuality: String, CaseIterable, Identifiable, Codable {
    case standard
    case higher
    case exhigh
    case lossless
    case hires
    case jyeffect
    case sky
    case jymaster

    var id: String { rawValue }

    /// The one name every platform's tier is shown by. A platform's own
    /// product name (超清母带, 蝰蛇全景声…) is only added beside it, through
    /// `brandName(_:)`, so one platform's brand never names another's file.
    var displayName: String {
        switch self {
        case .standard: return String(localized: "标准")
        case .higher: return String(localized: "较高")
        case .exhigh: return String(localized: "极高")
        case .lossless: return String(localized: "无损")
        case .hires: return "Hi-Res"
        case .jyeffect: return String(localized: "高清臻音")
        case .sky: return String(localized: "全景声")
        case .jymaster: return String(localized: "母带")
        }
    }

    /// The platform's own name for a tier the unified name covers for
    /// several different products; nil where the unified name is enough.
    func brandName(_ provider: MusicProvider) -> String? {
        switch (provider, self) {
        case (.netease, .jymaster): return String(localized: "超清母带")
        case (.netease, .sky): return String(localized: "沉浸环绕声")
        case (.kugou, .jymaster): return String(localized: "蝰蛇超清")
        case (.kugou, .sky): return String(localized: "蝰蛇全景声")
        default: return nil
        }
    }
}

/// Downloads come from custom sources, which offer the LX tiers.
enum DownloadQuality: String, CaseIterable, Identifiable {
    case followPlayback
    case standard
    case higher
    case exhigh
    case lossless
    case hires
    case master

    var id: String { rawValue }

    /// Nil follows the playback preference.
    var fixedQuality: AudioQuality? {
        switch self {
        case .followPlayback: return nil
        case .standard: return .standard
        case .higher: return .higher
        case .exhigh: return .exhigh
        case .lossless: return .lossless
        case .hires: return .hires
        case .master: return .jymaster
        }
    }

    var displayName: String {
        fixedQuality.map { AudioQualityOption.unifiedTitle(quality: $0) } ?? String(localized: "跟随播放音质")
    }

    static var fixedChoices: [DownloadQuality] { allCases.filter { $0 != .followPlayback } }
}

enum AppAppearance: String, CaseIterable, Identifiable {
    case auto, light, dark

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: return String(localized: "跟随系统")
        case .light: return String(localized: "浅色")
        case .dark: return String(localized: "深色")
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .auto: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// 增强版 底栏三选一：iPhone 底部导航的样式。
/// - standard：原版样式。iOS 26 用系统 TabView + 底部附件迷你播放栏，iOS 26 以下用自定义底栏。
/// - appleMusic：Apple Music 风格。迷你播放胶囊与底部导航在同一个液态玻璃容器里，滚动时连续收缩。
/// - safari：Safari 风格。左“推荐”圆形按钮、右“音乐库”圆形按钮，中间是播放胶囊，三个独立玻璃元素。
enum BottomBarStyle: String, CaseIterable, Identifiable {
    case standard
    case appleMusic
    case safari

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .standard: return String(localized: "标准")
        case .appleMusic: return "Apple Music"
        case .safari: return "Safari"
        }
    }

    /// 设置页分段选择器下方的小字说明。
    var detail: String {
        switch self {
        case .standard: return String(localized: "原版底栏：导航与迷你播放栏分开显示。")
        case .appleMusic: return String(localized: "滚动时底栏连续收缩为播放胶囊，上滑滚回顶部时再展开。")
        case .safari: return String(localized: "左推荐、右音乐库两个圆形按钮，中间是播放胶囊。")
        }
    }
}

/// What to show above Japanese lyrics.
enum LyricsAnnotation: String, CaseIterable, Identifiable {
    case off
    case romaji
    case furigana

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .off: return String(localized: "关闭")
        case .romaji: return String(localized: "罗马音")
        case .furigana: return String(localized: "汉字读音")
        }
    }
}

/// Where playback looks for a stream once nothing local plays.
enum PlaybackSourceMode: String, CaseIterable, Identifiable, Sendable {
    /// The platforms' own interfaces and the custom sources, asked at once.
    case auto
    /// Only the platforms' own interfaces.
    case official
    /// Only the imported custom sources.
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: return String(localized: "自动")
        case .official: return String(localized: "官方")
        case .custom: return String(localized: "自定义")
        }
    }

    var summary: String {
        switch self {
        case .auto: return String(localized: "同时查询所有已启用平台的官方接口与自定义音源，最先返回且满足期望音质的音源用于播放。")
        case .official: return String(localized: "同时查询所有已启用平台的官方接口（含登录与游客状态），最先返回且满足期望音质的平台用于播放。")
        case .custom: return String(localized: "只使用已启用的自定义音源，所有歌曲都从自定义音源获取。")
        }
    }

    var usesOfficial: Bool { self != .custom }
    var usesCustom: Bool { self != .official }
}

/// One stop on the expected-quality slider. Spatial audio is a separate
/// switch, since it is a different mix rather than a higher tier.
enum PlaybackQualityLevel: String, CaseIterable, Identifiable, Sendable {
    case standard, higher, exhigh, lossless, hires, master, highest

    var id: String { rawValue }

    var title: String {
        switch self {
        case .standard: return String(localized: "标准")
        case .higher: return String(localized: "较高")
        case .exhigh: return String(localized: "极高")
        case .lossless: return String(localized: "无损")
        case .hires: return String(localized: "Hi-Res")
        case .master: return String(localized: "母带")
        case .highest: return String(localized: "最高")
        }
    }

    /// What the stop asks for, for the label under the slider.
    var detail: String {
        switch self {
        case .standard: return String(localized: "128 kbps")
        case .higher: return String(localized: "192 kbps")
        case .exhigh: return String(localized: "320 kbps")
        case .lossless: return String(localized: "16 bit / 44.1 kHz")
        case .hires: return String(localized: "24 bit 及以上")
        case .master: return String(localized: "母带音质，没有时取最好的一档")
        case .highest: return String(localized: "取能播放的最高一档")
        }
    }

    /// The fixed tier, or nil for "always the highest".
    var quality: AudioQuality? {
        switch self {
        case .standard: return .standard
        case .higher: return .higher
        case .exhigh: return .exhigh
        case .lossless: return .lossless
        case .hires: return .hires
        case .master: return .jymaster
        case .highest: return nil
        }
    }

    init(quality: AudioQuality, alwaysHighest: Bool) {
        if alwaysHighest { self = .highest; return }
        switch quality {
        case .standard: self = .standard
        case .higher: self = .higher
        case .exhigh: self = .exhigh
        case .lossless: self = .lossless
        case .hires, .jyeffect, .sky: self = .hires
        case .jymaster: self = .master
        }
    }
}

/// 增强版 全平台收藏歌单：融合歌单的查看方式。
enum FusedLikesSortMode: String, CaseIterable, Identifiable {
    /// 穿插混排：各平台按名次轮换穿插（A 一首、B 一首……）。
    case interleaved
    /// 按平台分组：各平台的歌单按原顺序依次拼接，界面按平台分段显示。
    case grouped
    /// 按原顺序：各平台的歌单按原顺序依次拼接，单张平铺列表。
    case original

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .interleaved: return String(localized: "穿插混排")
        case .grouped: return String(localized: "按平台分组")
        case .original: return String(localized: "按原顺序")
        }
    }

    var detail: String {
        switch self {
        case .interleaved: return String(localized: "各平台轮流取一首穿插排列，不按平台分块堆在一起")
        case .grouped: return String(localized: "按平台分段显示，每段内保持该平台歌单的原顺序")
        case .original: return String(localized: "各平台歌单按原顺序依次拼接成一张列表")
        }
    }
}

/// 增强版 聚合漫游：电台内容来源。
enum RoamingContentKind: String, CaseIterable, Identifiable {
    /// 私人漫游优先：各平台先取私人漫游电台，没有漫游接口的平台回落到推荐歌曲/每日推荐。
    case roaming
    /// 每日推荐优先：各平台先取推荐歌曲/每日推荐，没有推荐接口的平台回落到私人漫游。
    case recommended

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .roaming: return String(localized: "私人漫游")
        case .recommended: return String(localized: "每日推荐")
        }
    }

    var detail: String {
        switch self {
        case .roaming: return String(localized: "各平台优先取私人漫游电台，没有漫游接口的平台用推荐歌曲或每日推荐补齐")
        case .recommended: return String(localized: "各平台优先取推荐歌曲或每日推荐，没有推荐接口的平台用私人漫游补齐")
        }
    }
}

@MainActor
final class SettingsManager: ObservableObject {
    static let shared = SettingsManager()

    /// Internal rather than private: `AudioCache` reads its own limit straight
    /// from `UserDefaults` before any settings object exists, and must spell
    /// the key the same way.
    enum Keys {
        static let quality = "settings.audioQuality"
        static let highestQuality = "settings.alwaysHighestAudioQuality"
        static let preferSpatialAudio = "settings.preferSpatialAudio"
        static let autoPreferSource = "settings.autoPreferSource"  // replaced by `sourceMode`
        static let sourceMode = "settings.playbackSourceMode"
        static let wifiQuality = "settings.wifiPlaybackQuality"
        static let cellularQuality = "settings.cellularPlaybackQuality"
        static let downloadQuality = "settings.downloadQuality"
        static let appearance = "settings.appearance"
        static let showTranslation = "settings.showLyricsTranslation"
        static let showRomaji = "settings.showLyricsRomaji"  // migrated to `annotation`
        static let annotation = "settings.lyricsAnnotation"
        static let verbatimLyrics = "settings.verbatimLyrics"
        static let volume = "settings.volume"
        static let fmMode = "settings.fmMode"
        /// Removed settings from older builds, deleted at launch.
        static let legacySourceKeys = ["settings.enableUnblock", "settings.enabledUnblockSources"]
        static let autoCheckUpdates = "settings.autoCheckUpdates"
        static let desktopLyrics = "settings.showDesktopLyrics"
        static let automix = "settings.automixEnabled"
        // 增强版 无缝切歌：无损 0ms 真无缝切歌（默认关闭，与 AutoMix 互斥）。
        static let gaplessPlayback = "settings.gaplessPlaybackEnabled"
        /// Removed with the old macOS AutoMix stack, deleted at launch.
        static let legacyAutoMixKeys = [
            "settings.automixTransitions", "settings.automixOrder",
            "settings.loudnessCompensation", "settings.audioCacheLimit",
        ]
        // 增强版 动态封面多区 / 锁屏全屏：动态封面不再只限 iOS，Mac 与 iPad 也可用。
        static let motionCover = "settings.motionCover"
        // 增强版 动态封面多区 / 锁屏全屏：iOS 26+ 锁屏全屏动态封面（默认关闭）。
        static let lockScreenFullMotionCover = "settings.lockScreenFullMotionCover"
        // 增强版 动态封面多区 / 锁屏全屏：无官方视频时轻呼吸动效兜底（默认开启）。
        static let motionCoverBreathingFallback = "settings.motionCoverBreathingFallback"
        #if os(iOS)
        static let keepNowPlayingAwake = "settings.keepNowPlayingAwake"
        static let mixWithOtherApps = "settings.mixWithOtherApps"
        static let shakeToRotate = "settings.shakeToRotate"
        #endif
        static let desktopLyricsCentered = "settings.desktopLyricsCentered"
        // 增强版 #22：底栏歌词实时显示（默认关闭）。
        static let miniPlayerLyrics = "settings.showMiniPlayerLyrics"
        // 增强版 #20：歌词永不自动全屏（默认关闭；0.1.7 原版无此设置，本次新增）。
        static let neverAutoFullscreenLyrics = "settings.neverAutoFullscreenLyrics"
        // 增强版 #19：账号管理展开/收起（默认展开，状态可记住）。
        static let accountsSectionExpanded = "settings.accountsSectionExpanded"
        // 增强版 底栏三选一：iPhone 底部导航样式（默认标准底栏）。
        static let bottomBarStyle = "settings.bottomBarStyle"
        // 增强版 耳机摘戴自动续播：摘下耳机暂停、15 分钟内戴上自动续播（默认开启）。
        static let headphoneAutoPauseResume = "settings.headphoneAutoPauseResume"
        // 增强版 全平台收藏歌单：融合歌单显示方式与被勾选融入的歌单（持久保存）。
        static let fusedLikesSortMode = "settings.fusedLikesSortMode"
        static let fusedLikesExtraPlaylists = "settings.fusedLikesExtraPlaylists"
        static let fusedLikesExcludedLikedPlaylists = "settings.fusedLikesExcludedLikedPlaylists"
        // 增强版 全平台收藏歌单 打开应用自动刷新同步：打开应用或回到前台时
        // 在后台自动刷新一次融合歌单（默认关闭）。
        static let fusedLikesAutoRefreshOnLaunch = "settings.fusedLikesAutoRefreshOnLaunch"
        // 增强版 聚合漫游：电台内容来源与参与聚合的平台（默认全部已登录平台）。
        static let roamingContentKind = "settings.roamingContentKind"
        static let roamingExcludedProviders = "settings.roamingExcludedProviders"
        // 增强版 自定义功能栏：播放页「···」菜单里显示的增强功能项（按用户排好的顺序存 rawValue）。
        static let customToolbarOrder = "settings.customToolbarOrder"
        static let wideCoverFlowEnabled = "settings.wideCoverFlowEnabled"
        static let mainWindowAmbientBackground = "settings.showMainWindowAmbientBackground"
        static let mainWindowAmbientBackgroundIntensity = "settings.mainWindowAmbientBackgroundIntensity"
        static let enableAudioCache = "settings.enableAudioCache"
        static let audioCacheSizeMB = "settings.audioCacheSizeMB"
        static let audioCacheAutomatic = "settings.audioCacheAutomatic"
    }

    /// The tier the current network asks for. Set by the network's slider;
    /// a direct change (picking a tier while playing) becomes that slider's value.
    @Published var audioQuality: AudioQuality {
        didSet {
            RunLog.setting("播放音质", oldValue, audioQuality)
            UserDefaults.standard.set(audioQuality.rawValue, forKey: Keys.quality)
            storeActiveLevel()
        }
    }

    @Published var alwaysHighestAudioQuality: Bool {
        didSet {
            RunLog.setting("始终最高音质", oldValue, alwaysHighestAudioQuality)
            UserDefaults.standard.set(alwaysHighestAudioQuality, forKey: Keys.highestQuality)
            storeActiveLevel()
        }
    }

    /// Expected quality on Wi-Fi and wired networks.
    @Published var wifiPlaybackQuality: PlaybackQualityLevel {
        didSet {
            RunLog.setting("Wi-Fi 播放音质", oldValue, wifiPlaybackQuality)
            UserDefaults.standard.set(wifiPlaybackQuality.rawValue, forKey: Keys.wifiQuality)
            if !usesCellularQuality, !isApplyingLevel { applyActiveLevel() }
        }
    }

    /// Expected quality on cellular, a personal hotspot or Low Data Mode.
    @Published var cellularPlaybackQuality: PlaybackQualityLevel {
        didSet {
            RunLog.setting("蜂窝网络播放音质", oldValue, cellularPlaybackQuality)
            UserDefaults.standard.set(cellularPlaybackQuality.rawValue, forKey: Keys.cellularQuality)
            if usesCellularQuality, !isApplyingLevel { applyActiveLevel() }
        }
    }

    /// Whether the current network is metered, so the cellular slider applies.
    @Published private(set) var usesCellularQuality = false

    /// Asks for the spatial mix (Dolby Atmos and the like) first, whatever
    /// the slider says, and plays the slider's tier when a song has none.
    @Published var preferSpatialAudio: Bool {
        didSet { RunLog.setting("优先空间音频", oldValue, preferSpatialAudio); UserDefaults.standard.set(preferSpatialAudio, forKey: Keys.preferSpatialAudio) }
    }

    @Published var playbackSourceMode: PlaybackSourceMode {
        didSet { RunLog.setting("音源模式", oldValue, playbackSourceMode); UserDefaults.standard.set(playbackSourceMode.rawValue, forKey: Keys.sourceMode) }
    }

    private var isApplyingLevel = false

    var activePlaybackQuality: PlaybackQualityLevel {
        usesCellularQuality ? cellularPlaybackQuality : wifiPlaybackQuality
    }

    /// Set once the first network report has arrived; until then the Wi-Fi
    /// slider is assumed.
    private var knowsNetwork = false

    /// Follows the network the device is on: the matching slider becomes the
    /// playback preference. The first report always applies, since the tier
    /// restored from the last session may belong to the other network.
    func updateNetwork(metered: Bool) {
        guard !knowsNetwork || metered != usesCellularQuality else { return }
        let previous = activePlaybackQuality
        knowsNetwork = true
        usesCellularQuality = metered
        applyActiveLevel()
        let level = activePlaybackQuality
        RunLog.info(.settings, "当前网络：\(metered ? "蜂窝/计费网络" : "Wi-Fi/常规网络")，期望音质 \(level.title)")
        if level != previous { networkQualityChanged.send(level) }
    }

    /// The expected tier changed because the device moved to another kind of
    /// network; the player moves the song that is playing to it.
    let networkQualityChanged = PassthroughSubject<PlaybackQualityLevel, Never>()

    private func applyActiveLevel() {
        let level = activePlaybackQuality
        isApplyingLevel = true
        defer { isApplyingLevel = false }
        if let quality = level.quality {
            if alwaysHighestAudioQuality { alwaysHighestAudioQuality = false }
            if audioQuality != quality { audioQuality = quality }
        } else if !alwaysHighestAudioQuality {
            alwaysHighestAudioQuality = true
        }
    }

    private func storeActiveLevel() {
        guard !isApplyingLevel else { return }
        let level = PlaybackQualityLevel(quality: audioQuality, alwaysHighest: alwaysHighestAudioQuality)
        isApplyingLevel = true
        defer { isApplyingLevel = false }
        if usesCellularQuality {
            if cellularPlaybackQuality != level { cellularPlaybackQuality = level }
        } else if wifiPlaybackQuality != level {
            wifiPlaybackQuality = level
        }
    }

    var preferredPlaybackQuality: AudioQuality {
        alwaysHighestAudioQuality ? .jymaster : audioQuality
    }

    /// Kept per device: what fits one device's storage may not fit another's.
    @Published var downloadQuality: DownloadQuality {
        didSet { RunLog.setting("下载音质", oldValue, downloadQuality); UserDefaults.standard.set(downloadQuality.rawValue, forKey: Keys.downloadQuality) }
    }

    /// The level new downloads request. Following playback maps "always
    /// highest" to the best tier a custom source can serve.
    var preferredDownloadQuality: AudioQuality {
        if let fixed = downloadQuality.fixedQuality { return fixed }
        return alwaysHighestAudioQuality ? .hires : audioQuality
    }

    static let audioCacheSizeRangeMB = 100...10_000
    static let audioCacheSizeStepMB = 100

    /// Use locally stored audio files before resolving a remote source and
    /// retain completed remote playback for future requests.
    @Published var enableAudioCache: Bool {
        didSet { RunLog.setting("歌曲缓存", oldValue, enableAudioCache); UserDefaults.standard.set(enableAudioCache, forKey: Keys.enableAudioCache) }
    }

    /// Size the song cache from the device's free space instead of
    /// `audioCacheSizeMB`; see `AutomaticCacheLimit`.
    @Published var audioCacheAutomatic: Bool {
        didSet { RunLog.setting("自动缓存上限", oldValue, audioCacheAutomatic); UserDefaults.standard.set(audioCacheAutomatic, forKey: Keys.audioCacheAutomatic) }
    }

    static func normalizedAudioCacheSizeMB(_ value: Int) -> Int {
        let boundedValue = min(
            max(value, audioCacheSizeRangeMB.lowerBound),
            audioCacheSizeRangeMB.upperBound
        )
        let distanceFromLowerBound = boundedValue - audioCacheSizeRangeMB.lowerBound
        return audioCacheSizeRangeMB.lowerBound
            + Int((Double(distanceFromLowerBound) / Double(audioCacheSizeStepMB)).rounded())
                * audioCacheSizeStepMB
    }

    @Published var audioCacheSizeMB: Int {
        didSet {
            let normalizedValue = Self.normalizedAudioCacheSizeMB(audioCacheSizeMB)
            guard normalizedValue == audioCacheSizeMB else {
                audioCacheSizeMB = normalizedValue
                return
            }
            UserDefaults.standard.set(audioCacheSizeMB, forKey: Keys.audioCacheSizeMB)
        }
    }

    /// Light, dark, or following the system. Per device: never taken from sync.
    @Published var appearance: AppAppearance {
        didSet { RunLog.setting("主题", oldValue, appearance); UserDefaults.standard.set(appearance.rawValue, forKey: Keys.appearance) }
    }


    @Published var showLyricsTranslation: Bool {
        didSet { RunLog.setting("歌词翻译", oldValue, showLyricsTranslation); UserDefaults.standard.set(showLyricsTranslation, forKey: Keys.showTranslation) }
    }

    /// Check for updates on launch. When off, no update sheet appears
    /// automatically; the user can still check manually (#42).
    @Published var autoCheckUpdates: Bool {
        didSet {
            RunLog.setting("自动检查更新", oldValue, autoCheckUpdates)
            UserDefaults.standard.set(autoCheckUpdates, forKey: Keys.autoCheckUpdates)
            #if os(macOS)
            UpdaterManager.shared.setAutomaticChecks(autoCheckUpdates)
            #endif
        }
    }

    /// Reading shown for Japanese lyrics: a romaji line above, furigana over
    /// the kanji, or nothing.
    @Published var lyricsAnnotation: LyricsAnnotation {
        didSet { RunLog.setting("日语歌词注音", oldValue, lyricsAnnotation); UserDefaults.standard.set(lyricsAnnotation.rawValue, forKey: Keys.annotation) }
    }

    /// Karaoke-style word-by-word highlighting when the song has verbatim
    /// (yrc) lyrics; falls back to line highlighting when it doesn't.
    @Published private(set) var verbatimLyrics = true

    /// Floating desktop lyrics window (LyricsX-style).
    @Published var showDesktopLyrics: Bool {
        didSet { RunLog.setting("桌面歌词", oldValue, showDesktopLyrics); UserDefaults.standard.set(showDesktopLyrics, forKey: Keys.desktopLyrics) }
    }

    /// The AutoMix master switch (MeloX AutoMix, both platforms). Opt-in:
    /// AutoMix analyzes the upcoming track's audio, which costs CPU and,
    /// for streamed tracks, an extra download.
    @Published var automixEnabled: Bool {
        didSet {
            RunLog.setting("AutoMix", oldValue, automixEnabled)
            UserDefaults.standard.set(automixEnabled, forKey: Keys.automix)
            // 增强版 无缝切歌：与 AutoMix 双向互斥，开 AutoMix 即关无缝。
            if automixEnabled, gaplessPlaybackEnabled { gaplessPlaybackEnabled = false }
        }
    }

    /// 增强版 无缝切歌：无损 0ms 真无缝切歌。默认关闭；开启后下一首
    /// 在上一首结束前 0.14 秒唤醒、重叠 0.08 秒、等功率淡化，采样级
    /// 衔接（Live 演唱会、概念专辑不断气）。与 AutoMix 双向互斥：
    /// 开一个关另一个；比 AutoMix 更省电（不分析音频、不变速）。
    @Published var gaplessPlaybackEnabled: Bool {
        didSet {
            RunLog.setting("无间隙播放", oldValue, gaplessPlaybackEnabled)
            UserDefaults.standard.set(gaplessPlaybackEnabled, forKey: Keys.gaplessPlayback)
            // 与 AutoMix 双向互斥：开无缝即关 AutoMix。
            if gaplessPlaybackEnabled, automixEnabled { automixEnabled = false }
        }
    }

    #if os(iOS)
    /// Keep the screen from auto-locking while the now-playing page is shown.
    @Published var keepNowPlayingAwake: Bool {
        didSet { RunLog.setting("播放页常亮", oldValue, keepNowPlayingAwake); UserDefaults.standard.set(keepNowPlayingAwake, forKey: Keys.keepNowPlayingAwake) }
    }

    /// Play alongside other apps' audio. The system does not treat a mixable
    /// app as the Now Playing app, so the lock screen and CarPlay lose the song.
    @Published var mixWithOtherApps: Bool {
        didSet { RunLog.setting("与其他应用同时播放", oldValue, mixWithOtherApps); UserDefaults.standard.set(mixWithOtherApps, forKey: Keys.mixWithOtherApps) }
    }

    #endif

    /// Match albums with Apple Music's motion artwork and fill the player's
    /// artwork page with it. Experimental, so off until chosen.
    /// 增强版 动态封面多区 / 锁屏全屏：不再只限 iPhone 竖屏，iPad 播放页与
    /// Mac 大画布同样支持（见 NowPlayingView / NowPlayingMotionCover）。
    @Published var motionCoverEnabled: Bool {
        didSet { RunLog.setting("动态封面", oldValue, motionCoverEnabled); UserDefaults.standard.set(motionCoverEnabled, forKey: Keys.motionCover) }
    }

    #if os(iOS)
    /// 增强版 动态封面多区 / 锁屏全屏：iOS 26+ 锁屏用动态封面的画面全屏显示。
    /// 公开 API 无法把视频本身放到锁屏，实际是把动态视频的画面帧作为锁屏
    /// 全屏封面（见 NowPlayingManager）；26 以下仍用静态封面。默认关闭。
    @Published var lockScreenFullMotionCover: Bool {
        didSet { RunLog.setting("锁屏全屏动态封面", oldValue, lockScreenFullMotionCover); UserDefaults.standard.set(lockScreenFullMotionCover, forKey: Keys.lockScreenFullMotionCover) }
    }
    #endif

    /// 增强版 动态封面多区 / 锁屏全屏：没有官方动态视频时，用封面取色做
    /// 轻呼吸动效（缓慢缩放与明暗呼吸）代替静止死图；省电模式、后台或
    /// 暂停时降频或暂停，避免发热耗电。默认开启。
    @Published var motionCoverBreathingFallback: Bool {
        didSet { RunLog.setting("动态封面轻呼吸兜底", oldValue, motionCoverBreathingFallback); UserDefaults.standard.set(motionCoverBreathingFallback, forKey: Keys.motionCoverBreathingFallback) }
    }

    #if os(iOS)
    /// Shake the device to flip between portrait and landscape, even with
    /// the system orientation lock on.
    @Published var shakeToRotate: Bool {
        didSet { RunLog.setting("摇一摇切换横竖屏", oldValue, shakeToRotate); UserDefaults.standard.set(shakeToRotate, forKey: Keys.shakeToRotate) }
    }
    #endif

    /// Lock the desktop-lyrics capsule to the horizontal centre of the screen
    /// instead of the free-drag position (#48).
    @Published var desktopLyricsCentered: Bool {
        didSet { RunLog.setting("桌面歌词水平居中", oldValue, desktopLyricsCentered); UserDefaults.standard.set(desktopLyricsCentered, forKey: Keys.desktopLyricsCentered) }
    }

    /// 增强版 #22：底栏歌词实时显示。默认关闭；开启后底栏第二行显示当前歌词行。
    @Published var showMiniPlayerLyrics: Bool {
        didSet { RunLog.setting("底栏歌词", oldValue, showMiniPlayerLyrics); UserDefaults.standard.set(showMiniPlayerLyrics, forKey: Keys.miniPlayerLyrics) }
    }

    /// 增强版 #20：歌词永不自动全屏。默认关闭；开启后歌词页上滑与闲置都不会自动隐藏控制栏。
    @Published var neverAutoFullscreenLyrics: Bool {
        didSet { RunLog.setting("歌词永不自动全屏", oldValue, neverAutoFullscreenLyrics); UserDefaults.standard.set(neverAutoFullscreenLyrics, forKey: Keys.neverAutoFullscreenLyrics) }
    }

    /// 增强版 #19：账号管理区域是否展开。默认展开，状态随设置持久保存。
    @Published var accountsSectionExpanded: Bool {
        didSet { RunLog.setting("账号管理展开", oldValue, accountsSectionExpanded); UserDefaults.standard.set(accountsSectionExpanded, forKey: Keys.accountsSectionExpanded) }
    }

    /// 增强版 底栏三选一：iPhone 底部导航样式。默认标准底栏，原有行为不变。
    @Published var bottomBarStyle: BottomBarStyle {
        didSet { RunLog.setting("底部导航", oldValue, bottomBarStyle); UserDefaults.standard.set(bottomBarStyle.rawValue, forKey: Keys.bottomBarStyle) }
    }

    /// 增强版 耳机摘戴自动续播。默认开启；关闭后摘下耳机仍按原有行为暂停
    /// （旧设备丢失时暂停），但不再记录续播窗口、戴上后也不自动续播。
    /// 关闭时已在等待的窗口即失效（`HeadphoneAutoResumeMonitor` 每次判断
    /// 前都会读本开关），不会在之后突然续播。
    @Published var headphoneAutoPauseResume: Bool {
        didSet {
            RunLog.setting("耳机摘戴自动续播", oldValue, headphoneAutoPauseResume)
            UserDefaults.standard.set(headphoneAutoPauseResume, forKey: Keys.headphoneAutoPauseResume)
        }
    }

    /// 增强版 全平台收藏歌单：融合歌单的查看方式，默认穿插混排。
    @Published var fusedLikesSortMode: FusedLikesSortMode {
        didSet { RunLog.setting("全平台收藏歌单显示方式", oldValue, fusedLikesSortMode); UserDefaults.standard.set(fusedLikesSortMode.rawValue, forKey: Keys.fusedLikesSortMode) }
    }

    /// 增强版 全平台收藏歌单：用户额外勾选融入的歌单（非「我喜欢」的歌单）。
    /// 存为“平台:歌单 id”，默认空——默认只融入各平台「我喜欢的音乐」。
    @Published var fusedLikesExtraPlaylists: Set<String> {
        didSet { UserDefaults.standard.set(Array(fusedLikesExtraPlaylists).sorted(), forKey: Keys.fusedLikesExtraPlaylists) }
    }

    /// 增强版 全平台收藏歌单：用户取消融入的「我喜欢」歌单。
    /// 存为“平台:歌单 id”，默认空——默认融入各平台「我喜欢的音乐」。
    @Published var fusedLikesExcludedLikedPlaylists: Set<String> {
        didSet { UserDefaults.standard.set(Array(fusedLikesExcludedLikedPlaylists).sorted(), forKey: Keys.fusedLikesExcludedLikedPlaylists) }
    }

    /// 增强版 全平台收藏歌单 打开应用自动刷新同步：打开应用或回到前台时，
    /// 在后台自动刷新一次融合歌单并同步红心。默认关闭；开启后才生效，
    /// 关闭时行为与原来完全一致。
    @Published var fusedLikesAutoRefreshOnLaunch: Bool {
        didSet { RunLog.setting("全平台收藏歌单打开应用自动刷新同步", oldValue, fusedLikesAutoRefreshOnLaunch); UserDefaults.standard.set(fusedLikesAutoRefreshOnLaunch, forKey: Keys.fusedLikesAutoRefreshOnLaunch) }
    }

    /// 增强版 自定义功能栏：播放页「···」菜单里显示的增强功能项，按用户排好的顺序。
    /// 默认只显示专业音效、全平台我喜欢、动态封面三项；与各功能原有设置共用
    /// 同一份状态，这里只存“显示哪些、按什么顺序”，不另起一套开关。
    @Published var customToolbarItems: [CustomToolbarItem] {
        didSet { UserDefaults.standard.set(customToolbarItems.map(\.rawValue), forKey: Keys.customToolbarOrder) }
    }

    /// 某项是否显示在播放页「···」菜单的增强功能分组里。
    func isCustomToolbarItemVisible(_ item: CustomToolbarItem) -> Bool {
        customToolbarItems.contains(item)
    }

    /// 显示/隐藏某项；显示时加到末尾，隐藏时移出，顺序其余不变。
    func setCustomToolbarItemVisible(_ item: CustomToolbarItem, visible: Bool) {
        if visible {
            if !customToolbarItems.contains(item) { customToolbarItems.append(item) }
        } else {
            customToolbarItems.removeAll { $0 == item }
        }
    }

    /// 恢复默认：只显示专业音效、全平台我喜欢、动态封面三项。
    func resetCustomToolbarItems() {
        customToolbarItems = CustomToolbarItem.defaultItems
    }

    /// 增强版 全平台收藏歌单：某歌单是否被勾选融入融合歌单。
    /// 「我喜欢」默认融入，取消勾选后记入排除列表；其他歌单默认不融入，
    /// 勾选后记入额外列表。勾选状态随设置持久保存。
    func isFusedLikesPlaylistIncluded(provider: MusicProvider, playlist: PlaylistSummary) -> Bool {
        let key = Self.fusedLikesPlaylistKey(provider: provider, playlistID: playlist.id)
        if playlist.isLikedSongsList { return !fusedLikesExcludedLikedPlaylists.contains(key) }
        return fusedLikesExtraPlaylists.contains(key)
    }

    func setFusedLikesPlaylistIncluded(_ included: Bool, provider: MusicProvider, playlist: PlaylistSummary) {
        let key = Self.fusedLikesPlaylistKey(provider: provider, playlistID: playlist.id)
        if playlist.isLikedSongsList {
            if included { fusedLikesExcludedLikedPlaylists.remove(key) } else { fusedLikesExcludedLikedPlaylists.insert(key) }
        } else if included {
            fusedLikesExtraPlaylists.insert(key)
        } else {
            fusedLikesExtraPlaylists.remove(key)
        }
    }

    static func fusedLikesPlaylistKey(provider: MusicProvider, playlistID: Int) -> String {
        "\(provider.rawValue):\(playlistID)"
    }

    /// 增强版 聚合漫游：电台内容来源，默认私人漫游优先。
    @Published var roamingContentKind: RoamingContentKind {
        didSet { RunLog.setting("聚合漫游电台内容", oldValue, roamingContentKind); UserDefaults.standard.set(roamingContentKind.rawValue, forKey: Keys.roamingContentKind) }
    }

    /// 增强版 聚合漫游：用户取消参与聚合的平台。存平台 id，默认空——默认全部已登录平台都参与。
    @Published var roamingExcludedProviders: Set<String> {
        didSet { UserDefaults.standard.set(Array(roamingExcludedProviders).sorted(), forKey: Keys.roamingExcludedProviders) }
    }

    /// 增强版 聚合漫游：某平台是否参与聚合漫游。默认全部参与，取消勾选后记入排除列表。
    func isRoamingProviderIncluded(_ provider: MusicProvider) -> Bool {
        !roamingExcludedProviders.contains(provider.rawValue)
    }

    func setRoamingProviderIncluded(_ included: Bool, provider: MusicProvider) {
        if included { roamingExcludedProviders.remove(provider.rawValue) }
        else { roamingExcludedProviders.insert(provider.rawValue) }
    }

    /// Whether Mac and iPad wide windows present supported library/song pages in Cover Flow.
    /// Defaults to true and persists across launches; iPhone landscape always shows Cover Flow.
    @Published var wideCoverFlowEnabled: Bool {
        didSet { RunLog.setting("宽屏封面流", oldValue, wideCoverFlowEnabled); UserDefaults.standard.set(wideCoverFlowEnabled, forKey: Keys.wideCoverFlowEnabled) }
    }

    static let mainWindowAmbientBackgroundIntensityRange = 0.5...1.5

    /// Retained for compatibility with existing views and older sync records.
    @Published private(set) var showMainWindowAmbientBackground = false

    /// Multiplier applied to the main interface's artwork tint.
    @Published var mainWindowAmbientBackgroundIntensity: Double {
        didSet {
            UserDefaults.standard.set(
                mainWindowAmbientBackgroundIntensity,
                forKey: Keys.mainWindowAmbientBackgroundIntensity
            )
        }
    }
    private init() {
        let defaults = UserDefaults.standard
        let storedQuality = defaults.string(forKey: Keys.quality).flatMap(AudioQuality.init) ?? .exhigh
        let storedHighest = defaults.bool(forKey: Keys.highestQuality)
        audioQuality = storedQuality
        alwaysHighestAudioQuality = storedHighest
        // Both networks start from the single preference older versions kept.
        let legacyLevel = PlaybackQualityLevel(quality: storedQuality, alwaysHighest: storedHighest)
        let wifiLevel = defaults.string(forKey: Keys.wifiQuality).flatMap(PlaybackQualityLevel.init) ?? legacyLevel
        wifiPlaybackQuality = wifiLevel
        cellularPlaybackQuality = defaults.string(forKey: Keys.cellularQuality).flatMap(PlaybackQualityLevel.init) ?? legacyLevel
        // The stored tier is whichever network was last active; start from the
        // Wi-Fi slider until the network monitor reports.
        if let quality = wifiLevel.quality {
            audioQuality = quality
            alwaysHighestAudioQuality = false
        } else {
            alwaysHighestAudioQuality = true
        }
        preferSpatialAudio = defaults.bool(forKey: Keys.preferSpatialAudio)
        playbackSourceMode = defaults.string(forKey: Keys.sourceMode).flatMap(PlaybackSourceMode.init) ?? .auto
        defaults.removeObject(forKey: Keys.autoPreferSource)
        downloadQuality = defaults.string(forKey: Keys.downloadQuality).flatMap(DownloadQuality.init) ?? .followPlayback
        enableAudioCache = defaults.object(forKey: Keys.enableAudioCache) as? Bool ?? true
        // A size somebody chose stays chosen; the untouched default becomes automatic.
        audioCacheAutomatic = defaults.object(forKey: Keys.audioCacheAutomatic) as? Bool
            ?? (defaults.object(forKey: Keys.audioCacheSizeMB) as? Int).map { $0 == AudioCache.defaultMaximumSizeMB } ?? true
        let storedAudioCacheSizeMB = defaults.object(forKey: Keys.audioCacheSizeMB) as? Int
            ?? AudioCache.defaultMaximumSizeMB
        let normalizedAudioCacheSizeMB = Self.normalizedAudioCacheSizeMB(storedAudioCacheSizeMB)
        audioCacheSizeMB = normalizedAudioCacheSizeMB
        defaults.set(normalizedAudioCacheSizeMB, forKey: Keys.audioCacheSizeMB)
        appearance = defaults.string(forKey: Keys.appearance).flatMap(AppAppearance.init) ?? .auto
        defaults.removeObject(forKey: "settings.nowPlayingMode")
        showLyricsTranslation = defaults.object(forKey: Keys.showTranslation) as? Bool ?? true
        // Carry over the old on/off romaji toggle for anyone who had it on.
        let storedAnnotation = defaults.string(forKey: Keys.annotation).flatMap(LyricsAnnotation.init)
            ?? (defaults.bool(forKey: Keys.showRomaji) ? .romaji : .off)
        // Furigana no longer has a settings entry; keep only the romaji toggle.
        let annotation = storedAnnotation == .furigana ? LyricsAnnotation.off : storedAnnotation
        lyricsAnnotation = annotation
        defaults.set(annotation.rawValue, forKey: Keys.annotation)
        defaults.set(true, forKey: Keys.verbatimLyrics)
        Keys.legacySourceKeys.forEach(defaults.removeObject(forKey:))
        autoCheckUpdates = defaults.object(forKey: Keys.autoCheckUpdates) as? Bool ?? true
        showDesktopLyrics = defaults.object(forKey: Keys.desktopLyrics) as? Bool ?? false
        automixEnabled = defaults.object(forKey: Keys.automix) as? Bool ?? false
        // 增强版 无缝切歌：默认关闭；与 AutoMix 互斥，旧存量里若两个都开，
        // 以 AutoMix 为准（无缝关）。
        gaplessPlaybackEnabled = (defaults.object(forKey: Keys.gaplessPlayback) as? Bool ?? false) && !automixEnabled
        Keys.legacyAutoMixKeys.forEach(defaults.removeObject(forKey:))
        #if os(iOS)
        keepNowPlayingAwake = defaults.bool(forKey: Keys.keepNowPlayingAwake)
        mixWithOtherApps = defaults.bool(forKey: Keys.mixWithOtherApps)
        shakeToRotate = defaults.bool(forKey: Keys.shakeToRotate)
        #endif
        // 增强版 动态封面多区 / 锁屏全屏：动态封面开关全平台生效，默认关闭。
        motionCoverEnabled = defaults.bool(forKey: Keys.motionCover)
        #if os(iOS)
        lockScreenFullMotionCover = defaults.object(forKey: Keys.lockScreenFullMotionCover) as? Bool ?? false
        #endif
        // 增强版 动态封面多区 / 锁屏全屏：轻呼吸兜底默认开启。
        motionCoverBreathingFallback = defaults.object(forKey: Keys.motionCoverBreathingFallback) as? Bool ?? true
        desktopLyricsCentered = defaults.object(forKey: Keys.desktopLyricsCentered) as? Bool ?? false
        // 增强版：三项新设置均有明确默认值，旧版本升级后行为与原来一致。
        showMiniPlayerLyrics = defaults.object(forKey: Keys.miniPlayerLyrics) as? Bool ?? false
        neverAutoFullscreenLyrics = defaults.object(forKey: Keys.neverAutoFullscreenLyrics) as? Bool ?? false
        accountsSectionExpanded = defaults.object(forKey: Keys.accountsSectionExpanded) as? Bool ?? true
        // 增强版 底栏三选一：旧版本升级后默认标准底栏，行为与原来一致。
        bottomBarStyle = defaults.string(forKey: Keys.bottomBarStyle).flatMap(BottomBarStyle.init) ?? .standard
        // 增强版 耳机摘戴自动续播：默认开启，旧版本升级后即生效。
        headphoneAutoPauseResume = defaults.object(forKey: Keys.headphoneAutoPauseResume) as? Bool ?? true
        // 增强版 全平台收藏歌单：默认穿插混排、默认只融入各平台「我喜欢」。
        fusedLikesSortMode = defaults.string(forKey: Keys.fusedLikesSortMode).flatMap(FusedLikesSortMode.init) ?? .interleaved
        fusedLikesExtraPlaylists = Set(defaults.stringArray(forKey: Keys.fusedLikesExtraPlaylists) ?? [])
        fusedLikesExcludedLikedPlaylists = Set(defaults.stringArray(forKey: Keys.fusedLikesExcludedLikedPlaylists) ?? [])
        // 增强版 全平台收藏歌单 打开应用自动刷新同步：默认关闭，旧版本升级后行为不变。
        fusedLikesAutoRefreshOnLaunch = defaults.object(forKey: Keys.fusedLikesAutoRefreshOnLaunch) as? Bool ?? false
        // 增强版 聚合漫游：默认私人漫游优先、默认全部已登录平台参与。
        roamingContentKind = defaults.string(forKey: Keys.roamingContentKind).flatMap(RoamingContentKind.init) ?? .roaming
        roamingExcludedProviders = Set(defaults.stringArray(forKey: Keys.roamingExcludedProviders) ?? [])
        // 增强版 自定义功能栏：没存过时默认显示专业音效、全平台我喜欢、动态封面；
        // 存过时按存的顺序恢复，只保留本平台可用的项并去重，空数组表示用户全部隐藏。
        if let storedOrder = defaults.stringArray(forKey: Keys.customToolbarOrder) {
            var seen = Set<String>()
            customToolbarItems = storedOrder.compactMap { CustomToolbarItem(rawValue: $0) }
                .filter { $0.isAvailable && seen.insert($0.rawValue).inserted }
        } else {
            customToolbarItems = CustomToolbarItem.defaultItems
        }
        wideCoverFlowEnabled = defaults.object(forKey: Keys.wideCoverFlowEnabled) as? Bool ?? true
        defaults.set(false, forKey: Keys.mainWindowAmbientBackground)
        let storedAmbientBackgroundIntensity = defaults.object(
            forKey: Keys.mainWindowAmbientBackgroundIntensity
        ) as? Double ?? 1
        mainWindowAmbientBackgroundIntensity = min(
            max(storedAmbientBackgroundIntensity, Self.mainWindowAmbientBackgroundIntensityRange.lowerBound),
            Self.mainWindowAmbientBackgroundIntensityRange.upperBound
        )
    }
}
