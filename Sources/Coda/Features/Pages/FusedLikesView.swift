import SwiftUI

/// 增强版 全平台收藏歌单：把已登录全部平台的「我喜欢的音乐」融合成一张完整歌单。
/// 移植 91vrvd/Coda v1.2.1 的公开说明（第 5 项），按 0.1.7 已有代码重新实现，
/// 界面与加载方式复用 `LikedSongsView` 的做法；去重、混排与同步跟随见
/// `FusedLikesStore`。未改 bundle ID、签名、许可证，未内置自定义音源脚本、
/// 第三方插件、预设仓库地址。
struct FusedLikesView: View {
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var settings: SettingsManager
    @ObservedObject private var mode = AggregateMode.shared
    @ObservedObject private var store = FusedLikesStore.shared
    /// Nil 显示全部平台。
    @State private var selection: MusicProvider?
    @State private var filter = ""
    @State private var sort: MusicLibrarySort = .original
    private var trackLayout = MusicLibraryTrackLayout()
    private let player = PlayerService.shared

    private var sources: [(provider: MusicProvider, summary: PlaylistSummary)] {
        store.sources()
    }

    var body: some View {
        let sources = sources
        // 中途被关闭的平台回落到全部平台。
        let provider = selection.flatMap { selected in sources.contains { $0.provider == selected } ? selected : nil }
        // 单平台查看时，用该平台自己的版本作为代表；全部平台时用去重后的代表版本。
        let fused = store.tracks.filter { provider == nil || $0.providers.contains(provider!) }
        let tracks = fused.map { provider.flatMap { $0.versions[$0] } ?? $0.track }
        // 搜索只收窄行；播放仍排整张排序后的歌单。
        let queue = sort.tracks(tracks, matching: "")
        let displayed = sort.tracks(tracks, matching: filter)
        let isLoading = store.isLoading && tracks.isEmpty
        let error = store.errorMessage ?? ""
        let single = provider.flatMap { selected in sources.first { $0.provider == selected } }

        SongCollectionSplitPage {
            if isLoading && provider == nil {
                MusicLibraryHeaderSkeleton(showsSaveButton: false)
            } else {
                MusicLibraryHeader(title: String(localized: "全平台我喜欢"), icon: "heart.fill",
                                   tracks: tracks, subtitle: provider?.name ?? String(localized: "全部平台"),
                                   filter: $filter, sort: $sort,
                                   historySource: $selection, historyProviders: sources.map(\.provider),
                                   historyAll: (String(localized: "全部平台"), "heart.fill",
                                                String(localized: "融合来源"), "fusedSourceMenu")) {
                    if let single {
                        player.play(tracks: queue, source: .playlist(single.summary.id),
                                    context: .playlist(id: single.summary.id, name: single.summary.name))
                    } else {
                        player.play(tracks: queue, source: .none)
                    }
                }
            }
        } content: {
            if sources.isEmpty {
                EmptyStateView(icon: "heart", title: "暂无融合的歌单", subtitle: "登录音乐平台后，可在这里查看各平台「我喜欢」融成的歌单")
                    .frame(minHeight: 300)
            } else if isLoading {
                MusicLibraryLoadingView()
            } else if !error.isEmpty, tracks.isEmpty {
                ErrorStateView(message: error) { Task { await load() } }
            } else if tracks.isEmpty {
                EmptyStateView(icon: "heart", title: "还没有喜欢的歌曲")
                    .frame(minHeight: 300)
            } else if displayed.isEmpty {
                EmptyStateView(icon: "magnifyingglass", title: "没有匹配的歌曲",
                               subtitle: "试试其他歌名、歌手或专辑")
                    .frame(minHeight: 180)
            } else if settings.fusedLikesSortMode == .grouped {
                // 增强版 全平台收藏歌单：按平台分组——每段是该平台自己的版本与原顺序。
                VStack(alignment: .leading, spacing: 8) {
                    // 增强版 全平台收藏歌单：显示方式切换；只重排已缓存的列表，不重新联网。
                    Picker(String(localized: "显示方式"), selection: sortModeBinding) {
                        ForEach(FusedLikesSortMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, Theme.Layout.contentInset)
                    // 增强版 全平台收藏歌单 打开应用自动刷新同步：刚自动刷新过时显示上次时间。
                    if let lastAutoRefreshAt = store.lastAutoRefreshAt {
                        Text("\(String(localized: "上次自动刷新"))：\(lastAutoRefreshAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, Theme.Layout.contentInset)
                    }
                    ForEach(mode.providers, id: \.self) { provider in
                        let group = sort.tracks(fused.compactMap { $0.versions[provider] }, matching: filter)
                        if !group.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(provider.name).font(.headline)
                                    Text(String(localized: "\(group.count) 首")).font(.caption).foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, Theme.Layout.contentInset)
                                MusicTrackPanel(
                                    tracks: group,
                                    source: .none,
                                    context: nil,
                                    playbackQueue: sort.tracks(fused.compactMap { $0.versions[provider] }, matching: ""),
                                    showsLikeButton: true
                                )
                            }
                        }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    // 增强版 全平台收藏歌单：显示方式切换；只重排已缓存的列表，不重新联网。
                    Picker(String(localized: "显示方式"), selection: sortModeBinding) {
                        ForEach(FusedLikesSortMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, Theme.Layout.contentInset)
                    // 增强版 全平台收藏歌单 打开应用自动刷新同步：刚自动刷新过时显示上次时间。
                    if let lastAutoRefreshAt = store.lastAutoRefreshAt {
                        Text("\(String(localized: "上次自动刷新"))：\(lastAutoRefreshAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, Theme.Layout.contentInset)
                    }
                    MusicTrackPanel(
                        tracks: displayed,
                        source: single.map { .playlist($0.summary.id) } ?? .none,
                        context: single.map { .playlist(id: $0.summary.id, name: $0.summary.name) },
                        playbackQueue: queue,
                        showsLikeButton: true
                    )
                }
            }
        }
        .environment(\.trackVersions, provider == nil && sources.count > 1 ? Self.platforms(store.tracks) : [:])
        .loadingCrossfade(isLoading)
        .phoneCoverFlow(title: String(localized: "全平台我喜欢"), tracks: queue, isLoading: isLoading, cover: nil,
                        source: single.map { .playlist($0.summary.id) } ?? .none,
                        context: single.map { .playlist(id: $0.summary.id, name: $0.summary.name) })
        .musicLibraryArtworkBackground(tracks.first?.album.picUrl)
        .musicLibraryNavigationTitle(String(localized: "全平台我喜欢"), enabled: trackLayout.usesPanel)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .panelRefresh(key: "fusedLikes:\(account.sessionRevision):\(account.libraryRevision):\(settings.fusedLikesSortMode.rawValue):"
                        + sources.map { "\($0.provider.rawValue):\($0.summary.id)" }.joined(separator: ",")) { force in
            await load(force: force)
        }
        .safeAreaInset(edge: .top) {
            PanelRefreshFailure(message: tracks.isEmpty || error.isEmpty ? nil : error) { Task { await load() } }
        }
    }

    /// 显示方式切换：改设置的同时直接重排已缓存的列表，不重新联网。
    /// 在设置页里改显示方式时，融合歌单页的 `panelRefresh` key 里带了
    /// `fusedLikesSortMode`，回来看时也会按新方式重新合并。
    private var sortModeBinding: Binding<FusedLikesSortMode> {
        Binding(
            get: { settings.fusedLikesSortMode },
            set: { settings.fusedLikesSortMode = $0; store.applySortMode() }
        )
    }

    private func load(force: Bool = false) async {
        // 先让各平台的歌单列表本身刷新（切号、刷新后各平台原歌单的变化由此带进来），
        // 再加载被勾选的歌单并合并；红心变化由 `FusedLikesStore` 跟随同步。
        await AggregateMode.shared.refresh(force: force)
        await account.refreshLibrary(force: force)
        await store.refresh(force: force)
    }

    /// 标出融合后每首歌在哪些平台出现过（行内红心与来源标记用）。
    private static func platforms(_ tracks: [FusedTrack]) -> [Int: [AggregateSearch.Hit<Track>]] {
        Dictionary(tracks.map { fused in
            (fused.track.id, fused.versions.map { AggregateSearch.Hit(provider: $0.key, item: $0.value) })
        }, uniquingKeysWith: { first, _ in first })
    }
}

/// 增强版 全平台收藏歌单：设置页。可自由勾选任意平台的任意歌单融入融合歌单；
/// 默认只融入各平台「我喜欢的音乐」，勾选状态持久保存。
struct FusedLikesSettingsView: View {
    @EnvironmentObject private var settings: SettingsManager
    @EnvironmentObject private var account: AccountStore
    @ObservedObject private var mode = AggregateMode.shared
    @Environment(\.openDestination) private var openDestination

    var body: some View {
        Form {
            Section {
                Picker(String(localized: "显示方式"), selection: $settings.fusedLikesSortMode) {
                    ForEach(FusedLikesSortMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                Button {
                    openDestination(.fusedLikes)
                } label: {
                    // 增强版 入口按钮UI优化：与设置根页入口行同一套样式——彩色图标底
                    // + 标题 + 当前查看方式的小字说明 + 右侧箭头；整行可点（contentShape），
                    // 跳转目标与原来一致。
                    HStack(spacing: 12) {
                        EnhancedEntryIcon(systemImage: "heart.fill")
                        VStack(alignment: .leading, spacing: 2) {
                            Text("打开全平台我喜欢")
                            Text(String(localized: "按\(settings.fusedLikesSortMode.displayName)查看，整张播放"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
            } footer: {
                Text(settings.fusedLikesSortMode.detail)
            }

            // 增强版 全平台收藏歌单 打开应用自动刷新同步：默认关闭，开启后
            // 打开应用或回到前台时在后台自动刷新一次融合歌单并同步红心。
            Section {
                Toggle(String(localized: "打开应用时自动刷新同步"), isOn: $settings.fusedLikesAutoRefreshOnLaunch)
            } footer: {
                Text(String(localized: "开启后，打开应用或回到前台时在后台自动刷新一次融合歌单并同步红心；10 分钟内只刷一次，低数据模式或无网络时跳过，不弹窗"))
            }

            if mode.providers.isEmpty {
                Section {
                    Text(String(localized: "登录音乐平台后，可在这里选择融入融合歌单的歌单"))
                        .foregroundStyle(.secondary)
                }
            }
            ForEach(mode.providers, id: \.self) { provider in
                Section(provider.name) {
                    ForEach(mode.playlists(of: provider)) { playlist in
                        Toggle(isOn: Binding(
                            get: { settings.isFusedLikesPlaylistIncluded(provider: provider, playlist: playlist) },
                            set: { settings.setFusedLikesPlaylistIncluded($0, provider: provider, playlist: playlist) }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(playlist.name)
                                if playlist.isLikedSongsList {
                                    Text(String(localized: "我喜欢的音乐，默认融入"))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } footer: {
                    Text(String(localized: "默认只融入各平台的「我喜欢的音乐」；勾选其他歌单后也会融进来，取消勾选后移出"))
                }
            }

            Section {
                Button(String(localized: "刷新歌单列表")) {
                    Task {
                        await AggregateMode.shared.refresh(force: true)
                        await account.refreshLibrary(force: true)
                    }
                }
            } footer: {
                Text(String(localized: "歌单列表来自各平台资料库；刚创建或导入的歌单可点这里刷新"))
            }
        }
        .navigationTitle(String(localized: "全平台收藏歌单"))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}
