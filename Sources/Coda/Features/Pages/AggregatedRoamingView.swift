import SwiftUI

/// 增强版 聚合漫游：把已登录各平台的漫游电台聚合到一个入口。
/// 移植 91vrvd/Coda v1.2.0 的公开说明（第 22 项）——“推荐页新增跨平台多源
/// 「聚合漫游」；新增多平台自由组合的「聚合漫游」电台”——按 0.1.7 已有代码
/// 重新实现，未整段照抄 91vrvd 的源码。界面与加载方式复用 `DailySongsView`
/// 的做法（`SongCollectionSplitPage` + `PlaylistHeader` + `MusicTrackPanel`）；
/// 播放、切歌、喜欢、收藏走已有的播放队列与现有逻辑。未改 bundle ID、签名、
/// 许可证，未内置自定义音源脚本、第三方插件、预设仓库地址。
struct AggregatedRoamingView: View {
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var settings: SettingsManager
    @ObservedObject private var mode = AggregateMode.shared
    @ObservedObject private var store = AggregatedRoamingStore.shared
    @State private var filter = ""
    @State private var sort: MusicLibrarySort = .original
    @State private var searchFocused = false
    private var trackLayout = MusicLibraryTrackLayout()

    var body: some View {
        let tracks = store.tracks
        let displayed = sort.tracks(tracks, matching: filter)
        let queue = sort.tracks(tracks, matching: "")
        let isLoading = store.isLoading && tracks.isEmpty
        let error = store.errorMessage ?? ""

        SongCollectionSplitPage {
            if isLoading {
                MusicLibraryHeaderSkeleton(showsSaveButton: false)
            } else {
                roamingHeader(displayed: displayed)
            }
        } content: {
            if mode.providers.isEmpty {
                EmptyStateView(icon: "radio", title: "暂无可漫游的平台", subtitle: "登录音乐平台后，可在这里收听各平台聚合的漫游电台")
                    .frame(minHeight: 300)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    stationPicker
                    contentKindPicker
                    providerStatus
                    if isLoading {
                        MusicLibraryLoadingView()
                    } else if !error.isEmpty, tracks.isEmpty {
                        ErrorStateView(message: error) { Task { await store.load() } }
                    } else if tracks.isEmpty {
                        EmptyStateView(icon: "radio", title: emptyTitle, subtitle: emptySubtitle)
                            .frame(minHeight: 300)
                    } else {
                        MusicTrackPanel(
                            tracks: displayed,
                            source: .none,
                            context: nil,
                            playbackQueue: queue,
                            showsLikeButton: true
                        )
                        Button(String(localized: "换一批")) {
                            Task { await store.loadNextBatch() }
                        }
                        .buttonStyle(.bordered)
                        .padding(.horizontal, Theme.Layout.contentInset)
                        .padding(.top, Theme.Spacing.small)
                    }
                }
            }
        }
        .loadingCrossfade(isLoading)
        .phoneCoverFlow(title: String(localized: "聚合漫游"), tracks: tracks, isLoading: isLoading, cover: nil,
                        source: .none, context: nil)
        .modifier(DetailArtworkBackground(artworkURL: tracks.first?.album.picUrl))
        .musicLibraryNavigationTitle(String(localized: "聚合漫游"), enabled: trackLayout.usesPanel)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        #endif
        .panelRefresh(key: "roaming:\(store.station.rawValue):\(settings.roamingContentKind.rawValue):"
                        + "\(account.sessionRevision):\(account.libraryRevision)") { force in
            await store.load(force: force)
        }
        .safeAreaInset(edge: .top) {
            PanelRefreshFailure(message: tracks.isEmpty || error.isEmpty ? nil : error) { Task { await store.load() } }
        }
    }

    // MARK: - 空列表时的说明

    /// 没歌时按原因给不同的说明：未勾选、平台不支持、还是单纯没取到。
    private var emptyTitle: String {
        if case .provider(let provider) = store.station, !settings.isRoamingProviderIncluded(provider) {
            return String(localized: "该平台未参与聚合漫游")
        }
        if !store.unsupportedProviders.isEmpty {
            return String(localized: "这个电台暂不支持漫游")
        }
        return String(localized: "这个电台暂无歌曲")
    }

    private var emptySubtitle: String {
        if case .provider(let provider) = store.station, !settings.isRoamingProviderIncluded(provider) {
            return String(localized: "在设置 → 聚合漫游里勾选\(provider.name)参与聚合后即可收听")
        }
        if !store.unsupportedProviders.isEmpty {
            return String(localized: "该平台没有漫游或推荐接口，换个电台试试")
        }
        return String(localized: "换个电台或点“换一批”试试")
    }

    // MARK: - 顶栏

    private func roamingHeader(displayed: [Track]) -> some View {
        PlaylistHeader(
            artworkURL: store.tracks.first?.album.picUrl,
            title: String(localized: "聚合漫游"),
            subtitle: store.station.displayName,
            avatarURL: nil,
            metadataText: [store.tracks.isEmpty ? nil : String(localized: "\(store.tracks.count) 首歌曲"),
                           store.roamingProviders().map(\.name).joined(separator: " · ")]
                .compactMap { $0 }.joined(separator: " · "),
            filter: $filter, searchFocused: $searchFocused,
            searchPlaceholder: String(localized: "在漫游中搜索")
        ) {
            PlaylistPrimaryActions(
                isSaved: false, canSave: false, canPlay: !displayed.isEmpty,
                isSaving: false, onToggleSaved: {},
                onPlayAll: { store.playAll() },
                showsSaveButton: false
            ) {
                Menu {
                    Button(String(localized: "换一批")) { Task { await store.loadNextBatch() } }
                    Button(String(localized: "刷新")) { Task { await store.load(force: true) } }
                } label: { PlaylistMoreLabel() }
                .accessibilityLabel("更多操作")
                .accessibilityIdentifier("roamingMoreActions")
            }
        }
    }

    // MARK: - 换台与电台内容

    /// 增强版 聚合漫游：换台——全部平台混合，或只听某一个平台。
    /// 正在播漫游时切台立即从新台开始播（见 `AggregatedRoamingStore.selectStation`）。
    private var stationPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                stationChip(.all)
                ForEach(mode.providers.filter { settings.isRoamingProviderIncluded($0) }, id: \.self) { provider in
                    stationChip(.provider(provider))
                }
            }
            .padding(.horizontal, Theme.Layout.contentInset)
        }
    }

    private func stationChip(_ station: RoamingStation) -> some View {
        let selected = store.station == station
        return Button {
            Task { await store.selectStation(station) }
        } label: {
            Text(station.displayName)
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(selected ? Theme.accent : .primary.opacity(0.06), in: Capsule())
                .foregroundStyle(selected ? .white : .primary)
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// 增强版 聚合漫游：电台内容——私人漫游优先，或每日推荐优先。
    /// 换内容源时按新优先级重取一批；正在播漫游时立即从新一批开始播。
    private var contentKindPicker: some View {
        Picker(String(localized: "电台内容"), selection: contentKindBinding) {
            ForEach(RoamingContentKind.allCases) { kind in
                Text(kind.displayName).tag(kind)
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, Theme.Layout.contentInset)
    }

    private var contentKindBinding: Binding<RoamingContentKind> {
        Binding(
            get: { settings.roamingContentKind },
            set: {
                settings.roamingContentKind = $0
                Task { await store.reloadForContentKindChange() }
            }
        )
    }

    /// 各平台本批的歌数与不支持漫游的平台说明；失败的平台见页顶提示。
    @ViewBuilder
    private var providerStatus: some View {
        let counts = store.providerCounts.map { "\($0.provider.name) \($0.count) 首" }
        let unsupported = store.unsupportedProviders.map { "\($0.name)暂不支持漫游" }
        let lines = counts + unsupported
        if !lines.isEmpty {
            Text(lines.joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, Theme.Layout.contentInset)
        }
    }
}

/// 增强版 聚合漫游：设置页。选电台内容、勾选参与聚合的平台；默认全部已登录平台参与。
struct RoamingSettingsView: View {
    @EnvironmentObject private var settings: SettingsManager
    @ObservedObject private var mode = AggregateMode.shared
    @Environment(\.openDestination) private var openDestination
    // 增强版 入口按钮UI优化：“打开聚合漫游”行要显示当前电台名。
    @ObservedObject private var roamingStore = AggregatedRoamingStore.shared

    var body: some View {
        Form {
            Section {
                Picker(String(localized: "电台内容"), selection: $settings.roamingContentKind) {
                    ForEach(RoamingContentKind.allCases) { kind in
                        Text(kind.displayName).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
                Button {
                    openDestination(.roaming)
                } label: {
                    // 增强版 入口按钮UI优化：与设置根页入口行同一套样式——彩色图标底
                    // + 标题 + 当前电台的小字说明 + 右侧箭头；整行可点（contentShape），
                    // 跳转目标与原来一致。
                    HStack(spacing: 12) {
                        EnhancedEntryIcon(systemImage: "radio")
                        VStack(alignment: .leading, spacing: 2) {
                            Text("打开聚合漫游")
                            Text(String(localized: "当前电台：\(roamingStore.station.displayName)"))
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
                Text(settings.roamingContentKind.detail)
            }

            if mode.providers.isEmpty {
                Section {
                    Text(String(localized: "登录音乐平台后，可在这里选择参与聚合漫游的平台"))
                        .foregroundStyle(.secondary)
                }
            }
            ForEach(mode.providers, id: \.self) { provider in
                Section(provider.name) {
                    Toggle(isOn: Binding(
                        get: { settings.isRoamingProviderIncluded(provider) },
                        set: { settings.setRoamingProviderIncluded($0, provider: provider) }
                    )) {
                        Text(String(localized: "参与聚合漫游"))
                    }
                    .disabled(!AggregatedRoamingStore.supportsRoaming(provider))
                    if !AggregatedRoamingStore.supportsRoaming(provider) {
                        Text(String(localized: "该平台没有漫游或推荐接口，暂不支持聚合漫游"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } footer: {
                    Text(String(localized: "默认全部已登录平台都参与聚合；取消勾选后该平台的漫游不再混进来，换台列表里也不再出现它"))
                }
            }
        }
        .navigationTitle(String(localized: "聚合漫游"))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}
