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
                Text("映射为")
                    .foregroundStyle(.secondary)
                Spacer()
                Button(isRecording ? "请按键盘…" : "录制按键") {
                    startRecording()
                }
                .controlSize(.small)
                Button("取消") {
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
                            Text(group)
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
    }

    private func startRecording() {
        hint = nil
        isRecording = true
        recorder.onRecorded = { recording in
            isRecording = false
            guard let usage = KeyboardTarget.hidUsageByKeyCode[recording.keyCode] else {
                hint = "该按键暂不支持映射"
                return
            }
            if !recording.modifiers.isEmpty {
                hint = "改键值只支持单键；组合键请用返回键或系统操作"
            }
            onSelect(usage)
        }
        recorder.onCancelled = {
            isRecording = false
        }
        if !recorder.start() {
            isRecording = false
            hint = "无法录制：请授予辅助功能权限"
        }
    }
}
