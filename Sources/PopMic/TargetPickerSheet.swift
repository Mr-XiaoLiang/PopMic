import AppKit
import SwiftUI

enum RemoteKeyIcon {
    static func name(for key: RemoteKey) -> String {
        switch key {
        case .power: return "power"
        case .up: return "arrow.up"
        case .down: return "arrow.down"
        case .left: return "arrow.left"
        case .right: return "arrow.right"
        case .ok: return "circle.circle"
        case .back: return "arrow.uturn.backward"
        case .home: return "house"
        case .menu: return "line.3.horizontal"
        case .tv: return "tv"
        case .voice: return "mic"
        }
    }
}

/// Group identifiers stay as stable Chinese strings so sorting and persistence
/// are independent of the display language.
private func targetPickerGroupOrder(_ group: String) -> Int {
    switch group {
    case "通用": return 0
    case "特殊": return 1
    case "方向": return 2
    case "字母": return 3
    case "数字": return 4
    case "功能键": return 5
    default: return 6
    }
}

struct TargetPickerSheet: View {
    let remoteKey: RemoteKey
    let current: UInt16?
    let onSelect: (UInt16?) -> Void
    let onCancel: () -> Void

    @ObservedObject private var localization = LocalizationSettings.shared
    @State private var recorder = ShortcutRecorder()
    @State private var isRecording = false
    @State private var hint: String?

    private var groups: [(String, [KeyboardTarget])] {
        Dictionary(grouping: KeyboardTarget.all, by: \.group)
            .sorted { targetPickerGroupOrder($0.key) < targetPickerGroupOrder($1.key) }
            .map { ($0.key, $0.value) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(remoteKey.displayName, systemImage: RemoteKeyIcon.name(for: remoteKey))
                    .font(.headline)
                Text(L("picker.map_to"))
                    .foregroundStyle(.secondary)
                Spacer()
                Button(isRecording ? L("picker.press_key") : L("picker.record_key")) {
                    startRecording()
                }
                .controlSize(.small)
                Button(L("action.cancel")) {
                    recorder.cancel()
                    onCancel()
                }
                .controlSize(.small)
            }

            if let hint {
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(groups, id: \.0) { group, targets in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(L10n.groupName(group))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            LazyVGrid(
                                columns: Array(repeating: GridItem(.fixed(74), spacing: 8), count: 5),
                                spacing: 8
                            ) {
                                ForEach(targets) { target in
                                    Button {
                                        onSelect(target.usage)
                                    } label: {
                                        Text(target.label)
                                            .font(.system(size: 12, weight: .medium))
                                            .frame(maxWidth: .infinity, minHeight: 28)
                                            .background(
                                                RoundedRectangle(cornerRadius: 7)
                                                    .fill(target.usage == current
                                                        ? Color.accentColor
                                                        : Color(nsColor: .controlBackgroundColor))
                                            )
                                            .foregroundStyle(target.usage == current ? Color.white : Color.primary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                .padding(4)
            }
        }
        .padding(20)
        .frame(width: 440, height: 520)
        .id(localization.preference.rawValue)
    }

    private func startRecording() {
        hint = nil
        isRecording = true
        recorder.onRecorded = { recording in
            isRecording = false
            guard let usage = KeyboardTarget.hidUsageByKeyCode[recording.keyCode] else {
                hint = L("picker.unsupported_key")
                return
            }
            if !recording.modifiers.isEmpty {
                hint = L("picker.single_key_only")
            }
            onSelect(usage)
        }
        recorder.onCancelled = {
            isRecording = false
        }
        if !recorder.start() {
            isRecording = false
            hint = L("picker.record_failed")
        }
    }
}
