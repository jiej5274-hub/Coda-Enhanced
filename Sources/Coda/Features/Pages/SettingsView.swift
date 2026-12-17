import SwiftUI

/// A second-level settings page. Pushed as `Destination.settings(_:)` on every
/// platform: the main column's stack on Mac and iPad, the sheet's own on iPhone.
enum SettingsPage: Hashable {
    /// Theme and device behavior on iOS; theme and desktop lyrics on Mac.
    case general
    #if os(macOS)
    case shortcuts
    #endif
    case autoMix
    case customSources
    case plugins
    case storage
    case sync
    case runLog
    case about
    case licenses
    /// 增强版 全平台收藏歌单：勾选融入融合歌单的歌单、切换显示方式。
    case fusedLikes
    /// 增强版 专业音效 / 均衡器：38 套预设 + 10 段 EQ + 自定义预设。
    case audioEffects
    /// 增强版 自定义功能栏：播放页「···」菜单里显示哪些增强功能、按什么顺序。
    case customToolbar
    /// 增强版 聚合漫游：选电台内容、勾选参与聚合的平台。
    case roaming
}

/// The settings root: account management in place, everything else one level down.
struct SettingsView: View {
    @StateObject private var accountsPresentation = MusicAccountsPresentation()
    #if os(iOS)
    /// Edit mode for the Form, read by the account cards.
    @State private var editMode: EditMode = .inactive
    #endif

    var body: some View {
        // The login sheet hangs off this plain container, not the Form: a sheet on
        // the Form is rebuilt when iOS snapshots the app on the way to the
        // background, which reset a QR login the user was scanning elsewhere.
        VStack(spacing: 0) {
            settingsForm
                .accessibilityIdentifier("settingsForm")
        }
        .modifier(MusicAccountsPresenter(presentation: accountsPresentation))
    }

    private var settingsForm: some View {
        SettingsPageForm {
            MusicAccountsSection(presentation: accountsPresentation)

            // 增强版 设置页重构：根页按“播放 / 音乐库与收藏 / 通用 / 内容与音源 /
            // 数据与同步 / 更多”分组，常用项（播放、收藏）在前，少用项（运行日志、
            // 关于）在后。每个入口仍是原来的 SettingsPage 路由与标题，一个没少、
            // 没改名；各子页仍在点开时才创建（navigationDestination 按需加载），
            // 根页本身不做网络请求、不算重型数据。
            // 增强版 设置页重构：聚合漫游入口已落地，在“音乐库与收藏”组与
            // 全平台收藏歌单同组，不另开新组、不要在通用页里再放一份。
            Section("播放") {
                AutoMixSettingsLink()
                AudioEffectsSettingsLink()
                CustomToolbarSettingsLink()
            }

            Section("音乐库与收藏") {
                FusedLikesSettingsLink()
                // 增强版 聚合漫游：入口已落地——与全平台收藏歌单同组，不另开新组。
                RoamingSettingsLink()
            } footer: {
                Text("把各平台的「我喜欢」融成一张歌单，可勾选任意平台任意歌单融入，切换穿插混排、按平台分组或按原顺序")
            }

            Section {
                #if os(macOS)
                SettingsPageLink(page: .general, title: "外观", systemImage: "paintbrush")
                SettingsPageLink(page: .shortcuts, title: "快捷键", systemImage: "keyboard")
                #else
                SettingsPageLink(page: .general, title: "通用", systemImage: "gearshape")
                #endif
            } header: {
                #if os(macOS)
                Text("外观")
                #else
                Text("通用")
                #endif
            }

            Section("内容与音源") {
                SettingsPageLink(page: .customSources, title: "自定义源管理", systemImage: "waveform.badge.plus")
                PluginsSettingsLink()
            }

            Section("数据与同步") {
                SettingsPageLink(page: .storage, title: "存储空间", systemImage: "internaldrive")
                SyncSettingsLink()
            }

            Section("更多") {
                SettingsPageLink(page: .runLog, title: "运行日志", systemImage: "list.bullet.rectangle")
                SettingsPageLink(page: .about, title: "关于", systemImage: "info.circle")
            }
        }
        #if os(iOS)
        .environment(\.editMode, $editMode)
        #endif
        // Leaving settings ends any reordering.
        .onDisappear { SettingsReordering.shared.target = nil }
    }
}

/// The page behind `Destination.settings(_:)`.
struct SettingsPageView: View {
    let page: SettingsPage

