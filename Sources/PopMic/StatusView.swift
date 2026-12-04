import SwiftUI

struct StatusView: View {
    @ObservedObject var coordinator: VoiceCoordinator
    @ObservedObject var loginItem: LoginItemService
    @State private var recordingIndex: Int?

    var body: some View {
        Form {
            Section {
                HStack(spacing: 10) {
                    Circle()
                        .fill(coordinator.isStreaming ? Color.green : Color.secondary)
                        .frame(width: 8, height: 8)
                    Text(coordinator.connectionText)
                    Spacer()
                    Button("重新连接") { coordinator.reconnect() }
                }
                Text(coordinator.audioStats)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            } header: {
                Label("连接", systemImage: "antenna.radiowaves.left.and.right")
            }

            Section {
                Picker("虚拟麦克风", selection: Binding(
                    get: { coordinator.audioDeviceUID },
                    set: { coordinator.selectAudioDevice(uid: $0) }
                )) {
                    ForEach(coordinator.availableAudioDevices(), id: \.id) { device in
                        Text(device.name).tag(device.id)
                    }
                }
                if !coordinator.driverInstalled {
                    Label("未检测到虚拟声卡驱动，请安装 PopMicDrivers.pkg。",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            } header: {
                Label("音频", systemImage: "waveform.circle")
            }

            Section {
                Toggle("语音键映射 (F5 → Fn)", isOn: Binding(
                    get: { coordinator.mappingEnabled },
                    set: { coordinator.setMappingEnabled($0) }
                ))
                Toggle("TV 键打开快捷圆盘（电源键 = Esc）", isOn: Binding(
                    get: { coordinator.quickMenuEnabled },
                    set: { coordinator.setQuickMenuEnabled($0) }
                ))
                Text("当前映射：\(coordinator.mappingDiagnostics)")
                    .font(.caption2)
                    .monospaced()
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                HStack {
                    Button("重新应用映射") { coordinator.reapplyMapping() }
                        .controlSize(.small)
                    Text(coordinator.mappingDiagnosticsPath)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .textSelection(.enabled)
                }
            } header: {
                Label("按键", systemImage: "keyboard")
            }

            if coordinator.quickMenuEnabled {
                Section {
                    ForEach(0..<5, id: \.self) { index in
                        directionEditor(index)
                    }
                } header: {
                    Label("快捷圆盘", systemImage: "circle.grid.cross")
                }
            }

            Section {
                Toggle("监听全局按键", isOn: Binding(
                    get: { coordinator.keyMonitorEnabled },
                    set: { coordinator.setKeyMonitorEnabled($0) }
                ))
                LabeledContent("监听状态", value: coordinator.keyMonitorStatus)
                LabeledContent("输入监控", value: coordinator.inputMonitoringGranted ? "已授权" : "未授权")
                LabeledContent("辅助功能", value: coordinator.accessibilityGranted ? "已授权" : "未授权")
                HStack {
                    if !coordinator.inputMonitoringGranted {
                        Button("输入监控设置") { coordinator.openInputMonitoringSettings() }
                    }
                    if !coordinator.accessibilityGranted {
                        Button("辅助功能设置") { coordinator.openAccessibilitySettings() }
                    }
                }
                .controlSize(.small)
                Text(coordinator.lastKeyEventText)
                    .font(.caption)
                    .monospaced()
                    .foregroundStyle(.secondary)
                Text(coordinator.lastGestureText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Label("诊断", systemImage: "stethoscope")
            }

            Section {
                Toggle("开机自动启动", isOn: Binding(
                    get: { loginItem.isEnabled },
                    set: { loginItem.setEnabled($0) }
                ))
                if loginItem.requiresApproval {
                    Text("需要在“系统设置 → 通用 → 登录项”中允许 PopMic。")
                        .font(.caption)
                        .foregroundStyle(.orange)
                    Button("打开登录项设置") { loginItem.openLoginItemsSettings() }
                        .controlSize(.small)
                }
                if loginItem.didFailToUpdate {
                    Text("无法更新登录项状态，请检查系统设置。")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            } header: {
                Label("启动", systemImage: "power")
            }

            Section {
                Text("在豆包输入法中将语音键设为 Fn，麦克风选为 MiRemoteV 2ch。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 500, height: 720)
    }

    @ViewBuilder
    private func directionEditor(_ index: Int) -> some View {
        let binding = coordinator.radialBindings[index]
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(directionLabel(index))
                    .frame(width: 44, alignment: .leading)
                Picker("", selection: Binding(
                    get: { binding.kind },
                    set: { newKind in
                        var updated = binding
                        updated.kind = newKind
                        if newKind == .none { updated = .empty }
                        coordinator.setRadialBinding(updated, forDirection: index)
                    }
                )) {
                    ForEach(QuickActionKind.allCases) { kind in
                        Text(kind.title).tag(kind)
                    }
                }
                .labelsHidden()
            }

            switch binding.kind {
            case .appSwitcher:
                Text("弹出系统切换器，方向键移动高亮，OK 确认。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .launchApp:
                HStack {
                    Text(binding.appPath.isEmpty
                        ? "未选择 App"
                        : (binding.appPath as NSString).lastPathComponent)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("选择 App…") { coordinator.chooseApp(forDirection: index) }
                        .controlSize(.small)
                }
            case .keyShortcut:
                HStack {
                    Text(binding.keyLabel.isEmpty ? "未录制" : binding.keyLabel)
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(binding.keyLabel.isEmpty ? .secondary : .primary)
                    Spacer()
                    Button(recordingIndex == index ? "请按键…" : "录制") {
                        startRecording(index)
                    }
                    .controlSize(.small)
                    if recordingIndex == index {
                        Button("取消") { cancelRecording() }
                            .controlSize(.small)
                    }
                }
            case .systemAction:
                Picker("系统操作", selection: Binding(
                    get: { binding.systemAction },
                    set: { newAction in
                        var updated = binding
                        updated.systemAction = newAction
                        coordinator.setRadialBinding(updated, forDirection: index)
                    }
                )) {
                    ForEach(SystemActionKind.selectableCases) { action in
                        Label(action.title, systemImage: action.systemImage)
                            .tag(action)
                    }
                }
            case .openURL:
                TextField("https://…", text: Binding(
                    get: { binding.urlString },
                    set: { newURL in
                        var updated = binding
                        updated.urlString = newURL
                        coordinator.setRadialBinding(updated, forDirection: index)
                    }
                ))
                .textFieldStyle(.roundedBorder)
            case .none:
                EmptyView()
            }
        }
    }

    private func startRecording(_ index: Int) {
        recordingIndex = index
        coordinator.startRecordingShortcut { recording in
            var updated = coordinator.radialBindings[index]
            updated.kind = .keyShortcut
            updated.keyCode = recording.keyCode
            updated.modifiers = recording.modifiers.rawValue
            updated.keyLabel = recording.label
            coordinator.setRadialBinding(updated, forDirection: index)
            recordingIndex = nil
        } onCancel: {
            recordingIndex = nil
        }
    }

    private func cancelRecording() {
        coordinator.cancelRecordingShortcut()
        recordingIndex = nil
    }

    private func directionLabel(_ index: Int) -> String {
        ["上方", "右侧", "下方", "左侧", "中心"][index]
    }
}
