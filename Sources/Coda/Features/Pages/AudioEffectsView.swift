import SwiftUI

/// 增强版 专业音效 / 均衡器：设置页“专业音效”。
/// 入口：设置根页的“专业音效”行（状态行显示当前预设或“已关闭”）。
/// 91vrvd 的播放页「··· → 音效」入口在 0.1.7 里对应的是 v1.1.1 才有的
/// 可自定义功能栏，本次不另起功能栏，统一走设置页入口。
struct AudioEffectsSettingsView: View {
    @ObservedObject private var store = AudioEffectsStore.shared
    @State private var newPresetName = ""
    @State private var saveFailed = false
    @State private var renameTarget: AudioEffectsPreset?
    @State private var renameText = ""

    var body: some View {
        Form {
            Section {
                Toggle("专业音效", isOn: $store.isEnabled)
            } footer: {
                Text("本地 DSP 实时处理，零联网。关闭时不挂接任何效果节点，原声直通，零额外开销；暂停时引擎不渲染，DSP 不跑。")
            }

            // MARK: 预设
            ForEach(AudioEffectsCategory.allCases.filter { $0 != .custom }, id: \.self) { category in
                let presets = AudioEffectsPresets.allBuiltIn.filter { $0.category == category }
                if !presets.isEmpty {
                    Section(category.displayName) {
                        ForEach(presets) { preset in
                            presetRow(preset)
                        }
                    }
                }
            }

            // MARK: 10 段均衡器
            Section {
                ForEach(AudioEffectsEQ.frequencies.indices, id: \.self) { index in
                    HStack {
                        Text(AudioEffectsEQ.label(for: index))
                            .frame(width: 52, alignment: .leading)
                            .font(.caption)
                            .monospacedDigit()
                        Slider(
                            value: bandBinding(index: index),
                            in: Double(AudioEffectsEQ.gainRange.lowerBound)...Double(AudioEffectsEQ.gainRange.upperBound),
                            step: 0.5
                        )
                        Text("\(store.effectiveGains[index], specifier: "%+.1f") dB")
                            .frame(width: 64, alignment: .trailing)
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                HStack {
                    Text("混响")
                        .font(.caption)
                    Slider(value: reverbBinding, in: 0...1, step: 0.05)
                    Text("\(Int(store.effectiveReverbMix * 100))%")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text("声场宽度")
                        .font(.caption)
                    Slider(value: widthBinding, in: 0...1, step: 0.05)
                    Text("\(Int(store.effectiveWidth * 100))%")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if store.isCustomized {
                    Button("恢复到“\(store.selectedPreset.name)”原始参数") {
                        store.resetToPreset()
                    }
                }
            } header: {
                Text("10 段均衡器")
            } footer: {
                Text("拖动滑杆即逐段手调，当前预设后会标“已自定义”，切歌、换音源、换音质时不掉；想留下来可另存为自定义预设。增益抬升超过 +3 dB 时自动做等量补偿防爆音，不另挂限幅器。")
            }
            .disabled(!store.isEnabled)

            // MARK: 我的预设
            Section {
                HStack {
                    TextField("新预设名字", text: $newPresetName)
                    Button("保存当前参数") {
                        if store.saveCustomPreset(name: newPresetName) {
                            newPresetName = ""
                        } else {
                            saveFailed = true
                        }
                    }
                    .disabled(newPresetName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                ForEach(store.customPresets) { preset in
                    presetRow(preset)
                }
                .onDelete { offsets in
                    for index in offsets {
                        store.deleteCustomPreset(id: store.customPresets[index].id)
                    }
                }
                if store.customPresets.isEmpty {
                    Text("还没有自定义预设：调好均衡器后在上方输入名字保存。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("我的预设")
            } footer: {
                Text("自定义预设保存在本机，改名：点预设行右侧的改名按钮；删除：左滑预设行。")
            }
            .disabled(!store.isEnabled)
        }
        .navigationTitle("专业音效")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .alert("保存失败", isPresented: $saveFailed) {
            Button("好", role: .cancel) {}
        } message: {
            Text("名字不能为空，也不能和已有预设重名。")
        }
        .alert("改名", isPresented: Binding(
            get: { renameTarget != nil },
            set: { if !$0 { renameTarget = nil } }
        )) {
            TextField("新名字", text: $renameText)
            Button("保存") {
                if let target = renameTarget {
                    store.renameCustomPreset(id: target.id, to: renameText)
                }
                renameTarget = nil
            }
            Button("取消", role: .cancel) { renameTarget = nil }
        }
    }

    private func presetRow(_ preset: AudioEffectsPreset) -> some View {
        // 整行点按选中预设；「改名」是行内独立按钮，不嵌在外层 Button 里，
        // 避免嵌套按钮互相抢点按。
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(preset.name)
                Text(preset.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if preset.category == .custom {
                Button("改名") {
                    renameText = preset.name
                    renameTarget = preset
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            if store.selectedPresetID == preset.id {
                Image(systemName: "checkmark")
                    .foregroundStyle(.accent)
                if store.isCustomized {
                    Text("已自定义")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { store.selectPreset(preset) }
        .disabled(!store.isEnabled)
        .accessibilityLabel(preset.name)
    }

    private func bandBinding(index: Int) -> Binding<Double> {
        Binding(
            get: { Double(store.effectiveGains[index]) },
            set: { store.setBandGain(index: index, value: Float($0)) }
        )
    }

    private var reverbBinding: Binding<Double> {
        Binding(
            get: { Double(store.effectiveReverbMix) },
            set: { store.setReverbMix(Float($0)) }
        )
    }

    private var widthBinding: Binding<Double> {
        Binding(
            get: { Double(store.effectiveWidth) },
            set: { store.setSpatialWidth(Float($0)) }
        )
    }
}
