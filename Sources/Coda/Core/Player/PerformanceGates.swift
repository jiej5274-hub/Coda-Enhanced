// SPDX-License-Identifier: AGPL-3.0-or-later
// 增强版 性能修复 卡顿/后台CPU：后台与前台视觉工作的统一开关、以及带上限的失败退避。
// 规则集中在这里，各处只调用，不各自发明一套停/恢复条件：
//   - 停：后台、暂停、窗口不可见、低电量、减弱动态 —— 动画、视频、频谱、逐字歌词等一切非必要工作停掉；
//   - 恢复：回到前台、恢复播放、窗口重新可见、低电量关闭 —— 下一次状态变化时恢复，不靠定时轮询。
// 本文件只提供判断与退避计算，不直接持有任何播放器状态。

import Foundation

/// 增强版 性能修复 卡顿/后台CPU：前台视觉工作（动画 / 视频 / 流光背景 / 逐字歌词）能不能跑。
/// 任何一个“停”的条件成立就停；条件消失后调用方在下一次状态变化（播放状态、场景、
/// 窗口可见性变化）时重新求值恢复，不需要额外轮询。
enum VisualWorkGate {
    static func shouldAnimate(playing: Bool, isForeground: Bool, isWindowVisible: Bool,
                              isLowPowerModeEnabled: Bool, reduceMotion: Bool) -> Bool {
        playing && isForeground && isWindowVisible && !isLowPowerModeEnabled && !reduceMotion
    }
}

/// 增强版 性能修复 卡顿/后台CPU：失败重试的指数退避，带上限与最大次数。
/// 替代“失败立刻重试 / 固定间隔无限重试”：第一次 1 秒，之后每次翻倍，
/// 上限 60 秒，超过最大次数返回 nil，调用方就此停手，等用户手动操作或下一次
/// 触发时机（如回到前台、切歌）再重试。`reset()` 在一次成功后调用。
struct ExponentialBackoff {
    let initialDelay: TimeInterval
    let multiplier: Double
    let maximumDelay: TimeInterval
    let maxAttempts: Int

    private var attempts = 0

    init(initialDelay: TimeInterval = 1, multiplier: Double = 2,
         maximumDelay: TimeInterval = 60, maxAttempts: Int = 5) {
        self.initialDelay = initialDelay
        self.multiplier = multiplier
        self.maximumDelay = maximumDelay
        self.maxAttempts = maxAttempts
    }

    /// 下一次重试前要等的秒数；超过最大次数返回 nil（不要再重试）。
    mutating func nextDelay() -> TimeInterval? {
        guard attempts < maxAttempts else { return nil }
        let delay = min(initialDelay * pow(multiplier, Double(attempts)), maximumDelay)
        attempts += 1
        return delay
    }

    mutating func reset() { attempts = 0 }
}
