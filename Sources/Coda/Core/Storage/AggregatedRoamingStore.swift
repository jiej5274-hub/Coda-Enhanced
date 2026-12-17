import Combine
import Foundation

/// 增强版 聚合漫游：把已登录各平台的漫游电台聚合到一个入口。
/// 移植 91vrvd/Coda v1.2.0 的公开说明（第 22 项）——“推荐页新增跨平台多源
/// 「聚合漫游」；新增多平台自由组合的「聚合漫游」电台”——按 0.1.7 已有代码
/// 重新实现，未整段照抄 91vrvd 的源码；91vrvd 具体的漫游实现文件未在公开
/// 搜索中直接定位到。未改 bundle ID、签名、许可证，未内置自定义音源脚本、
/// 第三方插件、预设仓库地址；不做本机音频扫描、不做音源测速排序。
///
/// 漫游内容只取各平台官方接口：私人漫游（`PlatformPersonalFM`）、推荐歌曲
/// （`PlatformRecommendedSongs`）、每日推荐（`PlatformDailySongs`），三者
/// 按“电台内容”设置排优先级，缺哪个回落到下一个。未登录、未启用或在设置
/// 里取消勾选的平台跳过，不弹登录。播放走 0.1.7 已有的播放队列
/// （`PlayerService.play(tracks:source:)`），切歌、喜欢、收藏沿用现有逻辑；
/// 队列快播完时用 `PlayerService.appendToPlayNext` 续上新的一批，保持连续播放。

/// 增强版 聚合漫游：漫游电台。一个电台是“全部平台混合”或“单个平台”。
enum RoamingStation: Hashable, Identifiable {
    /// 全部参与聚合的平台，按名次轮换穿插混排。
    case all
    /// 只听某一个平台的漫游。
    case provider(MusicProvider)

    var id: String { rawValue }

    var rawValue: String {
        switch self {
        case .all: return "all"
        case .provider(let provider): return provider.rawValue
        }
    }

    init(rawValue: String) {
        if rawValue == "all" { self = .all }
        else if let provider = MusicProvider(rawValue: rawValue) { self = .provider(provider) }
        else { self = .all }
    }

    var displayName: String {
        switch self {
        case .all: return String(localized: "全部平台")
        case .provider(let provider): return provider.name
        }
    }
}

/// 增强版 聚合漫游：漫游电台的数据源。
/// 每批按电台取各平台的漫游/推荐歌曲，用 `FusedLikesStore.merge`（穿插混排）
/// 去重后拼成一批；同一首歌在多个平台出现时只留一条，不重复播。
@MainActor
final class AggregatedRoamingStore: ObservableObject {
    static let shared = AggregatedRoamingStore()

    /// 当前一批的歌：浏览列表，也是“全部播放”时的队列。
    @Published private(set) var tracks: [Track] = []
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    /// 各平台本批贡献的歌数（按用户排好的平台顺序）。
    @Published private(set) var providerCounts: [(provider: MusicProvider, count: Int)] = []
    /// 本批取失败的平台与原因；失败平台的歌不进列表，不误判。
    @Published private(set) var failedProviders: [(provider: MusicProvider, message: String)] = []
    /// 参与聚合但没有任何漫游/推荐接口的平台：不取、不报错，只在页里说明。
    @Published private(set) var unsupportedProviders: [MusicProvider] = []
    /// 当前电台；换台后持久保存，下次打开还是这个台。
    @Published var station: RoamingStation {
        didSet { UserDefaults.standard.set(station.rawValue, forKey: Self.stationKey) }
    }
    /// 正在后台自动续一批时为 true，重复触发直接返回，不叠加。
    @Published private(set) var isRefilling = false

    /// 本台已播过/已见过的歌 id：换一批与自动续播时排除，避免同一台里反复播同一首。
    private var seenIDs: Set<Int> = []
    /// 交给播放器当漫游播过的歌 id（“全部播放”与自动续播追加的）。
    /// 刷新/换台替换浏览列表时它不动，所以正在播的队列与自动续播不受影响；
    /// 换台、换一批、换内容源时按新一批重建。
    private var roamingSessionTrackIDs: Set<Int> = []
    private var isFetching = false
    private var cancellables = Set<AnyCancellable>()

    private var mode: AggregateMode { .shared }
    private var settings: SettingsManager { .shared }
    private var player: PlayerService { .shared }

    private static let stationKey = "settings.roamingStation"
    /// 浏览列表最多保留这么多首：自动续播不断追加时，播过的旧歌从列表头上裁掉，
    /// 列表不会越长越长；正在播的歌与它后面的歌不受影响。
    private static let maxListedTracks = 300

