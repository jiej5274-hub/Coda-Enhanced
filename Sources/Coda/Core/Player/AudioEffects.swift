// SPDX-License-Identifier: AGPL-3.0-or-later
// 增强版 专业音效 / 均衡器：38 套内置预设 + 10 段 EQ 的数据表与持久化设置。
// 全部是本地 DSP 参数，零联网；预设只是一组数字（10 段增益 + 混响 + 声场宽度），
// 不含任何音频文件、音源脚本或第三方插件。
import AVFoundation
import Combine
import Foundation

/// 增强版 专业音效 / 均衡器：10 段 EQ 的中心频率（Hz）。
/// 与 `AVAudioUnitEQ` 的 10 条 parametric/lowShelf/highShelf 频带一一对应。
enum AudioEffectsEQ {
    static let frequencies: [Double] = [31, 62, 125, 250, 500, 1_000, 2_000, 4_000, 8_000, 16_000]
    static let bandCount = 10
    /// 单段增益的可调范围（dB）。
    static let gainRange: ClosedRange<Float> = -12...12

    static func label(for index: Int) -> String {
        guard frequencies.indices.contains(index) else { return "" }
        let frequency = frequencies[index]
        if frequency >= 1_000 {
            let value = frequency / 1_000
            return value.truncatingRemainder(dividingBy: 1) == 0
                ? "\(Int(value)) kHz" : String(format: "%.1f kHz", value)
        }
        return "\(Int(frequency)) Hz"
    }
}

/// 增强版 专业音效 / 均衡器：混响类型，对应 `AVAudioUnitReverb` 的出厂预设。
enum AudioEffectsReverb: String, Codable, CaseIterable {
    case none
    case smallRoom
    case mediumRoom
    case mediumHall
    case largeHall
    case cathedral

    var displayName: String {
        switch self {
        case .none: return "无混响"
        case .smallRoom: return "小房间"
        case .mediumRoom: return "中房间"
        case .mediumHall: return "中音乐厅"
        case .largeHall: return "大音乐厅"
        case .cathedral: return "教堂"
        }
    }

    var factoryPreset: AVAudioUnitReverbPreset? {
        switch self {
        case .none: return nil
        case .smallRoom: return .smallRoom
        case .mediumRoom: return .mediumRoom
        case .mediumHall: return .mediumHall
        case .largeHall: return .largeHall
        case .cathedral: return .cathedral
        }
    }
}

/// 增强版 专业音效 / 均衡器：预设分组。
enum AudioEffectsCategory: String, Codable, CaseIterable {
    case calibration
    case vocal
    case bass
    case spatial
    case scene
    case genre
    case custom

    var displayName: String {
        switch self {
        case .calibration: return "原声与校准"
        case .vocal: return "人声"
        case .bass: return "重低音"
        case .spatial: return "空间声场"
        case .scene: return "场景"
        case .genre: return "风格"
        case .custom: return "我的预设"
        }
    }
}

/// 增强版 专业音效 / 均衡器：一套音效预设。
/// `gains` 是 10 段 EQ 的增益（dB，顺序对应 `AudioEffectsEQ.frequencies`）；
/// `reverbMix` 0...1，`spatialWidth` 0...1。
struct AudioEffectsPreset: Identifiable, Codable, Equatable {
    let id: String
    let name: String
    let detail: String
    let category: AudioEffectsCategory
    let gains: [Float]
    let reverb: AudioEffectsReverb
    let reverbMix: Float
    let spatialWidth: Float

    init(id: String, name: String, detail: String, category: AudioEffectsCategory,
         gains: [Float], reverb: AudioEffectsReverb = .none, reverbMix: Float = 0,
         spatialWidth: Float = 0) {
        self.id = id
        self.name = name
        self.detail = detail
        self.category = category
        // 长度不足 10 段时补 0，超长时截断，保证与频带一一对应。
        var padded = gains
        while padded.count < AudioEffectsEQ.bandCount { padded.append(0) }
        self.gains = Array(padded.prefix(AudioEffectsEQ.bandCount))
        self.reverb = reverb
        self.reverbMix = min(max(reverbMix, 0), 1)
        self.spatialWidth = min(max(spatialWidth, 0), 1)
    }
}