    var body: some View {
        switch page {
        case .general: GeneralSettingsPage()
        #if os(macOS)
        case .shortcuts: ShortcutSettingsView()
        #endif
        case .autoMix: AutoMixSettingsPage()
        case .customSources: CustomSourcesSettingsPage()
        case .plugins: PluginsView()
        case .storage: StorageSettingsPage()
        case .sync: SyncSettingsPage()
        case .runLog: RunLogView()
        case .about: AboutSettingsPage()
        case .licenses: OpenSourceLicensesView()
        case .fusedLikes: FusedLikesSettingsView()
        case .audioEffects: AudioEffectsSettingsView()
        case .customToolbar: CustomToolbarSettingsView()
        case .roaming: RoamingSettingsView()
        }
    }
}

// MARK: - Root rows

/// A root row that opens a settings page, with an optional state on the trailing side.
struct SettingsPageLink<Status: View>: View {
    let page: SettingsPage
    let title: LocalizedStringKey
    let systemImage: String
    @ViewBuilder var status: Status

    var body: some View {
        NavigationLink(value: Destination.settings(page)) {
            HStack {
                Label(title, systemImage: systemImage)
                Spacer()
                status.foregroundStyle(.secondary)
            }
        }
        .pageFormNavigationRow()
    }
}

extension SettingsPageLink where Status == EmptyView {
    init(page: SettingsPage, title: LocalizedStringKey, systemImage: String) {
        self.init(page: page, title: title, systemImage: systemImage) { EmptyView() }
    }
}

/// 增强版 入口按钮UI优化：新增功能入口统一的图标底。参考 v1.1.1 新增功能
/// 入口的做法——彩色图标 + 标题 + 一行小字说明 + 右侧状态文字，状态一眼
/// 可见（v1.1.1 公开描述：播放器底栏新增「专业音效 / EQ」入口并支持功能栏
/// 自定义排序，播放页更多菜单与设置页同步接入；菜单里标注当前值，如“标注
/// 当前默认音质”）。只用于增强版新增的入口行，原有入口行不动；颜色沿用
/// 0.1.7 的 Theme.accent，不另起一套视觉风格。
struct EnhancedEntryIcon: View {
    let systemImage: String
    /// 设置根页入口行 28pt，开关行与功能栏设置页 24pt。
    var side: CGFloat = 28

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: side * 0.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: side, height: side)
            .background(Theme.accent, in: RoundedRectangle(cornerRadius: side * 0.25))
            .accessibilityHidden(true)
    }
}

/// 增强版 入口按钮UI优化：新增功能在设置根页的入口行统一样式——彩色图标底
/// + 标题 + 一行小字说明 + 右侧状态文字（状态一眼可见），点开仍是原来的
/// SettingsPage 路由。只用于增强版新增的四行入口（专业音效、自定义功能栏、
/// 全平台收藏歌单、聚合漫游），原有入口行仍用 `SettingsPageLink`。
private struct EnhancedSettingsPageLink<Status: View>: View {
    let page: SettingsPage
    let title: LocalizedStringKey
    let systemImage: String
    let subtitle: LocalizedStringKey
    @ViewBuilder var status: Status

