import AppKit
import SwiftUI

struct StatusView: View {
    @ObservedObject var coordinator: VoiceCoordinator
    @ObservedObject var loginItem: LoginItemService
    @ObservedObject private var localization = LocalizationSettings.shared
    @State private var recordingIndex: Int?
    @State private var editingKey: RemoteKey?
    @State private var updateState: LocalizedMessage?
    @State private var isCheckingUpdate = false
    @State private var availableUpdateURL: URL?

    var body: some View {
        Form {
            Section {
                HStack(spacing: 10) {
                    Circle()
                        .fill(coordinator.isStreaming ? Color.green : Color.secondary)
                        .frame(width: 8, height: 8)
                    Text(coordinator.connectionText.text)
                    Spacer()
                    Button(L("menu.reconnect")) { coordinator.reconnect() }
                }
                Text(coordinator.audioStats.text)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                LabeledContent(L("permission.input_monitoring"), value: coordinator.inputMonitoringGranted ? L("permission.granted") : L("permission.denied"))
                LabeledContent(L("permission.accessibility"), value: coordinator.accessibilityGranted ? L("permission.granted") : L("permission.denied"))
                if !coordinator.inputMonitoringGranted || !coordinator.accessibilityGranted {
                    HStack {
                        if !coordinator.inputMonitoringGranted {
                            Button(L("action.open_input_monitoring")) { coordinator.openInputMonitoringSettings() }
                        }
                        if !coordinator.accessibilityGranted {
                            Button(L("action.open_accessibility")) { coordinator.openAccessibilitySettings() }
                        }
                    }
                    .controlSize(.small)
                    Text(L("permission.hint"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Label(L("section.connection"), systemImage: "antenna.radiowaves.left.and.right")
            }

            Section {
                Picker(L("audio.device"), selection: Binding(
                    get: { coordinator.audioDeviceUID },
                    set: { coordinator.selectAudioDevice(uid: $0) }
                )) {
                    ForEach(coordinator.availableAudioDevices(), id: \.id) { device in
                        Text(device.name).tag(device.id)
                    }
                }
                if !coordinator.driverInstalled {
                    Label(L("audio.driver_missing"),
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            } header: {
                Label(L("section.audio"), systemImage: "waveform.circle")
            }

            Section {
                Toggle(L("toggle.voice_mapping"), isOn: Binding(
                    get: { coordinator.mappingEnabled },
                    set: { coordinator.setMappingEnabled($0) }
                ))
                Toggle(L("toggle.quick_menu"), isOn: Binding(
                    get: { coordinator.quickMenuEnabled },
                    set: { coordinator.setQuickMenuEnabled($0) }
                ))
            } header: {
                Label(L("section.keys"), systemImage: "keyboard")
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
                    Button(L("action.reapply_mapping")) { coordinator.reapplyMapping() }
                        .controlSize(.small)
                    Spacer()
                    if let time = coordinator.lastMappingApplyTime {
                        Text(L("mapping.last_apply", [time.formatted(date: .omitted, time: .standard)]))
                            .font(.caption)
                            .foregroundStyle(coordinator.lastMappingApplySucceeded ? Color.secondary : Color.red)
                    }
                }
                Button(L("action.restore_defaults")) {
                    for mapping in KeyMappingEngine.defaults() {
                        coordinator.setKeyMapping(mapping)
                    }
                }
                .controlSize(.small)
            } header: {
                Label(L("section.key_mapping"), systemImage: "rectangle.grid.1x2")
            }

            if coordinator.quickMenuEnabled {
                Section {
                    ForEach(0..<5, id: \.self) { index in
                        directionEditor(index)
                    }
                } header: {
                    Label(L("section.disc"), systemImage: "circle.grid.cross")
                }
            }

            Section {
                Toggle(L("toggle.key_monitor"), isOn: Binding(
                    get: { coordinator.keyMonitorEnabled },
                    set: { coordinator.setKeyMonitorEnabled($0) }
                ))
                LabeledContent(L("diagnostics.monitor"), value: coordinator.keyMonitorStatus.text)
                Text(coordinator.lastKeyEventText.text)
                    .font(.caption)
                    .monospaced()
                    .foregroundStyle(.secondary)
                Text(coordinator.lastGestureText.text)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(L("diagnostics.hint"))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            } header: {
                Label(L("section.diagnostics"), systemImage: "stethoscope")
            }

            Section {
                Toggle(L("toggle.launch_at_login"), isOn: Binding(
                    get: { loginItem.isEnabled },
                    set: { loginItem.setEnabled($0) }
                ))
                if loginItem.requiresApproval {
                    Text(L("startup.approval_hint"))
                        .font(.caption)
                        .foregroundStyle(.orange)
                    Button(L("action.open_login_items")) { loginItem.openLoginItemsSettings() }
                        .controlSize(.small)
                }
                if loginItem.didFailToUpdate {
                    Text(L("startup.failure_hint"))
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            } header: {
                Label(L("section.startup"), systemImage: "power")
            }

            Section {
                Picker("语言 Language", selection: $localization.preference) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.title).tag(language)
                    }
                }
            } header: {
                Label("语言 Language", systemImage: "globe")
            }

            Section {
                LabeledContent(L("about.version"), value: UpdateChecker.currentVersion)
                HStack {
                    Button(isCheckingUpdate ? L("action.checking_update") : L("action.check_update")) {
                        checkForUpdate()
                    }
                    .disabled(isCheckingUpdate)
                    if availableUpdateURL != nil {
                        Button(L("action.download_update")) { openUpdatePage() }
                    }
                    Button(L("action.open_github")) { UpdateChecker.openRepositoryPage() }
                        .controlSize(.small)
                }
                .controlSize(.small)
                if let updateState {
                    Text(updateState.text)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Label(L("section.about"), systemImage: "info.circle")
            }

            Section {
                Text(L("usage.hint"))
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
                Text(L("disc.app_switcher.hint"))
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
                    Button(L("action.choose_app")) { coordinator.chooseApp(forDirection: index) }
                        .controlSize(.small)
                }
            case .keyShortcut:
                HStack {
                    Text(binding.keyLabel.isEmpty ? L("shortcuts.not_recorded") : binding.keyLabel)
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(binding.keyLabel.isEmpty ? .secondary : .primary)
                    Spacer()
                    Button(recordingIndex == index ? L("action.press_key") : L("action.record")) {
                        startRecording(index)
                    }
                    .controlSize(.small)
                    if recordingIndex == index {
                        Button(L("action.cancel")) { cancelRecording() }
                            .controlSize(.small)
                    }
                }
            case .systemAction:
                Picker(L("action.system_action"), selection: Binding(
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
        updateState = nil
        UpdateChecker.check { result in
            isCheckingUpdate = false
            switch result {
            case .upToDate(let version):
                availableUpdateURL = nil
                updateState = LocalizedMessage("update.up_to_date", arguments: [version])
            case .updateAvailable(let version, let pageURL, let downloadURL):
                availableUpdateURL = downloadURL ?? pageURL
                updateState = LocalizedMessage("update.available", arguments: [version])
            case .failed(let message):
                availableUpdateURL = UpdateChecker.releasesURL
                updateState = LocalizedMessage("update.failed", arguments: [message])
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
        let keys = ["direction.up", "direction.right", "direction.down", "direction.left", "direction.center"]
        return L(keys[index])
    }
}