    private init() {
        let savedStation = UserDefaults.standard.string(forKey: Self.stationKey) ?? RoamingStation.all.rawValue
        station = RoamingStation(rawValue: savedStation)
        // 增强版 聚合漫游：播到队列尾巴时自动续一批。播放器的当前歌曲一变
        // 就检查一次；不是漫游播放、队列还长、或正在续时直接返回。
        PlayerService.shared.$currentTrack.sink { [weak self] _ in
            Task { @MainActor [weak self] in await self?.maybeRefillIfNeeded() }
        }.store(in: &cancellables)
    }

    // MARK: - 电台与参与平台

    /// 当前电台要取的平台：已登录、已启用、且在设置里勾选参与聚合的。
    /// 未登录平台不在其中，不弹登录。
    func roamingProviders() -> [MusicProvider] {
        let included = mode.providers.filter { settings.isRoamingProviderIncluded($0) }
        switch station {
        case .all: return included
        case .provider(let provider): return included.contains(provider) ? [provider] : []
        }
    }

    /// 某平台有没有漫游可取：私人漫游、推荐歌曲、每日推荐三者有其一即可。
    /// 平台由插件注册，能力以注册时的 descriptor 为准，不硬编码各平台。
    static func supportsRoaming(_ provider: MusicProvider) -> Bool {
        provider.supports(.personalFM) || provider.supports(.recommendedSongs) || provider.supports(.dailySongs)
    }

    /// 当前是否正在播漫游：正在播、不是私人 FM、队列来源是“无来源”（漫游
    /// 页点播用的 source），且当前这首歌是本轮漫游交给播放器的歌。
    /// 正在播的歌不在浏览列表里时（刷新替换了列表）仍算漫游，自动续播不停。
    var isPlayingRoaming: Bool {
        guard let current = player.currentTrack, player.isPlaying,
              !player.isFMMode, player.source == .none else { return false }
        return roamingSessionTrackIDs.contains(current.id)
    }

    // MARK: - 取一批

    /// 打开漫游页、下拉刷新时取一批，替换浏览列表；正在播的队列不受影响。
    func load(force: Bool = false) async {
        guard !isFetching else { return }
        isFetching = true
        defer { isFetching = false }
        isLoading = tracks.isEmpty
        let (lists, failures) = await fetchLists()
        let merged = Self.mergedTracks(from: lists)
        tracks = merged
        seenIDs = Set(merged.map(\.id))
        providerCounts = lists.map { ($0.provider, $0.tracks.count) }
        failedProviders = failures
        errorMessage = failures.isEmpty ? nil : failures.map { "\($0.provider.name)：\($0.message)" }.joined(separator: "\n")
        isLoading = false
    }

    /// 换一批：重新取一批，排除本台已播过的歌（都没有新歌时用原批顶上，不出空页）；
    /// 正在播漫游时立即从新一批的第一首开始播。
    func loadNextBatch() async {
        guard !isFetching else { return }
        isFetching = true
        defer { isFetching = false }
        let wasPlayingRoaming = isPlayingRoaming
        let (lists, failures) = await fetchLists()
        var fresh = Self.mergedTracks(from: lists).filter { !seenIDs.contains($0.id) }
        if fresh.isEmpty {
            // 每日推荐一天内是同一批，排除已播后可能没有新歌：用原批顶上，不出空页。
            fresh = Self.mergedTracks(from: lists)
        }
        tracks = fresh
        seenIDs = Set(fresh.map(\.id))
        roamingSessionTrackIDs = Set(fresh.map(\.id))
        providerCounts = lists.map { ($0.provider, $0.tracks.count) }
        failedProviders = failures
        errorMessage = failures.isEmpty ? nil : failures.map { "\($0.provider.name)：\($0.message)" }.joined(separator: "\n")
        isLoading = false
        if wasPlayingRoaming { playAll() }
    }

    /// 换台：切到另一个电台并取一批；正在播漫游时立即从新台开始播。
    func selectStation(_ next: RoamingStation) async {
        guard next != station else { return }
        let wasPlayingRoaming = isPlayingRoaming
        station = next
        seenIDs = []
        roamingSessionTrackIDs = []
        await load()
        if wasPlayingRoaming { playAll() }
    }

    /// 换电台内容（私人漫游 / 每日推荐）：按新优先级重取一批；
    /// 正在播漫游时立即从新一批开始播。
    func reloadForContentKindChange() async {
        let wasPlayingRoaming = isPlayingRoaming
        seenIDs = []
        roamingSessionTrackIDs = []
        await load()
        if wasPlayingRoaming { playAll() }
    }

    /// 从当前一批的第一首开始播整批漫游，走已有的播放队列。
    func playAll() {
        guard !tracks.isEmpty else { return }
        roamingSessionTrackIDs = Set(tracks.map(\.id))
        player.play(tracks: tracks, source: .none)
    }

