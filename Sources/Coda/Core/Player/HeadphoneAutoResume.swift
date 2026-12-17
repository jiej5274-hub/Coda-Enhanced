import Foundation
#if os(iOS)
import AVFoundation
#endif

/// 增强版 耳机摘戴自动续播：摘下或断开耳机自动暂停，15 分钟内重新戴上或回连自动恢复播放。
///
/// 设计要点（对照 91vrvd v1.1.1 的公开说明与 Apple 的路由变化文档重写，
/// 未照抄其源码）：
/// - 暂停只在“耳机真的离开了”时记下续播窗口；耳机之间切换（AirPods 换有线耳机）
///   不暂停、不记窗口。
/// - 续播只在耳机回连那一刻触发一次；窗口过期、用户手动暂停/播放、来电等系统
///   中断开始，都会取消窗口，之后不会再突然续播。
/// - 别的 App 正在出声时不续播，且这次回连机会视为已消耗，避免之后抢声。
/// - 不做车载驾驶模式：本监测器只判断耳机，从不触发驾驶模式。
///
/// 已知限制：iOS 没有公开的 AirPods 入耳检测 API，单只取下通常只切单声道、
/// 路由不变，因此监测不到；只有双耳都取下（路由离开耳机）才触发。Mac 的
/// 3.5mm 耳机孔靠 CoreAudio 内置设备的 dataSource（'hdpn'）识别，USB 耳机
/// 与蓝牙设备无法与同类音箱区分，按“耳机类设备”一并处理，见下方注释。
@MainActor
final class HeadphoneAutoResumeMonitor {
    /// 续播窗口：91vrvd 公开说明为 15 分钟。
    static let resumeWindow: TimeInterval = 15 * 60

    /// 续播窗口的截止时间；nil 表示没有待续播的暂停。
    private var pendingResumeDeadline: Date?

    var hasPendingResume: Bool {
        guard let deadline = pendingResumeDeadline else { return false }
        if deadline <= Date() {
            pendingResumeDeadline = nil
            return false
        }
        return true
    }

    /// 因摘下/断开耳机而暂停时记下窗口。调用方随后执行真正的暂停。
    func recordAutoPause() {
        guard SettingsManager.shared.headphoneAutoPauseResume else { return }
        pendingResumeDeadline = Date().addingTimeInterval(Self.resumeWindow)
        PlaybackDiagnostics.note("headphone auto-pause: resume window 15 min")
    }

    /// 用户手动暂停/播放、开始新播放、睡眠定时或系统中断开始时取消窗口。
    func cancelPendingResume() {
        pendingResumeDeadline = nil
    }

    /// 耳机回连时消耗窗口：有效返回 true，无效（未开启、过期、无待续播）返回 false。
    /// 调用方在返回 true 后再检查“是否正在播放”“别的 App 是否在出声”等条件。
    func consumePendingResumeIfValid() -> Bool {
        guard SettingsManager.shared.headphoneAutoPauseResume, hasPendingResume else {
            pendingResumeDeadline = nil
            return false
        }
        pendingResumeDeadline = nil
        return true
    }

    // MARK: - iOS / iPadOS

#if os(iOS)
    /// 路由变化的结果。`.none` 表示与耳机无关，调用方保留原有行为
    /// （如旧设备丢失时暂停）；`.headphoneSwitch` 表示耳机之间切换，什么都不做。
    enum RouteChangeOutcome {
        case none
        case autoPaused
        case resumeRequested
        case headphoneSwitch
    }

    /// 耳机类输出端口：有线耳机、蓝牙 A2DP/LE/HFP、带麦耳机、USB 音频。
    /// 注意：蓝牙音箱同样走 A2DP，这里无法与蓝牙耳机区分——断开蓝牙音箱也会
    /// 按耳机处理（暂停并可在 15 分钟内回连续播），行为上与耳机一致。
    static func routeContainsHeadphones(_ route: AVAudioSessionRouteDescription) -> Bool {
        route.outputs.contains {
            switch $0.portType {
            case .headphones, .bluetoothA2DP, .bluetoothLE, .bluetoothHFP, .headsetMic, .usbAudio:
                return true
            default:
                return false
            }
        }
    }

    /// 根据路由变化通知判断耳机摘戴。调用方按返回结果暂停或尝试续播。
    func handleRouteChange(
        reason: AVAudioSession.RouteChangeReason,
        previousRoute: AVAudioSessionRouteDescription?,
        currentRoute: AVAudioSessionRouteDescription,
        wasPlaying: Bool
    ) -> RouteChangeOutcome {
        guard SettingsManager.shared.headphoneAutoPauseResume else { return .none }
        switch reason {
        case .oldDeviceUnavailable:
            // 只有“之前在耳机上、现在不在耳机上”才算摘下/断开。
            guard wasPlaying,
                  let previousRoute,
                  Self.routeContainsHeadphones(previousRoute),
                  !Self.routeContainsHeadphones(currentRoute)
            else { return .none }
            recordAutoPause()
            return .autoPaused
        case .newDeviceAvailable:
            guard Self.routeContainsHeadphones(currentRoute), hasPendingResume else { return .none }
            return .resumeRequested
        case .categoryChange:
            // 类别变化也可能来自别的 App 抢会话、来电结束等，与耳机回连无关，
            // 不能作为续播触发条件，否则会在用户没戴耳机时突然续播。
            return .none
        default:
            return .none
        }
    }
#endif

    // MARK: - macOS

#if os(macOS)
    /// Mac 输出设备变化的结果，与 iOS 的 `RouteChangeOutcome` 对应。
    enum OutputDeviceChangeOutcome {
        case none
        case autoPaused
        case resumeRequested
        case headphoneSwitch
    }

    /// 耳机类设备：内置耳机孔（dataSource 'hdpn'）、蓝牙、USB 音频。
    /// 蓝牙/USB 同样无法与同类音箱区分，按耳机类一并处理；HDMI/DP、
    /// AirPlay、虚拟/聚合设备不算耳机。
    static func isHeadphoneLike(_ kind: AudioOutputKind?) -> Bool {
        switch kind {
        case .builtInHeadphones, .bluetooth, .usb:
            return true
        default:
            return false
        }
    }

    /// 根据默认输出设备的种类变化判断耳机拔插。
    func handleOutputDeviceChange(
        previousKind: AudioOutputKind?,
        currentKind: AudioOutputKind?,
        wasPlaying: Bool
    ) -> OutputDeviceChangeOutcome {
        guard SettingsManager.shared.headphoneAutoPauseResume else { return .none }
        let wasHeadphones = Self.isHeadphoneLike(previousKind)
        let isHeadphones = Self.isHeadphoneLike(currentKind)
        if wasHeadphones, !isHeadphones {
            guard wasPlaying else { return .none }
            recordAutoPause()
            return .autoPaused
        }
        if !wasHeadphones, isHeadphones {
            guard hasPendingResume else { return .none }
            return .resumeRequested
        }
        if wasHeadphones, isHeadphones {
            // 耳机之间切换（蓝牙换有线等）：不暂停、不续播。
            return .headphoneSwitch
        }
        return .none
    }
#endif
}
