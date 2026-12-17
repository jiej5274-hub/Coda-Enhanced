import Combine
import Foundation
import Network

/// 增强版 全平台收藏歌单：把已登录全部平台的「我喜欢的音乐」融合成一张完整歌单。
/// 移植 91vrvd/Coda v1.2.1 的公开说明（第 5 项），按 0.1.7 已有代码重新实现，
/// 未整段照抄 91vrvd 的源码；91vrvd 具体的融合实现文件未在公开搜索中直接定位到，
/// 本实现以 0.1.7 的 `LikedSongsView`、`AggregateMode`、`SearchIdentity` 为基础。
/// 未改 bundle ID、签名、许可证，未内置自定义音源脚本、第三方插件、预设仓库地址。

/// 融合后的一首歌：去重后的代表版本，以及它在哪些平台出现。
struct FusedTrack: Identifiable {
    /// 稳定的去重键：标题底本 + 主歌手 + 版本标签（Live / Remix 等）。
    let key: String
    /// 代表版本：按平台顺序排在最前面的那个平台的版本。
    let track: Track
    /// 该录音出现过的平台，按用户排好的平台顺序。
    var providers: [MusicProvider]
    /// 每个平台上的对应版本（用于播放、红心状态与同步）。
    var versions: [MusicProvider: Track]

    var id: String { key }
}

/// 增强版 全平台收藏歌单 打开应用自动刷新同步：保证网络状态的一次性
/// 判断只恢复一次（NWPathMonitor 回调与超时兜底可能同时到达）。
private final class FusedLikesAutoRefreshResumeGuard: @unchecked Sendable {
    private let lock = NSLock()
    private var resumed = false
    /// 第一次调用返回 true，之后都返回 false。
    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !resumed else { return false }
        resumed = true
        return true
    }
}

/// 增强版 全平台收藏歌单：融合歌单的数据源。
/// 每个被勾选的歌单各用一个 `PlaylistContent` 加载（与 `LikedSongsView` 的
/// `LikedSongsSources` 相同的做法），再按去重规则合并成一张歌单。
@MainActor
final class FusedLikesStore: ObservableObject {
    static let shared = FusedLikesStore()

    @Published private(set) var tracks: [FusedTrack] = []
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    private var contents: [String: PlaylistContent] = [:]
    private var subscriptions: [String: AnyCancellable] = [:]
    /// 上一次成功合并时的原始分平台列表：改显示方式时直接重排，不重新联网。
    private var cachedLists: [(provider: MusicProvider, playlistID: Int, tracks: [Track])] = []
    /// 上一次合并结果与成功加载过的平台，用于识别“某平台取消/新点红心”。
    private var previousTracks: [FusedTrack] = []
    private var previousLoadedProviders: Set<MusicProvider> = []
    /// 上一次合并时是哪组账号（平台 + 各平台当前用户）。切号后快照失效，
    /// 必须按新账号重新建立基准，否则会把换号后的歌单差异误判成取消红心。
    private var previousSourceIdentity = ""
    /// 增强版 全平台收藏歌单 打开应用自动刷新同步：上次自动刷新成功的时间，
    /// 融合歌单页打开时显示；有平台失败时不更新。重启后仍在（UserDefaults）。
    @Published private(set) var lastAutoRefreshAt: Date?
    /// 正在后台自动刷新时为 true，重复触发直接返回，不叠加刷两次。
    private var isAutoRefreshing = false
    /// 上次自动刷新尝试的时间（成功失败都记），用于 10 分钟节流；重启后仍在。
    private var lastAutoRefreshAttemptAt: Date?

    private var mode: AggregateMode { .shared }
    private var settings: SettingsManager { .shared }
    private var account: AccountStore { .shared }

