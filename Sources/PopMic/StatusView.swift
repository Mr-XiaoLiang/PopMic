import AppKit
import SwiftUI

struct StatusView: View {
    @ObservedObject var coordinator: VoiceCoordinator
    @ObservedObject var loginItem: LoginItemService
    @State private var recordingIndex: Int?
    @State private var editingKey: RemoteKey?
    @State private var updateState: String = ""
    @State private var isCheckingUpdate = false
    @State private var availableUpdateURL: URL?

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
                LabeledContent("输入监控", value: coordinator.inputMonitoringGranted ? "已授权" : "未授权")
                LabeledContent("辅助功能", value: coordinator.accessibilityGranted ? "已授权" : "未授权")
                if !coordinator.inputMonitoringGranted || !coordinator.accessibilityGranted {
                    HStack {
                        if !coordinator.inputMonitoringGranted {
                            Button("打开输入监控设置") { coordinator.openInputMonitoringSettings() }
                        }
                        if !coordinator.accessibilityGranted {
                            Button("打开辅助功能设置") { coordinator.openAccessibilitySettings() }
                        }
                    }
                    .controlSize(.small)
                    Text("按键映射与快捷键注入需要上述权限；授权后请重启 PopMic。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Label("连接与权限", systemImage: "antenna.radiowaves.left.and.right")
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
            } header: {
                Label("按键", systemImage: "keyboard")
            }

            Section {
                ForEach(coordinator.keyMappings, id: \.remote) { mapping in
                    Button {
                        if mapping.remote != .voice { editingKey = mapping.remote }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: RemoteKeyIcon.name(for: mapping.remote))
                                .frame(width: 18)
                                .foregroundStyle(.secondary)
                            Text(mapping.remote.displayName)
                            Spacer()
                            Text(mapping.remote == .voice
                                 ? "Fn"
                                 : KeyboardTarget.label(for: mapping.targetUsage))
                                .foregroundStyle(.secondary)
                            if mapping.remote != .voice {
                                Image(systemName: "chevron.right")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(mapping.remote == .voice)
                }
                HStack {
                    Button("重新应用映射") { coordinator.reapplyMapping() }
                        .controlSize(.small)
                    Spacer()
                    if let time = coordinator.lastMappingApplyTime {
                        Text("上次重写 \(time.formatted(date: .omitted, time: .standard))")
                            .font(.caption)
                            .foregroundStyle(coordinator.lastMappingApplySucceeded ? Color.secondary : Color.red)
                    }
                }
                Button("恢复默认映射") {
                    for mapping in KeyMappingEngine.defaults() {
                        coordinator.setKeyMapping(mapping)
                    }
                }
                .controlSize(.small)
            } header: {
                Label("按键映射", systemImage: "rectangle.grid.1x2")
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
                Text(coordinator.lastKeyEventText)
                    .font(.caption)
                    .monospaced()
                    .foregroundStyle(.secondary)
                Text(coordinator.lastGestureText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("仅用于排查；平时关闭可降低 CPU 占用。")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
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
                LabeledContent("当前版本", value: UpdateChecker.currentVersion)
                HStack {
                    Button(isCheckingUpdate ? "检查中…" : "检查更新") {
                        checkForUpdate()
                    }
                    .disabled(isCheckingUpdate)
                    if availableUpdateURL != nil {
                        Button("下载新版本") { openUpdatePage() }
                    }
                    Button("打开 GitHub 页面") { UpdateChecker.openRepositoryPage() }
                        .controlSize(.small)
                }
                .controlSize(.small)
                if !updateState.isEmpty {
                    Text(updateState)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Label("关于", systemImage: "info.circle")
            }

            Section {
                Text("在豆包输入法中将语音键设为 Fn，麦克风选为 MiRemoteV 2ch。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 500, height: 760)
        .sheet(item: $editingKey) { key in
            TargetPickerSheet(
                remoteKey: key,
                current: coordinator.keyMappings.first { $0.remote == key }?.targetUsage,
                onSelect: { usage in
                    var mapping = coordinator.keyMappings.first { $0.remote == key }
                        ?? KeyMapping(remote: key, targetUsage: nil)
                    mapping.targetUsage = usage
                    coordinator.setKeyMapping(mapping)
                    editingKey = nil
                },
                onCancel: { editingKey = nil }
            )
        }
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
                    Text(binding.appDisplayName)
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

    private func checkForUpdate() {
        isCheckingUpdate = true
        updateState = ""
        UpdateChecker.check { result in
            isCheckingUpdate = false
            switch result {
            case .upToDate(let version):
                availableUpdateURL = nil
                updateState = "已是最新版本 \(version)。"
            case .updateAvailable(let version, let pageURL, let downloadURL):
                availableUpdateURL = downloadURL ?? pageURL
                updateState = "发现新版本 \(version)，点「下载新版本」获取安装包。"
            case .failed(let message):
                availableUpdateURL = UpdateChecker.releasesURL
                updateState = "检查失败：\(message)。可直接打开 GitHub 发布页查看。"
            }
        }
    }

    private func openUpdatePage() {
        if let url = availableUpdateURL {
            NSWorkspace.shared.open(url)
        } else {
            UpdateChecker.openReleasesPage()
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
