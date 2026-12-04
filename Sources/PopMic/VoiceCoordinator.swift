import AppKit
import Combine
import Foundation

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
    @Published private(set) var quickMenuEnabled: Bool {
        didSet { UserDefaults.standard.set(quickMenuEnabled, forKey: Self.quickMenuKey) }
    }
    @Published private(set) var keyMonitorEnabled: Bool {
        didSet { UserDefaults.standard.set(keyMonitorEnabled, forKey: Self.keyMonitorKey) }
    }
    @Published private(set) var lastKeyEventText: String = "尚无按键事件"
    @Published private(set) var lastGestureText: String = "—"
    @Published private(set) var keyMonitorStatus: String = "未启动"
    @Published private(set) var mappingDiagnostics: String = "—"
    @Published private(set) var radialBindings: [QuickActionBinding] {
        didSet { persistBindings() }
    }

    private static let audioDeviceKey = "popmic.audioDeviceUID"
    private static let mappingKey = "popmic.mappingEnabled"
    private static let quickMenuKey = "popmic.quickMenuEnabled"
    private static let keyMonitorKey = "popmic.keyMonitorEnabled"
    private static let radialKey = "popmic.radialBindings"
    private static let deviceIdentifierKey = "popmic.deviceIdentifier"
    private static let defaultAudioUID = "MiRemoteV2ch_UID"

    private let audioOutput = VirtualAudioOutput()
    private var bridge: XiaomiBluetoothBridge?
    private let voiceMapper = RemoteVoiceFunctionMapper()
    private var isVoiceActive = false
    private var audioBatches = 0
    private var audioSampleCount = 0
    private let powerHotKey = PowerKeyHotKey()
    private let quickMenu = QuickActionPanelController()
    private let keyMonitor = KeyEventMonitor()
    private let shortcutRecorder = ShortcutRecorder()
    private let hidBackMonitor = HIDBackKeyMonitor()
    private var frontmostBeforeDisc: NSRunningApplication?
    private var wakeObserver: NSObjectProtocol?
    private var sleepObserver: NSObjectProtocol?

    override init() {
        audioDeviceUID = UserDefaults.standard.string(forKey: Self.audioDeviceKey) ?? Self.defaultAudioUID
        if UserDefaults.standard.object(forKey: Self.mappingKey) == nil {
            mappingEnabled = true
        } else {
            mappingEnabled = UserDefaults.standard.bool(forKey: Self.mappingKey)
        }
        if UserDefaults.standard.object(forKey: Self.quickMenuKey) == nil {
            quickMenuEnabled = true
        } else {
            quickMenuEnabled = UserDefaults.standard.bool(forKey: Self.quickMenuKey)
        }
        if UserDefaults.standard.object(forKey: Self.keyMonitorKey) == nil {
            keyMonitorEnabled = true
        } else {
            keyMonitorEnabled = UserDefaults.standard.bool(forKey: Self.keyMonitorKey)
        }
        radialBindings = Self.loadBindings()
        super.init()
        audioOutput.onError = { [weak self] message in
            self?.connectionText = "音频错误: \(message)"
        }
        quickMenu.onSelect = { [weak self] binding in
            guard let self else { return }
            MainActor.assumeIsolated { self.performBinding(binding) }
        }
        configureAudio()
        applyMapping()
        startBridge()
    }

    /// Called after the app has finished launching, when the Carbon event
    /// target is fully live.
    func activate() {
        applyQuickMenu()
        configureKeyMonitor()
        configureHIDBackMonitor()
        observeSleepWake()
        requestPermissionsIfNeeded()
    }

    private func configureHIDBackMonitor() {
        hidBackMonitor.onBackPressed = { [weak self] in
            self?.lastKeyEventText = "HID back (0xF1) pressed → Backspace"
            // macOS has no native event for 0xF1, so emit Backspace here.
            QuickActionBinding.postKey(keyCode: 51, flags: [])
        }
        hidBackMonitor.start()
    }

    private func requestPermissionsIfNeeded() {
        if !AXIsProcessTrusted() {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
            _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
        }
        if !CGPreflightListenEventAccess() {
            _ = CGRequestListenEventAccess()
        }
    }

    private func observeSleepWake() {
        guard wakeObserver == nil else { return }
        let center = NSWorkspace.shared.notificationCenter
        wakeObserver = center.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleSystemWake()
        }
        sleepObserver = center.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.quickMenu.hide()
        }
    }

    /// After sleep the remote's BLE link and the IOKit key mapping are often
    /// stale even though the system still reports "connected". Rebuild both.
    private func handleSystemWake() {
        AppLogger.shared.write("SYSTEM WAKE restoring mapping and bridge")
        if mappingEnabled {
            applyMapping()
        }
        // Carbon hot keys do not survive sleep; re-register from scratch.
        if quickMenuEnabled {
            powerHotKey.stop()
            applyQuickMenu()
        }
        // Give the Bluetooth stack a moment to settle before rebuilding.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            guard let self else { return }
            let savedID = UserDefaults.standard.string(forKey: Self.deviceIdentifierKey)
                .flatMap(UUID.init(uuidString:))
            self.createBridge(targetIdentifier: savedID)
        }
    }

    func setKeyMonitorEnabled(_ enabled: Bool) {
        keyMonitorEnabled = enabled
        configureKeyMonitor()
    }

    private func configureKeyMonitor() {
        keyMonitor.onEvent = { [weak self] event in
            let typeName: String
            switch event.type {
            case .keyDown: typeName = "down"
            case .keyUp: typeName = "up"
            case .flagsChanged: typeName = "flags"
            default: typeName = "other"
            }
            self?.lastKeyEventText =
                "\(typeName) key=\(event.keyCode) flags=0x\(String(event.flags.rawValue, radix: 16))"
        }
        keyMonitor.onDoubleTap = { [weak self] keyCode in
            self?.lastGestureText = "双击 key=\(keyCode)"
        }
        keyMonitor.onLongPress = { [weak self] keyCode in
            self?.lastGestureText = "长按 key=\(keyCode)"
        }
        keyMonitor.onSystemDefined = { [weak self] keyType, data1 in
            self?.lastKeyEventText = "systemDefined keyType=\(keyType) data1=0x\(String(data1, radix: 16))"
        }
        if keyMonitorEnabled {
            let started = keyMonitor.start()
            if started {
                keyMonitorStatus = "运行中 (session tap)"
            } else {
                keyMonitorStatus = "启动失败: \(keyMonitor.lastFailureReason ?? "未知")"
            }
        } else {
            keyMonitor.stop()
            keyMonitorStatus = "已关闭"
        }
    }

    var inputMonitoringGranted: Bool { KeyEventMonitor.inputMonitoringGranted }
    var accessibilityGranted: Bool { AXIsProcessTrusted() }

    func openInputMonitoringSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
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

    /// Manual retry, useful after granting permissions or reconnecting the remote.
    func reapplyMapping() {
        applyMapping()
    }

    func setQuickMenuEnabled(_ enabled: Bool) {
        quickMenuEnabled = enabled
        applyQuickMenu()
    }

    private func configureAudio() {
        _ = audioOutput.selectDevice(uid: audioDeviceUID)
    }

    private func applyQuickMenu() {
        if quickMenuEnabled && mappingEnabled {
            powerHotKey.onPressed = { [weak self] in
                guard let self else { return }
                if !self.quickMenu.isVisible {
                    self.frontmostBeforeDisc = NSWorkspace.shared.frontmostApplication
                }
                self.quickMenu.toggle(bindings: self.radialBindings)
            }
            _ = powerHotKey.start()
        } else {
            powerHotKey.stop()
            quickMenu.hide()
        }
    }

    func setRadialBinding(_ binding: QuickActionBinding, forDirection index: Int) {
        guard radialBindings.indices.contains(index) else { return }
        var updated = radialBindings
        updated[index] = binding
        radialBindings = updated
    }

    func startRecordingShortcut(
        onRecord: @escaping (ShortcutRecorder.Recording) -> Void,
        onCancel: @escaping () -> Void
    ) {
        shortcutRecorder.onRecorded = onRecord
        shortcutRecorder.onCancelled = onCancel
        if !shortcutRecorder.start() {
            connectionText = "无法录制快捷键：请授予输入监控权限"
            onCancel()
        }
    }

    func cancelRecordingShortcut() {
        shortcutRecorder.cancel()
    }

    func chooseApp(forDirection index: Int) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        var binding = radialBindings[index]
        binding.kind = .launchApp
        binding.appPath = url.path
        setRadialBinding(binding, forDirection: index)
    }

    @MainActor
    private func performBinding(_ binding: QuickActionBinding) {
        if binding.kind == .appSwitcher {
            // Return focus to the app the user was in, otherwise Command-Tab
            // starts from PopMic and the switcher behaves unpredictably.
            let target = frontmostBeforeDisc
            target?.activate(options: [])
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                AppSwitcherSession.shared.begin()
            }
            return
        }
        binding.perform()
    }

    private func injectKey(_ code: CGKeyCode, flags: CGEventFlags) {
        QuickActionBinding.postKey(keyCode: code, flags: flags)
    }

    /// Five slots: 0-3 are up/right/down/left, 4 is the center button.
    private static func loadBindings() -> [QuickActionBinding] {
        if let data = UserDefaults.standard.data(forKey: Self.radialKey),
           let decoded = try? JSONDecoder().decode([QuickActionBinding].self, from: data) {
            if decoded.count == 5 { return decoded }
            if decoded.count == 4 { return decoded + [.empty] }
        }
        return Array(repeating: QuickActionBinding.empty, count: 5)
    }

    private func persistBindings() {
        if let data = try? JSONEncoder().encode(radialBindings) {
            UserDefaults.standard.set(data, forKey: Self.radialKey)
        }
    }

    private func applyMapping() {
        if mappingEnabled {
            let ok = voiceMapper.apply(
                suppressPowerKey: true,
                neutralizeVoiceKey: false,
                preservePowerKeyMapping: false,
                mapBackKey: true,
                mapTVToF20: true
            )
            if !ok {
                connectionText = "映射失败：请授予输入监控权限并重启"
            }
            mappingDiagnostics = voiceMapper.currentMappingSummary()
            writeDiagnosticLog(
                "applyMapping ok=\(ok) inputMonitor=\(KeyEventMonitor.inputMonitoringGranted) "
                + "accessibility=\(AXIsProcessTrusted())\n\(mappingDiagnostics)"
            )
        } else {
            voiceMapper.restore()
            mappingDiagnostics = "已关闭"
            writeDiagnosticLog("applyMapping disabled (restored)")
        }
    }

    /// Writes a small diagnostic log the user can read without a debugger.
    private func writeDiagnosticLog(_ text: String) {
        let line = "[\(Date())] \(text)\n"
        let path = "/tmp/popmic-diagnostics.log"
        if let handle = FileHandle(forWritingAtPath: path) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            handle.closeFile()
        } else {
            try? line.write(toFile: path, atomically: true, encoding: .utf8)
        }
    }

    var mappingDiagnosticsPath: String { "/tmp/popmic-diagnostics.log" }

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
        // A stale CentralManager/Peripheral can report "ready" while the link is
        // dead (typical after sleep). Rebuilding the bridge is the only reliable
        // reset, so both manual reconnect and wake recovery use this path.
        let savedID = UserDefaults.standard.string(forKey: Self.deviceIdentifierKey)
            .flatMap(UUID.init(uuidString:))
        createBridge(targetIdentifier: savedID)
    }

    func stop() {
        let center = NSWorkspace.shared.notificationCenter
        if let wakeObserver { center.removeObserver(wakeObserver) }
        if let sleepObserver { center.removeObserver(sleepObserver) }
        wakeObserver = nil
        sleepObserver = nil
        powerHotKey.stop()
        quickMenu.hide()
        keyMonitor.stop()
        hidBackMonitor.stop()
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
