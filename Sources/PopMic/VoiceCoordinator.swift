import Foundation
import Combine

/// Coordinates BLE voice bridge, virtual audio output, and HID key mapping.
final class VoiceCoordinator: NSObject, ObservableObject, XiaomiBluetoothBridgeDelegate {
    @Published private(set) var connectionText: String = "未连接"
    @Published private(set) var isStreaming = false
    @Published private(set) var audioStats: String = "音频: 0 批 / 0 样本"
    @Published private(set) var audioDeviceUID: String {
        didSet { UserDefaults.standard.set(audioDeviceUID, forKey: Self.audioDeviceKey) }
    }
    @Published private(set) var mappingEnabled: Bool {
        didSet { UserDefaults.standard.set(mappingEnabled, forKey: Self.mappingKey) }
    }

    private static let audioDeviceKey = "popmic.audioDeviceUID"
    private static let mappingKey = "popmic.mappingEnabled"
    private static let deviceIdentifierKey = "popmic.deviceIdentifier"
    private static let defaultAudioUID = "MiRemoteV2ch_UID"

    private let audioOutput = VirtualAudioOutput()
    private var bridge: XiaomiBluetoothBridge?
    private let voiceMapper = RemoteVoiceFunctionMapper()
    private var isVoiceActive = false
    private var audioBatches = 0
    private var audioSampleCount = 0

    override init() {
        audioDeviceUID = UserDefaults.standard.string(forKey: Self.audioDeviceKey) ?? Self.defaultAudioUID
        if UserDefaults.standard.object(forKey: Self.mappingKey) == nil {
            mappingEnabled = true
        } else {
            mappingEnabled = UserDefaults.standard.bool(forKey: Self.mappingKey)
        }
        super.init()
        audioOutput.onError = { [weak self] message in
            self?.connectionText = "音频错误: \(message)"
        }
        configureAudio()
        applyMapping()
        startBridge()
    }

    func availableAudioDevices() -> [(id: String, name: String)] {
        VirtualAudioOutput.availableInputDevices().map { ($0.uid, $0.name) }
    }

    func selectAudioDevice(uid: String) {
        audioDeviceUID = uid
        configureAudio()
    }

    func setMappingEnabled(_ enabled: Bool) {
        mappingEnabled = enabled
        applyMapping()
    }

    private func configureAudio() {
        _ = audioOutput.selectDevice(uid: audioDeviceUID)
    }

    private func applyMapping() {
        if mappingEnabled {
            let ok = voiceMapper.apply(
                suppressPowerKey: true,
                neutralizeVoiceKey: false,
                preservePowerKeyMapping: false
            )
            if !ok {
                connectionText = "映射失败：请授予输入监控权限并重启"
            }
        } else {
            voiceMapper.restore()
        }
    }

    private func startBridge() {
        let savedID = UserDefaults.standard.string(forKey: Self.deviceIdentifierKey)
            .flatMap(UUID.init(uuidString:))
        createBridge(targetIdentifier: savedID)
    }

    private func createBridge(targetIdentifier: UUID?) {
        bridge?.stop()
        let newBridge = XiaomiBluetoothBridge(
            delegate: self,
            targetIdentifier: targetIdentifier
        )
        bridge = newBridge
        newBridge.start(manual: false)
    }

    var driverInstalled: Bool {
        FileManager.default.fileExists(
            atPath: "/Library/Audio/Plug-Ins/HAL/MiRemoteV2ch.driver"
        )
    }

    func reconnect() {
        let savedID = UserDefaults.standard.string(forKey: Self.deviceIdentifierKey)
            .flatMap(UUID.init(uuidString:))
        if let savedID, bridge?.deviceIdentifier == nil {
            // First discovery-mode bridge learned the ID but cannot auto-reconnect.
            // Rebuild it in saved-target mode before retrying.
            createBridge(targetIdentifier: savedID)
            return
        }
        guard let bridge else { return }
        if bridge.deviceIdentifier != nil {
            // Saved-target bridges own a bounded auto-reconnect engine.
            if !bridge.reconnectNow(manual: true) {
                bridge.start(manual: true)
            }
        } else {
            bridge.start(manual: true)
        }
    }

    func stop() {
        bridge?.stop()
        bridge = nil
        if mappingEnabled { voiceMapper.restore() }
    }

    // MARK: - XiaomiBluetoothBridgeDelegate

    func bluetoothBridge(_ bridge: XiaomiBluetoothBridge, didChange state: BluetoothBridgeState) {
        DispatchQueue.main.async { self.connectionText = state.message.text }
    }

    func bluetoothBridgeDidStartVoice(_ bridge: XiaomiBluetoothBridge) {
        DispatchQueue.main.async {
            self.isStreaming = true
            self.isVoiceActive = true
            self.audioOutput.reset()
        }
    }

    func bluetoothBridgeDidStopVoice(_ bridge: XiaomiBluetoothBridge) {
        // Keep draining in-flight PCM before marking idle.
        DispatchQueue.main.async {
            self.isStreaming = false
            self.isVoiceActive = false
        }
    }

    func bluetoothBridge(_ bridge: XiaomiBluetoothBridge, didDecode samples: [Int16]) {
        audioBatches += 1
        audioSampleCount += samples.count
        audioOutput.enqueue(samples: samples)
        if audioBatches == 1 || audioBatches % 20 == 0 {
            let batches = audioBatches
            let total = audioSampleCount
            DispatchQueue.main.async { self.audioStats = "音频: \(batches) 批 / \(total) 样本" }
        }
    }

    func bluetoothBridge(_ bridge: XiaomiBluetoothBridge, didUpdateBatteryLevel level: Int?) {}

    func bluetoothBridge(_ bridge: XiaomiBluetoothBridge, didIdentifyRemoteModel model: XiaomiRemoteModel) {
        guard let identifier = bridge.deviceIdentifier else { return }
        UserDefaults.standard.set(identifier.uuidString, forKey: Self.deviceIdentifierKey)
        // Persist a discovered remote so subsequent launches use the
        // saved-target path with bounded automatic reconnection.
    }

    func bluetoothBridge(_ bridge: XiaomiBluetoothBridge, didUpdatePowerState state: RemotePowerState?) {}

    func bluetoothBridgeDeviceNameDidChange(_ bridge: XiaomiBluetoothBridge) {}
}