/// 增强版 专业音效 / 均衡器：推到 DSP 链路的一份快照（与持久化设置解耦，
/// Deck 每次新建 player 时都按这份快照重新接线，切歌、换音源、换音质不掉预设）。
struct AudioEffectsSnapshot: Equatable {
    let gains: [Float]
    let reverb: AudioEffectsReverb
    let reverbMix: Float
    let spatialWidth: Float

    static let flat = AudioEffectsSnapshot(gains: [Float](repeating: 0, count: AudioEffectsEQ.bandCount),
                                           reverb: .none, reverbMix: 0, spatialWidth: 0)
}

/// 增强版 专业音效 / 均衡器：38 套内置预设的数据表。
/// 增益均为常规 EQ 曲线经验值（dB），不是任何厂商的私有调音数据；
/// 哈曼 2019、苹果母带等只是按公开目标曲线方向做的近似（低频抬升 + 高频抬升），
/// 真机听感以各设备实测为准，见 ENHANCED-v7-audio-effects.md。
enum AudioEffectsPresets {
    static let allBuiltIn: [AudioEffectsPreset] = [
        // MARK: 原声与校准（6 套）
        AudioEffectsPreset(id: "flat", name: "原声直通", detail: "不做任何均衡与混响，关闭音效时的等效曲线", category: .calibration,
                           gains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
        AudioEffectsPreset(id: "apple-master", name: "苹果母带 Hi-Fi", detail: "母带级平直微调，轻抬两端，保留原声动态", category: .calibration,
                           gains: [0, 0, 0.5, 0.5, 0, 0, 0, 0.5, 1, 1], spatialWidth: 0.1),
        AudioEffectsPreset(id: "harman-2019", name: "哈曼 2019", detail: "按哈曼目标曲线方向：低频抬升、高频抬升，中频略收", category: .calibration,
                           gains: [2, 3, 2, 1, 0, -0.5, 0, 1, 2, 2.5]),
        AudioEffectsPreset(id: "iphone", name: "iPhone 校准", detail: "iPhone 扬声器/耳机校准：收超低频，补中高频清晰度", category: .calibration,
                           gains: [-1, -1, 0, 1, 1, 1.5, 2, 2, 1, 0]),
        AudioEffectsPreset(id: "macbook", name: "MacBook 校准", detail: "MacBook 扬声器校准：轻补低频与空气感", category: .calibration,
                           gains: [0, 1, 1, 0.5, 0, 0, 0.5, 1, 1.5, 1], spatialWidth: 0.2),
        AudioEffectsPreset(id: "airpods", name: "AirPods 校准", detail: "AirPods 校准：轻抬低频与高频延伸，声场略宽", category: .calibration,
                           gains: [1, 1.5, 1, 0, 0, 0, 0.5, 1, 1.5, 2], spatialWidth: 0.3),
        // MARK: 人声（5 套）
        AudioEffectsPreset(id: "vocal-boost", name: "人声增强", detail: "突出 500 Hz–4 kHz 人声频段", category: .vocal,
                           gains: [-1, 0, 0, 1, 2, 3, 2.5, 1, 0, -1]),
        AudioEffectsPreset(id: "vocal-clear", name: "清晰人声", detail: "人声更靠前、齿音更清晰，适合流行与播客", category: .vocal,
                           gains: [-2, -1, 0, 1, 2, 3, 3, 2, 1, 0]),
        AudioEffectsPreset(id: "vocal-podcast", name: "播客人声", detail: "压低频轰鸣，突出说话声的中频", category: .vocal,
                           gains: [-2, -1, 0, 2, 3, 3, 2, 1, 0, -1]),
        AudioEffectsPreset(id: "vocal-female", name: "甜美女声", detail: "轻抬 2–4 kHz，女声更甜润", category: .vocal,
                           gains: [0, 0, 0, 1, 1.5, 2, 3, 2, 1, 0]),
        AudioEffectsPreset(id: "vocal-male", name: "浑厚男声", detail: "补 62–250 Hz 男声厚度，收高频毛刺", category: .vocal,
                           gains: [1, 2, 1.5, 1, 1, 0.5, 0, -0.5, -1, -1]),
        // MARK: 重低音（5 套）
        AudioEffectsPreset(id: "bass", name: "重低音", detail: "31–125 Hz 明显抬升，鼓点更沉", category: .bass,
                           gains: [5, 5, 4, 2, 0, -1, -1, -1, 0, 0]),
        AudioEffectsPreset(id: "bass-extra", name: "超重低音", detail: "比“重低音”再沉一档，小音量下也够劲", category: .bass,
                           gains: [6, 6, 5, 3, 1, 0, -1, -1, 0, 0]),
        AudioEffectsPreset(id: "bass-edm", name: "电子低音", detail: "电子乐：低频 + 高频空气感一起抬", category: .bass,
                           gains: [4, 5, 3, 1, 0, 0, 1, 2, 2, 1]),
        AudioEffectsPreset(id: "bass-hiphop", name: "嘻哈低音", detail: "嘻哈：低频结实，人声不糊", category: .bass,
                           gains: [5, 4, 3, 1, 0, 0, 1, 1, 2, 1]),
        AudioEffectsPreset(id: "bass-dance", name: "舞曲低音", detail: "舞曲：低频与高频亮度兼顾", category: .bass,
                           gains: [4, 4, 3, 2, 0, 0, 1, 2, 3, 2]),
        // MARK: 空间声场（6 套）
        AudioEffectsPreset(id: "spatial-3d", name: "3D 空间", detail: "中厅混响 + 声场加宽，乐器拉开距离", category: .spatial,
                           gains: [0, 0, 0.5, 0, 0, 0, 0.5, 1, 2, 2], reverb: .mediumHall, reverbMix: 0.35, spatialWidth: 0.8),
        AudioEffectsPreset(id: "spatial-8d", name: "8D 环绕", detail: "大厅混响 + 最大声场宽度，环绕感最强（近似，非真旋转声场）", category: .spatial,
                           gains: [0, 0, 0, 0, 0, 0, 1, 1.5, 2, 1.5], reverb: .largeHall, reverbMix: 0.45, spatialWidth: 1.0),
        AudioEffectsPreset(id: "spatial-wide", name: "空间声场", detail: "中厅混响 + 声场加宽，通用空间感", category: .spatial,
                           gains: [0, 0.5, 0.5, 0, 0, 0, 0.5, 1, 1.5, 1.5], reverb: .mediumHall, reverbMix: 0.3, spatialWidth: 0.7),
        AudioEffectsPreset(id: "stereo-wide", name: "立体声加宽", detail: "只加宽声场，不加混响，结像仍清晰", category: .spatial,
                           gains: [0, 0, 0, 0, 0, 0, 0, 1, 1, 1], spatialWidth: 0.9),
        AudioEffectsPreset(id: "headphone-surround", name: "耳机环绕", detail: "耳机专用：小房间混响 + 声场加宽", category: .spatial,
                           gains: [0, 0, 0, 0, 0, 0.5, 1, 1.5, 2, 1], reverb: .smallRoom, reverbMix: 0.25, spatialWidth: 0.8),
        AudioEffectsPreset(id: "cinema-surround", name: "影院环绕", detail: "大厅混响 + 低频与声场，影院感", category: .spatial,
                           gains: [2, 2, 1, 0, 0, 0, 1, 1, 2, 1], reverb: .largeHall, reverbMix: 0.4, spatialWidth: 0.7),
        // MARK: 场景（8 套）
        AudioEffectsPreset(id: "scene-hall", name: "音乐厅", detail: "大厅混响 50%，古典与现场感", category: .scene,
                           gains: [0, 0, 0.5, 0.5, 0, 0, 0.5, 1, 1, 0.5], reverb: .largeHall, reverbMix: 0.5, spatialWidth: 0.4),
        AudioEffectsPreset(id: "scene-studio", name: "录音室", detail: "小房间轻混响，干声、细节多", category: .scene,
                           gains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0], reverb: .smallRoom, reverbMix: 0.15),
        AudioEffectsPreset(id: "scene-concert", name: "演唱会", detail: "大厅混响 + 低频高频齐抬，现场氛围", category: .scene,
                           gains: [2, 2, 1, 0, 0, 0, 1, 2, 2, 1], reverb: .largeHall, reverbMix: 0.45, spatialWidth: 0.5),
        AudioEffectsPreset(id: "scene-cinema", name: "影院", detail: "中厅混响 + 低频，人声对白清晰", category: .scene,
                           gains: [3, 3, 2, 1, 0, 0, 1, 1, 2, 1], reverb: .mediumHall, reverbMix: 0.35, spatialWidth: 0.6),
        AudioEffectsPreset(id: "scene-bar", name: "酒吧", detail: "中房间混响，暖、低频轻抬", category: .scene,
                           gains: [2, 2, 1, 0, 0, 0, 0, 1, 1, 0], reverb: .mediumRoom, reverbMix: 0.3),
        AudioEffectsPreset(id: "scene-outdoor", name: "户外", detail: "无混响，高频亮，户外听得清", category: .scene,
                           gains: [0, 0, 0, 0, 0, 1, 1, 2, 2, 1], spatialWidth: 0.3),
        AudioEffectsPreset(id: "scene-club", name: "夜店", detail: "中房间混响 + 重低音，夜店氛围", category: .scene,
                           gains: [5, 5, 4, 2, 0, 0, 1, 2, 2, 1], reverb: .mediumRoom, reverbMix: 0.3, spatialWidth: 0.5),
        AudioEffectsPreset(id: "scene-church", name: "教堂", detail: "教堂混响 60%，空旷、余音长", category: .scene,
                           gains: [0, 0, 0.5, 0.5, 0, 0, 0.5, 1, 1, 0.5], reverb: .cathedral, reverbMix: 0.6, spatialWidth: 0.4),
        // MARK: 风格（8 套）
        AudioEffectsPreset(id: "genre-pop", name: "流行", detail: "低频与高频轻抬，人声靠前", category: .genre,
                           gains: [1, 2, 1, 0, 0, 0, 1, 2, 2, 1]),
        AudioEffectsPreset(id: "genre-rock", name: "摇滚", detail: "低频结实、高频亮，中频略收", category: .genre,
                           gains: [3, 3, 2, 0, -1, 0, 1, 2, 3, 2]),
        AudioEffectsPreset(id: "genre-jazz", name: "爵士", detail: "中高频圆润，低频有弹性", category: .genre,
                           gains: [1, 1, 1, 1, 0, 0, 1, 1.5, 2, 1.5]),
        AudioEffectsPreset(id: "genre-classical", name: "古典", detail: "高频延伸 + 大厅轻混响，弦乐空气感", category: .genre,
                           gains: [0, 0, 0, 0, 0, 0, 1, 1.5, 2, 2], reverb: .largeHall, reverbMix: 0.25),
        AudioEffectsPreset(id: "genre-edm", name: "电子", detail: "低频与高频齐抬，电子乐冲击力", category: .genre,
                           gains: [3, 4, 2, 0, 0, 0, 1, 2, 3, 2]),
        AudioEffectsPreset(id: "genre-folk", name: "民谣", detail: "中频温暖，高频不刺", category: .genre,
                           gains: [0, 1, 1, 1, 1, 1, 1, 1, 0, 0]),
        AudioEffectsPreset(id: "genre-rnb", name: "R&B", detail: "低频顺滑，人声与高频亮度兼顾", category: .genre,
                           gains: [2, 3, 2, 1, 0, 0, 1, 1, 2, 1]),
        AudioEffectsPreset(id: "genre-light", name: "轻音乐", detail: "轻抬中高频，轻松、不吵", category: .genre,
                           gains: [0, 0, 0.5, 0.5, 0.5, 0.5, 1, 1, 1, 0.5]),
    ]

