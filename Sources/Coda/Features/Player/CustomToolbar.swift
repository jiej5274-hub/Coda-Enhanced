// SPDX-License-Identifier: AGPL-3.0-or-later
// 增强版 自定义功能栏：播放页「···」更多菜单里的“增强功能”分组。
// 形式取自 91vrvd/Coda v1.1.1 的自定义功能栏思路（一组可勾选、可排序的
// 快捷入口），按 0.1.7 已有代码重新实现，未整段照抄大段第三方代码。
// 栏里只放已增加到 0.1.7 的功能（清点见 ENHANCED-v8-custom-toolbar.md），
// 不放变调/变速、K 歌、Folia、本机音频扫描、自定义音源测速这些未增加的功能。
import SwiftUI

/// 增强版 自定义功能栏：一项快捷入口。
enum CustomToolbarItem: String, CaseIterable, Identifiable, Codable {
    /// 打开“专业音效”设置页（v7：38 套预设 + 10 段 EQ）。
    case audioEffects
    /// 打开“全平台我喜欢”融合歌单（v5）。
    case fusedLikes
    /// 打开聚合漫游电台（v9）。
    case aggregatedRoaming
    /// 开关动态封面（v6）。
    case motionCover
    /// 开关锁屏全屏动态封面（v6，仅 iOS）。
    case lockScreenFullMotionCover
    /// 开关无视频时轻呼吸动效兜底（v6）。
    case breathingFallback
    /// 循环切换底部导航样式：标准 → Apple Music → Safari（v2，仅 iOS）。
    case bottomBarStyle
    /// 开关底栏歌词（v1 #22）。
    case miniPlayerLyrics
    /// 开关歌词永不自动全屏（v1 #20）。
    case neverAutoFullscreenLyrics
    /// 开关耳机摘戴自动续播（v4）。
    case headphoneAutoPauseResume
    /// 开关打开应用自动刷新同步（v5 新增设定）。
    case fusedLikesAutoRefresh

    var id: String { rawValue }

    var title: String {
        switch self {
        case .audioEffects: return String(localized: "专业音效")
        case .fusedLikes: return String(localized: "全平台我喜欢")
        case .aggregatedRoaming: return String(localized: "聚合漫游")
        case .motionCover: return String(localized: "动态封面")
        case .lockScreenFullMotionCover: return String(localized: "锁屏全屏动态封面")
        case .breathingFallback: return String(localized: "无视频时轻呼吸动效")
        case .bottomBarStyle: return String(localized: "底部导航")
        case .miniPlayerLyrics: return String(localized: "底栏歌词")
        case .neverAutoFullscreenLyrics: return String(localized: "歌词永不自动全屏")
        case .headphoneAutoPauseResume: return String(localized: "耳机摘戴自动续播")
        case .fusedLikesAutoRefresh: return String(localized: "打开应用自动刷新同步")
        }
    }

    var systemImage: String {
        switch self {
        case .audioEffects: return "waveform"
        case .fusedLikes: return "heart.fill"
        case .aggregatedRoaming: return "radio"
        case .motionCover: return "film"
        case .lockScreenFullMotionCover: return "lock"
        case .breathingFallback: return "wind"
        case .bottomBarStyle: return "menubar.rectangle"
        case .miniPlayerLyrics: return "quote.bubble"
        case .neverAutoFullscreenLyrics: return "rectangle.expand.vertical"
        case .headphoneAutoPauseResume: return "headphones"
        case .fusedLikesAutoRefresh: return "arrow.triangle.2.circlepath"
        }
    }

    var detail: String {
        switch self {
        case .audioEffects: return String(localized: "打开专业音效页：38 套预设与 10 段均衡器")
        case .fusedLikes: return String(localized: "打开全平台我喜欢融合歌单")
        case .aggregatedRoaming: return String(localized: "打开聚合漫游电台")
        case .motionCover: return String(localized: "开关动态封面，播放页大封面显示动态视频")
        case .lockScreenFullMotionCover: return String(localized: "iOS 26+ 锁屏用动态封面的画面全屏显示")
        case .breathingFallback: return String(localized: "没有官方动态视频时用封面做轻呼吸动效兜底")
        case .bottomBarStyle: return String(localized: "循环切换底部导航：标准、Apple Music、Safari")
        case .miniPlayerLyrics: return String(localized: "底栏显示当前播放歌曲的实时歌词行")
        case .neverAutoFullscreenLyrics: return String(localized: "歌词页上滑与闲置时也不自动隐藏控制栏")
        case .headphoneAutoPauseResume: return String(localized: "摘下耳机暂停，15 分钟内戴上自动续播")
        case .fusedLikesAutoRefresh: return String(localized: "打开应用或回到前台时自动刷新一次融合歌单")
        }
    }

    /// 本平台是否可用：锁屏全屏与底部导航三选一是 iOS 专属设置，Mac 上不显示。
    var isAvailable: Bool {
        switch self {
        case .lockScreenFullMotionCover, .bottomBarStyle:
            #if os(iOS)
            return true
            #else
            return false
            #endif
        default:
            return true
        }
    }

