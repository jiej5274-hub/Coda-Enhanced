// SPDX-License-Identifier: AGPL-3.0-or-later
// 增强版 专业音效 / 均衡器：挂在 AudioPlayer 链路上的 DSP 节点。
// 链路顺序（与 AutoMix 的 3 段 EQ 串联，不冲突）：
//   rateNode → AutoMix 3 段 EQ → 本处理器 10 段 EQ → 混响 → 声场延迟 → mainMixerNode
// 关闭音效时节点不挂接，原声直通，零额外 CPU；暂停时引擎不渲染，DSP 不跑。
@preconcurrency import AVFoundation

@MainActor
final class AudioEffectsProcessor {
    /// 10 段 EQ 的中心频率（Hz），与 `AudioEffectsEQ.frequencies` 一一对应。
    private static let frequencies: [Double] = [31, 62, 125, 250, 500, 1_000, 2_000, 4_000, 8_000, 16_000]

    private var equalizer: AVAudioUnitEQ?
    private var reverb: AVAudioUnitReverb?
    private var delay: AVAudioUnitDelay?
    private(set) var isAttached = false
    /// 增强版 性能修复 卡顿/后台CPU：上一次已载入的混响出厂预设。
    /// `loadFactoryPreset` 会重新配置混响单元，逐段拖动 EQ 滑杆时 apply()
    /// 每 tick 都调一次——预设没变就不应重复载入。`nil` 表示未载入或已摘除。
    private var loadedReverbPreset: AVAudioUnitReverbPreset?
    private var reverbPresetLoaded = false

    /// 按当前设置把节点挂到 player 上（只在音效开启时调用）。
    /// 新 player 每次建好都会调一次，所以切歌、换音源、换音质时预设不掉。
    func attach(to player: AudioPlayer, snapshot: AudioEffectsSnapshot) {
        if isAttached { apply(snapshot: snapshot); return }
        let equalizer = AVAudioUnitEQ(numberOfBands: AudioEffectsEQ.bandCount)
        for (index, band) in equalizer.bands.enumerated() {
            // 首段低架、末段高架，中间参量——与常规 10 段 EQ 的做法一致。
            band.filterType = index == 0 ? .lowShelf : (index == AudioEffectsEQ.bandCount - 1 ? .highShelf : .parametric)
            band.frequency = Float(Self.frequencies[index])
            band.bandwidth = 1.0
            band.gain = 0
            band.bypass = false
        }
        let reverb = AVAudioUnitReverb()
        reverb.bypass = true
        let delay = AVAudioUnitDelay()
        delay.delayTime = 0
        delay.feedback = 0
        delay.lowPassCutoff = 8_000
        delay.wetDryMix = 0
        delay.bypass = true
        self.equalizer = equalizer
        self.reverb = reverb
        self.delay = delay
        player.attach(nodes: [equalizer, reverb, delay])
        isAttached = true
        apply(snapshot: snapshot)
    }

    /// 把节点从 player 上摘掉，恢复原声直通。
    /// 播放中调用会由 `AudioPlayer.detach` 重接链路（rate → AutoMix EQ → mixer），
    /// 切换瞬间可能有极短静默，属预期行为。
    func detach(from player: AudioPlayer?) {
        guard isAttached else { return }
        if let player {
            if let equalizer { player.detach(node: equalizer) }
            if let reverb { player.detach(node: reverb) }
            if let delay { player.detach(node: delay) }
        }
        equalizer = nil
        reverb = nil
        delay = nil
        isAttached = false
        // 增强版 性能修复 卡顿/后台CPU：节点已摘除，下次挂接的是新单元，
        // 混响预设缓存随之失效，apply() 会重新载入一次。
        loadedReverbPreset = nil
        reverbPresetLoaded = false
    }

    /// player 被丢弃时调用（Deck.clear）：节点随旧 player 一起释放，
    /// 这里只清引用，不再对已释放的 player 做 detach。
    func resetForNewPlayer() {
        equalizer = nil
        reverb = nil
        delay = nil
        isAttached = false
        // 增强版 性能修复 卡顿/后台CPU：同 detach，预设缓存随旧节点失效。
        loadedReverbPreset = nil
        reverbPresetLoaded = false
    }

    /// 把一份快照写到已挂接的节点上；未挂接时不做任何事。
    func apply(snapshot: AudioEffectsSnapshot) {
        guard let equalizer else { return }
        let gains = snapshot.gains
        for (index, band) in equalizer.bands.enumerated() {
            band.gain = gains.indices.contains(index) ? gains[index] : 0
        }
        // 增强版 专业音效 / 均衡器：防爆音动态保护。
        // 不单独挂 AUPeakLimiter：91vrvd 说明里提到的底层问题正是双重限幅叠加
        // 会让音质发干发扁，所以这里不做第二层限幅、额外前级增益归零；
        // 只在 EQ 总体抬升超过 +3 dB 时，用 EQ 自身的 globalGain 做等量补偿，
        // 保证输出不削波，关音效时 globalGain 回到 0。
        let maxGain = gains.max() ?? 0
        equalizer.globalGain = -max(0, maxGain - 3)

        if let reverb {
            if snapshot.reverb == .none || snapshot.reverbMix <= 0 {
                reverb.bypass = true
                reverb.wetDryMix = 0
            } else {
                // 增强版 性能修复 卡顿/后台CPU：出厂预设只在变化时载入一次。
                // 之前每次 apply()（含逐段拖动 EQ 的每一 tick）都调
                // loadFactoryPreset，等于每 tick 重新配置一次混响单元；
                // 混响量（wetDryMix）仍每 tick 更新，拖动依然实时跟手。
                if let factoryPreset = snapshot.reverb.factoryPreset {
                    if !reverbPresetLoaded || loadedReverbPreset != factoryPreset {
                        reverb.loadFactoryPreset(factoryPreset)
                        loadedReverbPreset = factoryPreset
                        reverbPresetLoaded = true
                    }
                }
                reverb.wetDryMix = snapshot.reverbMix * 100
                reverb.bypass = false
            }
        }

        if let delay {
            if snapshot.spatialWidth <= 0.01 {
                delay.bypass = true
                delay.wetDryMix = 0
                delay.delayTime = 0
            } else {
                // 声场加宽：左右声道加少量延迟差 + 混响，结像拉开。
                // 8D 的“旋转”感是近似实现（静态延迟 + 混响），不是真头部追踪旋转声场，
                // 见 ENHANCED-v7-audio-effects.md 的已知限制。
                delay.delayTime = 0.008 + 0.012 * TimeInterval(snapshot.spatialWidth)
                delay.feedback = 0
                delay.wetDryMix = snapshot.spatialWidth * 50
                delay.bypass = false
            }
        }
    }
}