    var body: some View {
        NavigationLink(value: Destination.settings(page)) {
            HStack(spacing: 12) {
                EnhancedEntryIcon(systemImage: systemImage)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                status
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .pageFormNavigationRow()
    }
}

extension EnhancedSettingsPageLink where Status == EmptyView {
    init(page: SettingsPage, title: LocalizedStringKey, systemImage: String, subtitle: LocalizedStringKey) {
        self.init(page: page, title: title, systemImage: systemImage, subtitle: subtitle) { EmptyView() }
    }
}

private struct AutoMixSettingsLink: View {
    @EnvironmentObject private var settings: SettingsManager

    var body: some View {
        SettingsPageLink(page: .autoMix, title: "AutoMix", systemImage: "point.topleft.down.to.point.bottomright.curvepath") {
            Text(settings.automixEnabled ? "已开启" : "已关闭")
        }
    }
}

/// 增强版 专业音效 / 均衡器：设置根页的“专业音效”入口，状态行显示当前预设或“已关闭”。
/// 增强版 入口按钮UI优化：改用统一入口行样式——彩色图标底 + 小字说明“38 套预设 · 10 段均衡器”。
private struct AudioEffectsSettingsLink: View {
    @ObservedObject private var effects = AudioEffectsStore.shared

    var body: some View {
        EnhancedSettingsPageLink(page: .audioEffects, title: "专业音效", systemImage: "waveform",
                                 subtitle: "38 套预设 · 10 段均衡器") {
            Text(effects.statusText)
        }
    }
}

/// 增强版 自定义功能栏：设置根页的“自定义功能栏”入口，状态行显示已显示的项数。
/// 增强版 入口按钮UI优化：改用统一入口行样式——彩色图标底 + 小字说明。
private struct CustomToolbarSettingsLink: View {
    @EnvironmentObject private var settings: SettingsManager

    var body: some View {
        EnhancedSettingsPageLink(page: .customToolbar, title: "自定义功能栏", systemImage: "slider.horizontal.3",
                                 subtitle: "播放页「···」菜单的增强功能") {
            Text("已显示 \(settings.customToolbarItems.filter(\.isAvailable).count) 项")
        }
    }
}

/// 增强版 入口按钮UI优化：设置根页的“全平台收藏歌单”入口，状态行显示当前查看方式
/// （穿插混排 / 按平台分组 / 按原顺序），小字说明融合来源。路由与原来一致。
private struct FusedLikesSettingsLink: View {
    @EnvironmentObject private var settings: SettingsManager

    var body: some View {
        EnhancedSettingsPageLink(page: .fusedLikes, title: "全平台收藏歌单", systemImage: "heart.fill",
                                 subtitle: "各平台「我喜欢」融成一张歌单") {
            Text(settings.fusedLikesSortMode.displayName)
        }
    }
}

/// 增强版 入口按钮UI优化：设置根页的“聚合漫游”入口，状态行显示当前电台
/// （全部平台或某个平台名），小字说明聚合收听。路由与原来一致。
private struct RoamingSettingsLink: View {
    @EnvironmentObject private var settings: SettingsManager
    @ObservedObject private var roamingStore = AggregatedRoamingStore.shared

    var body: some View {
        EnhancedSettingsPageLink(page: .roaming, title: "聚合漫游", systemImage: "radio",
                                 subtitle: "各平台漫游电台聚合收听") {
            Text(roamingStore.station.displayName)
        }
    }
}

/// Flags a sync problem, or plugins waiting for approval, that only the page itself can resolve.
private struct SyncSettingsLink: View {
    @ObservedObject private var sync = SyncService.shared
    @ObservedObject private var plugins = PluginManager.shared

    var body: some View {
        SettingsPageLink(page: .sync, title: "iCloud 同步", systemImage: "icloud") {
            if sync.errorMessage != nil || (sync.connected && !plugins.pluginsAwaitingApproval.isEmpty) {
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("需要处理")
            }
            Text(sync.enabled ? "已开启" : "已关闭")
        }
    }
}

// MARK: - Pages

/// The grouped form shared by the settings root and its pages.
private struct SettingsPageForm<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        Form {
            Group { content }
                .pageFormRows()
        }
        .pageFormStyle()
        .nativeTabBarScrolling()
    }
}

/// Names a page above its first section on Mac, where the window hides the
/// navigation title; iOS already shows it in the navigation bar.
struct SettingsPageHeader: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        #if os(macOS)
        Text(title)
        #endif
    }
}

private extension View {
    func settingsPageTitle(_ title: LocalizedStringKey) -> some View {
        navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
    }
}

private struct GeneralSettingsPage: View {
    @EnvironmentObject private var settings: SettingsManager