    /// 队列快播完时自动续一批：取新的一批（排除已播过的），追加到“下一首播放”
    /// 与浏览列表末尾，不打断正在播的歌。没有新歌时不追加、不清空已有列表。
    func maybeRefillIfNeeded() async {
        guard !isRefilling, !tracks.isEmpty, isPlayingRoaming else { return }
        // 队列里只剩 3 首以内才续；下一首是用户插进来的歌时不续（那不是漫游）。
        let upcoming = player.upcomingTracks
        guard upcoming.count <= 3 else { return }
        guard upcoming.first == nil || roamingSessionTrackIDs.contains(upcoming.first!.id) else { return }
        isRefilling = true
        defer { isRefilling = false }
        let (lists, failures) = await fetchLists()
        let fresh = Self.mergedTracks(from: lists).filter { !seenIDs.contains($0.id) }
        guard !fresh.isEmpty else { return }
        seenIDs.formUnion(fresh.map(\.id))
        roamingSessionTrackIDs.formUnion(fresh.map(\.id))
        tracks.append(contentsOf: fresh)
        trimListedTracks()
        player.appendToPlayNext(fresh)
        if !failures.isEmpty {
            failedProviders = failures
            errorMessage = failures.map { "\($0.provider.name)：\($0.message)" }.joined(separator: "\n")
        }
    }

    /// 浏览列表太长时裁掉播过的旧歌，只留正在播的歌及它后面的歌。
    private func trimListedTracks() {
        guard tracks.count > Self.maxListedTracks else { return }
        let excess = tracks.count - Self.maxListedTracks
        let currentIndex = player.currentTrack.flatMap { current in tracks.firstIndex(where: { $0.id == current.id }) } ?? 0
        tracks.removeFirst(min(excess, currentIndex))
    }

    // MARK: - 按平台取歌

    /// 各平台并行取一批；慢的平台不拖住其他平台。返回前按用户排好的平台顺序
    /// 排好，任务完成顺序不影响混排结果。
    private func fetchLists() async -> (lists: [(provider: MusicProvider, playlistID: Int, tracks: [Track])],
                                        failures: [(provider: MusicProvider, message: String)]) {
        let providers = roamingProviders()
        unsupportedProviders = providers.filter { !Self.supportsRoaming($0) }
        let fetchable = providers.filter { Self.supportsRoaming($0) }
        var lists: [(provider: MusicProvider, playlistID: Int, tracks: [Track])] = []
        var failures: [(provider: MusicProvider, message: String)] = []
        await withTaskGroup(of: Void.self) { group in
            for provider in fetchable {
                group.addTask { @MainActor in
                    do {
                        let tracks = try await self.fetchBatch(for: provider)
                        lists.append((provider, 0, tracks))
                    } catch {
                        failures.append((provider, error.localizedDescription))
                    }
                }
            }
        }
        let order = providers
        lists.sort { (order.firstIndex(of: $0.provider) ?? Int.max) < (order.firstIndex(of: $1.provider) ?? Int.max) }
        failures.sort { (order.firstIndex(of: $0.provider) ?? Int.max) < (order.firstIndex(of: $1.provider) ?? Int.max) }
        return (lists, failures)
    }

    /// 取某一个平台的一批漫游。按“电台内容”设置排优先级，缺哪个回落到下一个；
    /// 三个接口都没有的平台不会走到这里（`supportsRoaming` 已拦下）。
    /// 直接走 capability，不走 `MusicLibrary.personalFM()`：后者会按
    /// `MusicProviderContext.fmProvider` 把请求拐到正在播私人 FM 的那个平台，
    /// 聚合漫游必须按平台逐个取，不能被拐走。
    private func fetchBatch(for provider: MusicProvider) async throws -> [Track] {
        try await MusicProviderContext.scope(provider) {
            switch settings.roamingContentKind {
            case .roaming:
                if provider.supports(.personalFM) {
                    return try await MusicLibrary.capability((any PlatformPersonalFM).self).personalFM()
                }
                if provider.supports(.recommendedSongs) {
                    return try await MusicLibrary.capability((any PlatformRecommendedSongs).self).recommendedSongs()
                }
                return try await MusicLibrary.dailyRecommendSongs()
            case .recommended:
                if provider.supports(.recommendedSongs) {
                    return try await MusicLibrary.capability((any PlatformRecommendedSongs).self).recommendedSongs()
                }
                if provider.supports(.dailySongs) {
                    return try await MusicLibrary.dailyRecommendSongs()
                }
                if provider.supports(.personalFM) {
                    return try await MusicLibrary.capability((any PlatformPersonalFM).self).personalFM()
                }
                throw MusicProviderError.unsupported
            }
        }
    }

    /// 各平台的歌穿插混排并去重：复用全平台收藏歌单的合并规则——同一首歌
    /// 在多个平台出现时只留一条代表版本，Live / Remix 等版本标签不同的保留。
    private static func mergedTracks(from lists: [(provider: MusicProvider, playlistID: Int, tracks: [Track])]) -> [Track] {
        FusedLikesStore.merge(lists: lists, mode: .interleaved).map(\.track)
    }
}
