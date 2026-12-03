import SwiftUI

struct StatusView: View {
    @ObservedObject var coordinator: VoiceCoordinator
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("PopMic").font(.headline)

            HStack {
                Circle()
                    .fill(coordinator.isStreaming ? Color.green : Color.gray)
                    .frame(width: 10, height: 10)
                Text(coordinator.connectionText)
            }

            Text(coordinator.audioStats)
                .font(.caption)
                .monospacedDigit()

            Toggle("语音键映射 (F5 → Fn, 电源键保护)", isOn: Binding(
                get: { coordinator.mappingEnabled },
                set: { coordinator.setMappingEnabled($0) }
            ))

            Picker("虚拟麦克风", selection: Binding(
                get: { coordinator.audioDeviceUID },
                set: { coordinator.selectAudioDevice(uid: $0) }
            )) {
                ForEach(coordinator.availableAudioDevices(), id: \.id) { device in
                    Text(device.name).tag(device.id)
                }
            }

            Button("重新连接") { coordinator.reconnect() }

            if !coordinator.driverInstalled {
                Text("未检测到虚拟声卡驱动，请安装 PopMicDrivers.pkg 后重启本 App。")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            Divider()
            Text("在豆包输入法中将麦克风选为 MiRemoteV 2ch，语音键设为 Fn。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(width: 380)
    }
}