    var body: some View {
        #if os(macOS)
        SettingsPageForm {
            // 增强版 设置页重构：通用/外观页按“外观 / 歌词 / 动态封面 / 耳机”分
            // 区，每区是一个只收自己 Binding 的小视图，改一个开关只重绘本区，
            // 不再让整个通用页因任一开关变化全量重绘。标题、说明文字、存储键、
            // 默认值全部沿用原样；“全平台收藏歌单”入口已移到根页“音乐库与收藏”
            // 组，通用页不再重复放一份。
            GeneralAppearanceSection(
                appearance: $settings.appearance,
                showDesktopLyrics: $settings.showDesktopLyrics,
                desktopLyricsCentered: $settings.desktopLyricsCentered
            )
            GeneralLyricsSection(
                showMiniPlayerLyrics: $settings.showMiniPlayerLyrics,
                neverAutoFullscreenLyrics: $settings.neverAutoFullscreenLyrics
            )
            GeneralMotionCoverSection(
                motionCoverEnabled: $settings.motionCoverEnabled,
                motionCoverBreathingFallback: $settings.motionCoverBreathingFallback,
                lockScreenFullMotionCover: nil
            )
            GeneralHeadphoneSection(headphoneAutoPauseResume: $settings.headphoneAutoPauseResume)
        }
        .settingsPageTitle("外观")
        #else
        SettingsPageForm {
            // 增强版 设置页重构：与 Mac 分支一样按区拆分，每区只收自己的 Binding，
            // 改一个开关只重绘本区。标题、说明文字、存储键、默认值全部沿用原样；
            // “全平台收藏歌单”入口已移到根页“音乐库与收藏”组，通用页不再重复
            // 放一份；“实验性功能”改名“动态封面”，内容不变。
            GeneralAppearanceSection(
                appearance: $settings.appearance,
                showDesktopLyrics: nil,
                desktopLyricsCentered: nil
            )
            GeneralPlaybackDeviceSection(
                keepNowPlayingAwake: $settings.keepNowPlayingAwake,
                mixWithOtherApps: $settings.mixWithOtherApps,
                shakeToRotate: UIDevice.current.userInterfaceIdiom == .phone ? $settings.shakeToRotate : nil
            )
            GeneralLyricsSection(
                showMiniPlayerLyrics: $settings.showMiniPlayerLyrics,
                neverAutoFullscreenLyrics: $settings.neverAutoFullscreenLyrics
            )
            GeneralHeadphoneSection(headphoneAutoPauseResume: $settings.headphoneAutoPauseResume)
            GeneralBottomBarSection(bottomBarStyle: $settings.bottomBarStyle)
            // 增强版 动态封面多区 / 锁屏全屏：iPad 播放页同样支持动态封面（原版只限 iPhone）。
            if UIDevice.current.userInterfaceIdiom == .phone || UIDevice.current.userInterfaceIdiom == .pad {
                GeneralMotionCoverSection(
                    motionCoverEnabled: $settings.motionCoverEnabled,
                    motionCoverBreathingFallback: $settings.motionCoverBreathingFallback,
                    lockScreenFullMotionCover: $settings.lockScreenFullMotionCover
                )
            }
        }
        .settingsPageTitle("通用")
        #endif
    }

}

// MARK: - 增强版 设置页重构：通用/外观页的分区视图
//
// 每个分区只收自己那几项的 Binding，不直接观察整个 SettingsManager：
// 改一个开关时 SwiftUI 只重绘本区，不再让整个通用页因任一开关变化全量
// 重绘。所有标题、说明文字、存储键与默认值都沿用原样，一个没改。

/// 带一行小字说明的开关（iOS 通用页用）；Mac 用系统默认 Toggle。
#if os(iOS)
private struct SettingsDetailToggle: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let isOn: Binding<Bool>
    /// 增强版 入口按钮UI优化：新增功能开关行左上角的图标，与设置根页入口行
    /// 同一套彩色图标底；原有开关行不传，样子不变。
    var systemImage: String? = nil

    /// 沿用原来 `GeneralSettingsPage.toggle("标题", detail:…, isOn:…)` 的调用形式。
    init(_ title: LocalizedStringKey, detail: LocalizedStringKey, isOn: Binding<Bool>,
         systemImage: String? = nil) {
        self.title = title
        self.detail = detail
        self.isOn = isOn
        self.systemImage = systemImage
    }

    var body: some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 10) {
                if let systemImage {
                    EnhancedEntryIcon(systemImage: systemImage, side: 24)
                }
                VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                    Text(title)
                    Text(detail)
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityLabel(title)
        .accessibilityHint(detail)
    }
}
#endif

/// 主题（两端都有）；Mac 另含桌面歌词两项，iOS 没有桌面歌词。
private struct GeneralAppearanceSection: View {
    let appearance: Binding<AppAppearance>
    /// Mac 才有；iOS 传 nil。
    let showDesktopLyrics: Binding<Bool>?
    /// Mac 才有；iOS 传 nil。
    let desktopLyricsCentered: Binding<Bool>?

    var body: some View {
        #if os(macOS)
        Section("外观") {
            Picker("主题", selection: appearance) {
                ForEach(AppAppearance.allCases) { appearance in
                    Text(appearance.displayName).tag(appearance)
                }
            }
            if let showDesktopLyrics {
                Toggle("桌面歌词", isOn: showDesktopLyrics)
                if showDesktopLyrics.wrappedValue, let desktopLyricsCentered {
                    Toggle("桌面歌词水平居中", isOn: desktopLyricsCentered)
                }
            }
        } footer: {
            Text("在屏幕上悬浮显示当前歌词，可拖动调整位置")
        }
        #else
        Section {
            Picker("主题", selection: appearance) {
                ForEach(AppAppearance.allCases) { appearance in
                    Text(appearance.displayName).tag(appearance)
                }
            }
        }
        #endif
    }
}