    private init() {
        // 增强版 全平台收藏歌单 打开应用自动刷新同步：恢复上次自动刷新的
        // 时间戳，节流在重启后仍然生效，不会在启动后立刻重复刷。
        let defaults = UserDefaults.standard
        lastAutoRefreshAttemptAt = defaults.object(forKey: Self.lastAutoRefreshAttemptKey) as? Date
        lastAutoRefreshAt = defaults.object(forKey: Self.lastAutoRefreshKey) as? Date
    }

    // MARK: - 融入的歌单

    /// 当前被勾选的歌单：默认只融入各平台「我喜欢的音乐」，用户可在设置里
    /// 勾选/取消任意平台的任意歌单；未登录或未启用的平台不在其中。
    func sources() -> [(provider: MusicProvider, summary: PlaylistSummary)] {
        mode.providers.flatMap { provider in
            mode.playlists(of: provider)
                .filter { settings.isFusedLikesPlaylistIncluded(provider: provider, playlist: $0) }
                .map { (provider, $0) }
        }
    }

    private func contentKey(provider: MusicProvider, playlistID: Int) -> String {
        "\(provider.rawValue):\(playlistID)"
    }

    private func content(for source: (provider: MusicProvider, summary: PlaylistSummary)) -> PlaylistContent {
        let key = contentKey(provider: source.provider, playlistID: source.summary.id)
        if let content = contents[key] { return content }
        let content = PlaylistContent(playlistID: source.summary.id)
        contents[key] = content
        subscriptions[key] = content.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
        return content
    }

    // MARK: - 加载与合并

    /// 加载全部被勾选歌单并合并。切号、刷新、点红心/取消红心后，调用方
    /// （融合歌单页的 `panelRefresh`，其 key 包含 `account.libraryRevision`）
    /// 会重新调这里，融合歌单随之跟随变化。
    func refresh(force: Bool = false) async {
        let sources = sources()
        let wanted = Set(sources.map { contentKey(provider: $0.provider, playlistID: $0.summary.id) })
        contents = contents.filter { wanted.contains($0.key) }
        subscriptions = subscriptions.filter { wanted.contains($0.key) }
        guard !sources.isEmpty else {
            tracks = []
            cachedLists = []
            previousTracks = []
            previousLoadedProviders = []
            previousSourceIdentity = ""
            isLoading = false
            errorMessage = nil
            return
        }
        isLoading = tracks.isEmpty
        errorMessage = nil
        // 各平台并行加载；慢的平台不拖住其他平台。
        await withTaskGroup(of: Void.self) { group in
            for source in sources {
                group.addTask { @MainActor in
                    let content = self.content(for: source)
                    await content.load(summary: source.summary)
                }
            }
        }
        let lists = sources.map { (provider: $0.provider, playlistID: $0.summary.id, tracks: content(for: $0).orderedTracks) }
        cachedLists = lists
        let loadedProviders = Set(sources.compactMap { source in
            content(for: source).errorMessage == nil ? source.provider : nil
        })
        let errors = sources.compactMap { source in
            content(for: source).errorMessage.map { "\(source.provider.name)：\($0)" }
        }
        errorMessage = errors.isEmpty ? nil : errors.joined(separator: "\n")
        let merged = Self.merge(lists: lists, mode: settings.fusedLikesSortMode)
        // 切号（或增减已登录平台）后，旧快照不再可比：按新账号重新建立基准，
        // 本次不做任何同步，避免把换号后的歌单差异误判成取消红心。
        let identity = mode.providers.map { "\($0.rawValue):\(mode.userID(of: $0) ?? "")" }.joined(separator: ",")
        let identityChanged = identity != previousSourceIdentity
        previousSourceIdentity = identity
        let old = identityChanged ? [] : previousTracks
        let previousLoaded = identityChanged ? [] : previousLoadedProviders
        tracks = merged
        previousTracks = merged
        previousLoadedProviders = loadedProviders
        isLoading = false
        // 增强版 全平台收藏歌单：同步跟随。某平台的红心变化被刷新带进来后，
        // 把它同步给其他平台（见 propagateChanges 的守则）。
        await propagateChanges(from: old, to: merged, previousLoaded: previousLoaded, loaded: loadedProviders)
    }