    static let builtInCount = 38
}

/// 增强版 专业音效 / 均衡器：音效设置的唯一来源（ObservableObject + UserDefaults 持久化）。
/// 注意：为避免与并行任务（全平台收藏歌单、锁屏动态封面）同时改 `SettingsManager.swift`
/// 冲突，本功能不往 SettingsManager 里加键，持久化键全部以 `audioEffects.` 开头、由本类自管。
@MainActor
final class AudioEffectsStore: ObservableObject {
    static let shared = AudioEffectsStore()

    private enum Keys {
        static let enabled = "audioEffects.enabled"
        static let presetID = "audioEffects.presetID"
        static let customized = "audioEffects.customized"
        static let customGains = "audioEffects.customGains"
        static let customReverbMix = "audioEffects.customReverbMix"
        static let customWidth = "audioEffects.customWidth"
        static let customPresets = "audioEffects.customPresets"
    }

    /// 音效总开关。默认关闭；关闭时 DSP 节点不挂接，原声直通。
    @Published var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: Keys.enabled)
            applyToPlayer()
        }
    }

    /// 当前选中的预设 id（内置或自定义）。
    @Published var selectedPresetID: String {
        didSet {
            UserDefaults.standard.set(selectedPresetID, forKey: Keys.presetID)
            // 换预设即回到该预设的原始参数，清除逐段手调。
            isCustomized = false
            customGains = nil
            customReverbMix = nil
            customWidth = nil
            applyToPlayer()
        }
    }

    /// 是否在当前预设基础上逐段手调过。手调后仍显示原预设名 +“已自定义”。
    @Published private(set) var isCustomized: Bool {
        didSet { UserDefaults.standard.set(isCustomized, forKey: Keys.customized) }
    }

    /// 手调后的 10 段增益；nil 表示直接用预设的增益。
    @Published private(set) var customGains: [Float]? {
        didSet {
            if let customGains {
                UserDefaults.standard.set(try? JSONEncoder().encode(customGains), forKey: Keys.customGains)
            } else {
                UserDefaults.standard.removeObject(forKey: Keys.customGains)
            }
        }
    }

    /// 手调后的混响量；nil 表示用预设的混响量。
    @Published private(set) var customReverbMix: Float? {
        didSet {
            if let customReverbMix { UserDefaults.standard.set(customReverbMix, forKey: Keys.customReverbMix) }
            else { UserDefaults.standard.removeObject(forKey: Keys.customReverbMix) }
        }
    }

    /// 手调后的声场宽度；nil 表示用预设的宽度。
    @Published private(set) var customWidth: Float? {
        didSet {
            if let customWidth { UserDefaults.standard.set(customWidth, forKey: Keys.customWidth) }
            else { UserDefaults.standard.removeObject(forKey: Keys.customWidth) }
        }
    }

    /// 用户保存的自定义预设（持久保存，可改名、删除）。
    @Published private(set) var customPresets: [AudioEffectsPreset] {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(customPresets), forKey: Keys.customPresets)
        }
    }

    /// 全部可选预设：内置 38 套在前，用户自定义在后。
    var allPresets: [AudioEffectsPreset] { AudioEffectsPresets.allBuiltIn + customPresets }

    var selectedPreset: AudioEffectsPreset {
        allPresets.first { $0.id == selectedPresetID } ?? AudioEffectsPresets.allBuiltIn[0]
    }

    /// 当前真正生效的 10 段增益（手调优先于预设）。
    var effectiveGains: [Float] { customGains ?? selectedPreset.gains }

    /// 当前真正生效的混响量（手调优先于预设）。
    var effectiveReverbMix: Float { customReverbMix ?? selectedPreset.reverbMix }

    /// 当前真正生效的声场宽度（手调优先于预设）。
    var effectiveWidth: Float { customWidth ?? selectedPreset.spatialWidth }

    /// 推到播放引擎的一份快照；Deck 每次新建 player 时也按这份快照接线。
    var snapshot: AudioEffectsSnapshot {
        AudioEffectsSnapshot(gains: effectiveGains, reverb: selectedPreset.reverb,
                             reverbMix: effectiveReverbMix, spatialWidth: effectiveWidth)
    }

    /// 设置页根入口的状态行文字。
    var statusText: String {
        guard isEnabled else { return String(localized: "已关闭") }
        return isCustomized ? "\(selectedPreset.name) · 已自定义" : selectedPreset.name
    }

    private init() {
        let defaults = UserDefaults.standard
        isEnabled = defaults.object(forKey: Keys.enabled) as? Bool ?? false
        let storedPresetID = defaults.string(forKey: Keys.presetID) ?? "flat"
        selectedPresetID = storedPresetID
        isCustomized = defaults.object(forKey: Keys.customized) as? Bool ?? false
        if let data = defaults.data(forKey: Keys.customGains),
           let gains = try? JSONDecoder().decode([Float].self, from: data), gains.count == AudioEffectsEQ.bandCount {
            customGains = gains
        } else {
            customGains = nil
        }
        customReverbMix = defaults.object(forKey: Keys.customReverbMix) as? Float
        customWidth = defaults.object(forKey: Keys.customWidth) as? Float
        if let data = defaults.data(forKey: Keys.customPresets),
           let presets = try? JSONDecoder().decode([AudioEffectsPreset].self, from: data) {
            customPresets = presets
        } else {
            customPresets = []
        }
        // 选中的预设 id 若已被删除，回落到“原声直通”，不留悬空引用。
        if !allPresets.contains(where: { $0.id == selectedPresetID }) {
            selectedPresetID = "flat"
        }
    }

    // MARK: - 修改

    func selectPreset(_ preset: AudioEffectsPreset) {
        guard preset.id != selectedPresetID || isCustomized else { return }
        selectedPresetID = preset.id
    }

    /// 逐段手调第 `index` 段增益；首次手调时以当前生效增益为起点。
    func setBandGain(index: Int, value: Float) {
        guard AudioEffectsEQ.frequencies.indices.contains(index) else { return }
        var gains = effectiveGains
        gains[index] = min(max(value, AudioEffectsEQ.gainRange.lowerBound), AudioEffectsEQ.gainRange.upperBound)
        customGains = gains
        isCustomized = true
        applyToPlayer()
    }

    func setReverbMix(_ value: Float) {
        customReverbMix = min(max(value, 0), 1)
        isCustomized = true
        applyToPlayer()
    }

    func setSpatialWidth(_ value: Float) {
        customWidth = min(max(value, 0), 1)
        isCustomized = true
        applyToPlayer()
    }

    /// 回到当前预设的原始参数，清除全部手调。
    func resetToPreset() {
        customGains = nil
        customReverbMix = nil
        customWidth = nil
        isCustomized = false
        applyToPlayer()
    }

    /// 把当前生效参数另存为自定义预设；名字为空或重名时返回 false。
    @discardableResult
    func saveCustomPreset(name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        guard !allPresets.contains(where: { $0.name == trimmed }) else { return false }
        let preset = AudioEffectsPreset(
            id: "custom-\(UUID().uuidString)",
            name: trimmed,
            detail: "基于“\(selectedPreset.name)”保存的自定义预设",
            category: .custom,
            gains: effectiveGains,
            reverb: selectedPreset.reverb,
            reverbMix: effectiveReverbMix,
            spatialWidth: effectiveWidth
        )
        customPresets.append(preset)
        selectedPresetID = preset.id
        return true
    }

    /// 自定义预设改名；内置预设不改名。
    func renameCustomPreset(id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !allPresets.contains(where: { $0.name == trimmed && $0.id != id }) else { return }
        guard let index = customPresets.firstIndex(where: { $0.id == id }) else { return }
        let old = customPresets[index]
        customPresets[index] = AudioEffectsPreset(
            id: old.id, name: trimmed, detail: old.detail, category: .custom,
            gains: old.gains, reverb: old.reverb, reverbMix: old.reverbMix, spatialWidth: old.spatialWidth
        )
    }

    func deleteCustomPreset(id: String) {
        customPresets.removeAll { $0.id == id }
        if selectedPresetID == id { selectedPresetID = "flat" }
    }

    // MARK: - 推到播放引擎

    /// 把当前设置推到播放引擎（两个 deck 都重接/重设）。
    /// 暂停时引擎不渲染，DSP 不跑，不额外耗电；恢复播放时节点已在链路上，直接生效。
    private func applyToPlayer() {
        PlayerService.shared.refreshAudioEffects()
    }
}