/// iOS 设备行为：播放页常亮、与其他应用同时播放、摇一摇切换横竖屏（仅 iPhone）。
#if os(iOS)
private struct GeneralPlaybackDeviceSection: View {
    let keepNowPlayingAwake: Binding<Bool>
    let mixWithOtherApps: Binding<Bool>
    /// 仅 iPhone 才有；iPad 传 nil。
    let shakeToRotate: Binding<Bool>?

    var body: some View {
        Section {
            SettingsDetailToggle("播放页常亮", detail: "停留在播放页时屏幕不会自动锁定", isOn: keepNowPlayingAwake)
            SettingsDetailToggle("允许与其他应用同时播放", detail: "锁屏、控制中心与车载将不显示播放的歌曲", isOn: mixWithOtherApps)
            if let shakeToRotate {
                SettingsDetailToggle("摇一摇切换横竖屏", detail: "开启系统竖排方向锁定时也可切换", isOn: shakeToRotate)
            }
        }
    }
}
#endif

/// 歌词：底栏歌词（增强版 #22，默认关闭）、歌词永不自动全屏（增强版 #20，默认关闭）。
private struct GeneralLyricsSection: View {
    let showMiniPlayerLyrics: Binding<Bool>
    let neverAutoFullscreenLyrics: Binding<Bool>

    var body: some View {
        #if os(macOS)
        Section("歌词") {
            // 增强版 入口按钮UI优化：开关行加图标，与 iOS 分支同一套图标，开关行为不变。
            Toggle(isOn: showMiniPlayerLyrics) {
                Label("底栏歌词", systemImage: "quote.bubble")
            }
            Toggle(isOn: neverAutoFullscreenLyrics) {
                Label("歌词永不自动全屏", systemImage: "rectangle.expand.vertical")
            }
        } footer: {
            Text("底栏歌词开启后底栏显示当前歌词行，歌词永不自动全屏开启后歌词页上滑也不自动隐藏控制栏")
        }
        #else
        Section {
            SettingsDetailToggle("底栏歌词", detail: "底栏显示当前播放歌曲的实时歌词行，没有歌词时显示歌手与专辑", isOn: showMiniPlayerLyrics, systemImage: "quote.bubble")
            SettingsDetailToggle("歌词永不自动全屏", detail: "歌词页上滑与闲置时也不自动隐藏上一首/下一首控制栏，点按歌词空白处仍可手动切换", isOn: neverAutoFullscreenLyrics, systemImage: "rectangle.expand.vertical")
        } header: {
            Text("歌词")
        }
        #endif
    }
}

/// 耳机：摘下耳机暂停，戴上自动续播（增强版 v4，默认开启）。
private struct GeneralHeadphoneSection: View {
    let headphoneAutoPauseResume: Binding<Bool>

    var body: some View {
        #if os(macOS)
        Section("耳机") {
            // 增强版 入口按钮UI优化：开关行加图标，与 iOS 分支同一套图标，开关行为不变。
            Toggle(isOn: headphoneAutoPauseResume) {
                Label("摘下耳机暂停，戴上自动续播", systemImage: "headphones")
            }
        } footer: {
            Text("拔下或断开耳机自动暂停，15 分钟内重新戴上或回连自动续播；手动暂停或别的 App 正在出声时不自动续播")
        }
        #else
        Section {
            SettingsDetailToggle("摘下耳机暂停，戴上自动续播", detail: "摘下或断开耳机自动暂停，15 分钟内重新戴上或回连自动续播；手动暂停或别的 App 正在出声时不自动续播", isOn: headphoneAutoPauseResume, systemImage: "headphones")
        } header: {
            Text("耳机")
        }
        #endif
    }
}

/// 底部导航三选一（增强版 v2，iOS 才有，默认标准底栏）。
#if os(iOS)
private struct GeneralBottomBarSection: View {
    let bottomBarStyle: Binding<BottomBarStyle>

    var body: some View {
        Section {
            Picker("底部导航", selection: bottomBarStyle) {
                ForEach(BottomBarStyle.allCases) { style in
                    Text(style.displayName).tag(style)
                }
            }
            .pickerStyle(.segmented)
        } header: {
            Text("底部导航")
        } footer: {
            Text(bottomBarStyle.wrappedValue.detail)
        }
    }
}
#endif