    /// 只改显示方式时重排已缓存的列表，不重新联网。
    func applySortMode() {
        guard !cachedLists.isEmpty else { return }
        tracks = Self.merge(lists: cachedLists, mode: settings.fusedLikesSortMode)
        previousTracks = tracks
    }

    // MARK: - 增强版 全平台收藏歌单 打开应用自动刷新同步

    /// 距上次自动刷新尝试不足这么久时跳过，避免每次切回前台都无节制地刷。
    static let autoRefreshMinimumInterval: TimeInterval = 10 * 60
    private static let lastAutoRefreshAttemptKey = "settings.fusedLikesLastAutoRefreshAttemptAt"
    private static let lastAutoRefreshKey = "settings.fusedLikesLastAutoRefreshAt"

    /// 打开应用 / 回到前台时在后台自动刷新一次融合歌单。
    /// 调用方只管起 Task，不阻塞启动、不弹全屏加载；失败静默，不弹窗。
    /// - 开关默认关闭，关闭时什么都不做，原有行为不变；
    /// - 节流：距上次自动刷新尝试不足 10 分钟跳过；正在刷时重复调用直接返回；
    /// - 低数据模式 / 无网络时跳过（见 `networkAllowsAutoRefresh`）；
    /// - 未登录任何平台时跳过；歌单列表尚未就绪时也不误判，下次回到前台再试。
    /// 刷新本身与融合歌单页的 `load()` 同一套顺序：先让各平台的歌单列表
    /// 本身刷新，再加载被勾选的歌单并合并、走 `propagateChanges` 补同步，
    /// 防误操作守则（切号后重建基准、失败平台不参与、每刷最多 10 首）
    /// 全部原样生效，不另起一套同步。
    func maybeAutoRefreshOnActivation() async {
        guard settings.fusedLikesAutoRefreshOnLaunch else { return }
        guard !isAutoRefreshing else { return }
        if let lastAttempt = lastAutoRefreshAttemptAt,
           Date().timeIntervalSince(lastAttempt) < Self.autoRefreshMinimumInterval { return }
        guard !mode.providers.isEmpty else { return }
        guard await Self.networkAllowsAutoRefresh() else { return }
        isAutoRefreshing = true
        defer { isAutoRefreshing = false }
        lastAutoRefreshAttemptAt = Date()
        UserDefaults.standard.set(lastAutoRefreshAttemptAt, forKey: Self.lastAutoRefreshAttemptKey)
        await AggregateMode.shared.refresh(force: false)
        await account.refreshLibrary(force: false)
        await refresh(force: false)
        // 只有全部平台都成功才记为“上次自动刷新时间”；有平台失败时
        // errorMessage 已按 v5 样式留在融合歌单页顶，下次回到前台
        // （满 10 分钟后）或手动下拉时再重试。
        if errorMessage == nil {
            lastAutoRefreshAt = Date()
            UserDefaults.standard.set(lastAutoRefreshAt, forKey: Self.lastAutoRefreshKey)
        }
    }

    /// 当前网络是否允许自动刷新：无网或低数据模式时跳过。
    /// 蜂窝网络本身不跳过，只跳过系统低数据模式（`isConstrained`）。
    private static func networkAllowsAutoRefresh() async -> Bool {
        await withCheckedContinuation { continuation in
            let resumeGuard = FusedLikesAutoRefreshResumeGuard()
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { path in
                guard resumeGuard.claim() else { return }
                monitor.cancel()
                continuation.resume(returning: path.status == .satisfied && !path.isConstrained)
            }
            monitor.start(queue: DispatchQueue.global(qos: .utility))
            // 兜底：2 秒内拿不到网络状态就不等了，放行本次刷新，让它自己
            // 按失败处理（失败平台不参与同步、不弹窗，见 refresh）。
            Task {
                try? await Task.sleep(for: .seconds(2))
                guard resumeGuard.claim() else { return }
                monitor.cancel()
                continuation.resume(returning: true)
            }
        }
    }