    static var availableCases: [CustomToolbarItem] { allCases.filter(\.isAvailable) }

    /// 默认显示的精简子集：专业音效、全平台我喜欢、动态封面。
    static let defaultItems: [CustomToolbarItem] = [.audioEffects, .fusedLikes, .motionCover]

    enum Kind {
        /// 点开对应页面。
        case page
        /// 直接开关对应设置，与设置页共用同一份状态。
        case toggle
        /// 点按循环切换一个多档设置。
        case cycle
    }

    var kind: Kind {
        switch self {
        case .audioEffects, .fusedLikes, .aggregatedRoaming: return .page
        case .bottomBarStyle: return .cycle
        default: return .toggle
        }
    }

    /// 页面类入口的目的地。
    /// 增强版 聚合漫游：v9 落地后接线——返回聚合漫游页，菜单里按用户排好的
    /// 顺序显示（默认不显示，在“自定义功能栏”设置页勾选后出现）。
    func destination() -> Destination? {
        switch self {
        case .audioEffects: return .settings(.audioEffects)
        case .fusedLikes: return .fusedLikes
        case .aggregatedRoaming: return .roaming
        default: return nil
        }
    }

    /// 菜单里的行标题。页面类入口附带当前状态，一眼可见（参考 v1.1.1 的做法：
    /// 菜单里标注当前值，如“标注当前默认音质”）——专业音效附带当前预设或
    /// “已关闭”，全平台我喜欢附带当前查看方式，聚合漫游附带当前电台。
    /// 增强版 入口按钮UI优化：原来只有专业音效带状态，现三项页面类入口都带状态。
    func menuTitle(audioEffectsStatus: String, fusedLikesSortMode: String, roamingStation: String) -> String {
        switch self {
        case .audioEffects: return "\(title)（\(audioEffectsStatus)）"
        case .fusedLikes: return "\(title)（\(fusedLikesSortMode)）"
        case .aggregatedRoaming: return "\(title)（\(roamingStation)）"
        default: return title
        }
    }
}

/// 增强版 自定义功能栏：底部导航三选一的循环切换（标准 → Apple Music → Safari）。
extension BottomBarStyle {
    func next() -> BottomBarStyle {
        let all = BottomBarStyle.allCases
        guard let index = all.firstIndex(of: self) else { return .standard }
        return all[(index + 1) % all.count]
    }
}

/// 增强版 自定义功能栏：设置页。勾选显示/隐藏、上移/下移排序、恢复默认。
/// 与各功能原有设置共用同一份状态，不另起一套开关。
struct CustomToolbarSettingsView: View {
    @EnvironmentObject private var settings: SettingsManager

    /// 已显示的在前（按用户排好的顺序），未显示的在后（按默认顺序）。
    private var orderedItems: [CustomToolbarItem] {
        let visible = settings.customToolbarItems.filter(\.isAvailable)
        let hidden = CustomToolbarItem.availableCases.filter { !visible.contains($0) }
        return visible + hidden
    }

    var body: some View {
        Form {
            Section {
                ForEach(orderedItems) { item in
                    HStack {
                        Toggle(isOn: Binding(
                            get: { settings.isCustomToolbarItemVisible(item) },
                            set: { settings.setCustomToolbarItemVisible(item, visible: $0) }
                        )) {
                            HStack(spacing: 10) {
                                // 增强版 入口按钮UI优化：与设置根页入口行同一套彩色图标底。
                                EnhancedEntryIcon(systemImage: item.systemImage, side: 24)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                    Text(item.detail)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        Spacer()
                        moveButtons(for: item)
                    }
                }
            } header: {
                Text("播放页「···」菜单里的增强功能")
            } footer: {
                Text("勾选即显示在播放页「···」菜单的增强功能分组里，取消即隐藏；已显示的项用右侧上下按钮调整顺序。改动立即生效，重启后仍在。")
            }

            Section {
                Button("恢复默认") {
                    settings.resetCustomToolbarItems()
                }
            } footer: {
                Text("默认只显示专业音效、全平台我喜欢、动态封面三项。")
            }
        }
        .navigationTitle("自定义功能栏")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    @ViewBuilder
    private func moveButtons(for item: CustomToolbarItem) -> some View {
        let visible = settings.customToolbarItems.filter(\.isAvailable)
        if let index = visible.firstIndex(of: item) {
            HStack(spacing: 2) {
                Button {
                    move(item, by: -1)
                } label: {
                    Image(systemName: "chevron.up")
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .disabled(index == 0)
                .accessibilityLabel("上移\(item.title)")
                Button {
                    move(item, by: 1)
                } label: {
                    Image(systemName: "chevron.down")
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .disabled(index == visible.count - 1)
                .accessibilityLabel("下移\(item.title)")
            }
            .buttonStyle(.plain)
        }
    }

    private func move(_ item: CustomToolbarItem, by offset: Int) {
        var items = settings.customToolbarItems
        guard let index = items.firstIndex(of: item) else { return }
        let target = index + offset
        guard items.indices.contains(target) else { return }
        items.swapAt(index, target)
        settings.customToolbarItems = items
    }
}