/// 动态封面（增强版 v6）：总开关默认关闭，轻呼吸兜底默认开启；
/// 锁屏全屏动态封面只在 iOS 有（Mac 传 nil），默认关闭。
/// 原 iOS 分区名“实验性功能”改为“动态封面”，内容与开关不变。
private struct GeneralMotionCoverSection: View {
    let motionCoverEnabled: Binding<Bool>
    let motionCoverBreathingFallback: Binding<Bool>
    /// iOS 才有；Mac 传 nil。
    let lockScreenFullMotionCover: Binding<Bool>?

    var body: some View {
        #if os(macOS)
        Section("动态封面") {
            // 增强版 入口按钮UI优化：开关行加图标，与 iOS 分支同一套图标，开关行为不变。
            Toggle(isOn: motionCoverEnabled) {
                Label("动态封面", systemImage: "film")
            }
            Toggle(isOn: motionCoverBreathingFallback) {
                Label("无视频时轻呼吸动效", systemImage: "wind")
            }
        } footer: {
            Text("动态封面开启后在播放页大画布显示 Apple Music 动态视频封面，按 cn → hk → us 逐区匹配，匹配不到时用轻呼吸动效兜底")
        }
        #else
        Section {
            SettingsDetailToggle("动态封面", detail: "用歌名、歌手与专辑名在 Apple Music 网页按 cn → hk → us 逐区匹配动态封面，在播放页大封面中全屏显示", isOn: motionCoverEnabled, systemImage: "film")
            if let lockScreenFullMotionCover {
                SettingsDetailToggle("锁屏全屏动态封面", detail: "iOS 26+ 锁屏用动态封面的画面全屏显示，暂停/切歌时跟随更新；26 以下仍用静态封面", isOn: lockScreenFullMotionCover, systemImage: "lock")
            }
            SettingsDetailToggle("无视频时轻呼吸动效", detail: "没有官方动态视频时用封面取色做缓慢缩放与明暗呼吸，省电模式、后台或暂停时降频或暂停", isOn: motionCoverBreathingFallback, systemImage: "wind")
        } header: {
            Text("动态封面")
        } footer: {
            Text("每张专辑的视频约 10 MB，仅下载一次，低数据模式下不下载。匹配不到时显示静态封面并用轻呼吸动效兜底。")
        }
        #endif
    }
}

private struct AutoMixSettingsPage: View {
    var body: some View {
        SettingsPageForm { AutoMixSettingsSection() }
            .settingsPageTitle("AutoMix")
    }
}

private struct CustomSourcesSettingsPage: View {
    @StateObject private var presentation = CustomSourcesPresentation()
    @StateObject private var fileImporter = FilePicker()

    var body: some View {
        // Alerts hang off the container, not the Form, so they survive List updates.
        VStack(spacing: 0) {
            SettingsPageForm { CustomSourcesSection(presentation: presentation) }
                .filePickerHost(fileImporter)
        }
        .modifier(CustomSourcesPresenter(presentation: presentation))
        .settingsPageTitle("自定义源管理")
    }
}

private struct StorageSettingsPage: View {
    @StateObject private var model = StorageSpaceModel()
    @State private var pendingDeletion: StorageItem?
    @State private var automaticLimitMB: Int?
    @Environment(\.openDestination) private var openDestination

    var body: some View {
        SettingsPageForm {
            // On iPhone the sheet's openDestination closes settings first.
            StorageSpaceSections(model: model, pendingDeletion: $pendingDeletion,
                                 automaticLimitMB: automaticLimitMB) {
                openDestination(.downloaded)
            }
        }
        .storageSpaceHost(model: model, pendingDeletion: $pendingDeletion, automaticLimitMB: $automaticLimitMB)
        .settingsPageTitle("存储空间")
    }
}

private struct SyncSettingsPage: View {
    @StateObject private var fileImporter = FilePicker()

    var body: some View {
        SettingsPageForm { SyncSettingsSection() }
            .filePickerHost(fileImporter)
            .settingsPageTitle("iCloud 同步")
    }
}

private struct AboutSettingsPage: View {
    @State private var showsDisclaimer = false

    var body: some View {
        SettingsPageForm { AboutSections(showsDisclaimer: $showsDisclaimer) }
            .sheet(isPresented: $showsDisclaimer) { DisclaimerView() }
            .settingsPageTitle("关于")
    }
}