    // MARK: - 去重与混排

    /// 按显示方式排序后去重。同一首歌在多个平台出现时只保留一条代表版本，
    /// 但记下它在哪些平台出现过；Live / Remix / 现场 / 混音等版本标签不同
    /// 的视为不同歌曲，自动保留，不误删。
    static func merge(lists: [(provider: MusicProvider, playlistID: Int, tracks: [Track])],
                      mode: FusedLikesSortMode) -> [FusedTrack] {
        var ordered: [(provider: MusicProvider, playlistID: Int, track: Track)] = []
        switch mode {
        case .interleaved:
            // 穿插混排：各平台按名次轮换取一首，A 一首、B 一首……，而不是按平台分块堆在一起。
            for rank in 0..<(lists.map(\.tracks.count).max() ?? 0) {
                for list in lists where rank < list.tracks.count {
                    ordered.append((list.provider, list.playlistID, list.tracks[rank]))
                }
            }
        case .grouped, .original:
            // 按平台分组与按原顺序共用同一份拼接顺序：各平台列表按原顺序依次拼接。
            // 区别只在界面：分组模式按平台分段显示，原顺序模式是单张平铺列表。
            for list in lists {
                for track in list.tracks { ordered.append((list.provider, list.playlistID, track)) }
            }
        }
        var fused: [FusedTrack] = []
        var buckets: [String: [Int]] = [:]
        for item in ordered {
            let key = dedupKey(for: item.track)
            let candidates = buckets[key] ?? []
            if let index = candidates.first(where: { isSameRecording(fused[$0].track, item.track) }) {
                if fused[index].versions[item.provider] == nil {
                    fused[index].providers.append(item.provider)
                    fused[index].versions[item.provider] = item.track
                }
                continue
            }
            buckets[key, default: []].append(fused.count)
            fused.append(FusedTrack(key: key, track: item.track, providers: [item.provider],
                                    versions: [item.provider: item.track]))
        }
        return fused
    }

    /// 去重键：标题底本 + 主歌手 + 版本标签。版本标签不同则键不同，
    /// Live / Remix / 现场 / 混音版永远不会被当成同一首歌去重掉。
    private static func dedupKey(for track: Track) -> String {
        let parsed = RecordingTitle(track.name)
        let base = parsed.base.isEmpty ? RecordingMatcher.normalized(track.name) : parsed.base
        let artist = track.artists.first.map { RecordingArtistName.key($0.name) } ?? ""
        guard !base.isEmpty else { return "id:\(track.provider.rawValue):\(track.id)" }
        return "\(base)|\(artist)|\(parsed.versions.sorted().joined(separator: ","))"
    }

    /// 是否同一录音：优先用 `SearchIdentity` 的严格规则（标题底本、版本标签、
    /// 主歌手、专辑、时长都对得上）；专辑缺失时回落到标题/歌手/时长 + 版本标签。
    static func isSameRecording(_ a: Track, _ b: Track) -> Bool {
        if let identityA = SearchIdentity.song(a), let identityB = SearchIdentity.song(b) {
            return identityA.matches(identityB)
        }
        let titleA = RecordingTitle(a.name), titleB = RecordingTitle(b.name)
        guard titleA.base == titleB.base, !titleA.base.isEmpty,
              titleA.versions == titleB.versions else { return false }
        let artistsA = Set(a.artists.flatMap { RecordingArtistName.spellings(of: $0.name) })
        let artistsB = Set(b.artists.flatMap { RecordingArtistName.spellings(of: $0.name) })
        // 增强版 性能修复 卡顿/后台CPU：顺手修正 v5 留下的笔误——此处原写
        // `bArtists`，但上面声明的常量是 `artistsB`，未定义的标识符会导致
        // 整个 target 编译失败；改动仅此一个标识符，去重逻辑本身不变。
        guard !artistsA.isDisjoint(with: artistsB) else { return false }
        guard a.durationMS > 0, b.durationMS > 0 else { return false }
        // 演唱会同一首歌前后两次长度接近，Live 版用更严的 1 秒容差。
        let tolerance = titleA.versions.contains("live") ? 1_000 : 3_000
        return abs(a.durationMS - b.durationMS) <= tolerance
    }

    // MARK: - 同步跟随

    /// 把某平台的红心变化同步给其他平台。只在同时满足以下条件时才动手，
    /// 避免把加载失败误判成取消红心、避免来回同步：
    /// - 该录音在上一次合并里已经存在（不是首次加载）；
    /// - 变化的那个平台在上一次和这一次都加载成功；
    /// - 各平台当前登录的账号与上一次相同（切号后先重建基准，不同步）；
    /// - 每刷新一次最多同步 10 首。
    /// 复用增强版 v1 #18 的思路：先在目标平台上找到同一首歌
    /// （`matchTrack`，与 `AddToPlaylistContent.target(on:)` 同一套严格匹配），
    /// 再只在当前状态与目标不一致时才操作。#18 本身在收藏面板里已经把
    /// 点红心/取消红心同步到了其他平台，这里补的是从其他入口
    /// （如平台原生端、切号后刷新）带进来的变化。
    private func propagateChanges(from old: [FusedTrack], to new: [FusedTrack],
                                  previousLoaded: Set<MusicProvider>, loaded: Set<MusicProvider>) async {
        guard !old.isEmpty, !new.isEmpty else { return }
        let oldByKey = Dictionary(old.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        var actions = 0
        for fused in new {
            guard actions < 10, let previous = oldByKey[fused.key] else { continue }
            let removed = previous.providers.filter { !fused.providers.contains($0) }
            let added = fused.providers.filter { !previous.providers.contains($0) }
            // 某平台取消红心：其他平台仍留着的同一首歌跟着取消。
            for provider in removed where previousLoaded.contains(provider) && loaded.contains(provider) {
                for remaining in fused.providers where remaining != provider {
                    guard let target = fused.versions[remaining],
                          account.isLiked(target.id) else { continue }
                    actions += 1
                    await account.toggleLike(trackID: target.id)
                }
            }
            // 某平台新点了红心：同步给其他已登录但还没有这首歌的平台。
            for provider in added where previousLoaded.contains(provider) && loaded.contains(provider) {
                for missing in mode.providers where !fused.providers.contains(missing)
                        && missing.supportsFavoriteChanges && account.isLoggedIn(on: missing) {
                    guard actions < 10 else { break }
                    guard let target = await matchTrack(fused.track, on: missing),
                          !account.isLiked(target.id) else { continue }
                    actions += 1
                    await account.toggleLike(trackID: target.id)
                }
            }
        }
    }

    /// 在目标平台上找同一首歌；与 `AddToPlaylistContent.target(on:)` 同一套
    /// 严格匹配（标题、歌手、时长），找不到返回 nil，不猜。
    private func matchTrack(_ track: Track, on platform: MusicProvider) async -> Track? {
        if platform == track.provider { return track }
        let query = AudioSourceQuery(track: track)
        let songs = try? await MusicProviderContext.scope(platform) {
            try await MusicLibrary.search(query.keyword, type: .songs,
                                          limit: AudioSourceTrackMatcher.candidateLimit).songs
        }
        guard let songs, !Task.isCancelled else { return nil }
        return AudioSourceTrackMatcher.best(query, in: songs.map {
            AudioSourceCandidate(title: $0.name, artist: $0.artistNames, album: $0.album.name,
                                 durationMS: $0.durationMS, payload: $0)
        })
    }
}
