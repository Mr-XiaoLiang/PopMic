import AppKit
import Combine
import Foundation

/// Coordinates BLE voice bridge, virtual audio output, and HID key mapping.
final class VoiceCoordinator: NSObject, ObservableObject, XiaomiBluetoothBridgeDelegate {
    @Published private(set) var connectionText = LocalizedMessage("common.status.stopped")
    @Published private(set) var isStreaming = false
    @Published private(set) var audioStats = LocalizedMessage("diagnostics.audio.stats", arguments: ["0", "0"])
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
    @Published private(set) var lastKeyEventText = LocalizedMessage("diagnostics.no_key_events")
    @Published private(set) var lastGestureText = LocalizedMessage("common.dash")
    @Published private(set) var keyMonitorStatus = LocalizedMessage("diagnostics.monitor.stopped")
    @Published private(set) var lastMappingApplyTime: Date?
    @Published private(set) var lastMappingApplySucceeded = false
    @Published private(set) var radialBindings: [QuickActionBinding] {
        didSet { persistBindings() }
    }
    @Published private(set) var keyMappings: [KeyMapping] {
        didSet { persistKeyMappings() }
    }

    private static let audioDeviceKey = "popmic.audioDeviceUID"
    private static let mappingKey = "popmic.mappingEnabled"
    private static let quickMenuKey = "popmic.quickMenuEnabled"
    private static let keyMonitorKey = "popmic.keyMonitorEnabled"
    private static let radialKey = "popmic.radialBindings"
    private static let keyMappingsKey = "popmic.keyMappings"
    private static let deviceIdentifierKey = "popmic.deviceIdentifier"
    private static let defaultAudioUID = "MiRemoteV2ch_UID"

    private let audioOutput = VirtualAudioOutput()
    private var bridge: XiaomiBluetoothBridge?
    private let keyMappingEngine = KeyMappingEngine()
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
        // Off by default: a global event tap for every keystroke is the largest
        // CPU cost while idle. The user enables it from Diagnostics when needed.
        if UserDefaults.standard.object(forKey: Self.keyMonitorKey) == nil {
            keyMonitorEnabled = false
        } else {
            keyMonitorEnabled = UserDefaults.standard.bool(forKey: Self.keyMonitorKey)
        }
        radialBindings = Self.loadBindings()
        keyMappings = Self.loadKeyMappings()
        super.init()
        audioOutput.onError = { [weak self] message in
            self?.connectionText = LocalizedMessage("error.audio", arguments: [message])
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
            guard let self else { return }
            let target = self.keyMappings.first { $0.remote == .back }?.targetUsage
            self.writeDiagnosticLog(
                "HID back fired (raw 0xF1) target=\(KeyboardTarget.label(for: target))"
            )
            guard let target, let keyCode = KeyboardTarget.keyCode(forHIDUsage: target) else {
                // Passthrough: 0xF1 has no native event, so do nothing.
                return
            }
            self.lastKeyEventText = LocalizedMessage("diagnostics.back_key", arguments: [KeyboardTarget.label(for: target)])
            QuickActionBinding.postKey(keyCode: keyCode, flags: [])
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
        // A stale audio engine cannot survive sleep reliably; release it and
        // let the next voice session start a fresh one.
        audioOutput.suspend()

        // HID services re-enumerate after wake and drop their UserKeyMapping.
        // Writing immediately fails because the service is not back yet, so
        // re-apply at two later points once enumeration has settled. Keep it
        // to two writes: hammering UserKeyMapping can stall HID reports.
        restoreMappingAfterWake()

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

    /// Re-applies the key mapping at two points after wake, so the write lands
    /// after the HID service has finished re-enumerating.
    private func restoreMappingAfterWake() {
        for delay in [2.0, 5.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.mappingEnabled else { return }
                // Go through applyMapping so the timestamp and success flag
                // shown in the menu and settings stay accurate.
                self.applyMapping()
                AppLogger.shared.write("WAKE applyMapping delay=\(delay)s")
            }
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
            self?.lastKeyEventText = LocalizedMessage(
                "common.raw",
                arguments: ["\(typeName) key=\(event.keyCode) flags=0x\(String(event.flags.rawValue, radix: 16))"]
            )
        }
        keyMonitor.onDoubleTap = { [weak self] keyCode in
            self?.lastGestureText = LocalizedMessage("diagnostics.double_tap", arguments: ["\(keyCode)"])
        }
        keyMonitor.onLongPress = { [weak self] keyCode in
            self?.lastGestureText = LocalizedMessage("diagnostics.long_press", arguments: ["\(keyCode)"])
        }
        keyMonitor.onSystemDefined = { [weak self] keyType, data1 in
            self?.lastKeyEventText = LocalizedMessage(
                "common.raw",
                arguments: ["systemDefined keyType=\(keyType) data1=0x\(String(data1, radix: 16))"]
            )
        }
        if keyMonitorEnabled {
            let started = keyMonitor.start()
            if started {
                keyMonitorStatus = LocalizedMessage("diagnostics.monitor.running")
            } else {
                keyMonitorStatus = LocalizedMessage("diagnostics.monitor.failed")
            }
        } else {
            keyMonitor.stop()
            keyMonitorStatus = LocalizedMessage("diagnostics.monitor.disabled")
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
            connectionText = LocalizedMessage("error.record_shortcut")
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
        switch binding.kind {
        case .keyShortcut, .systemAction, .appSwitcher:
            performKeyboardBinding(binding)
        default:
            binding.perform()
        }
    }

    /// Synthetic key events go to whatever window currently owns the keyboard.
    /// The disc no longer steals focus, so normally the frontmost app is still
    /// the one with the text field and the keys can be posted immediately. If
    /// PopMic itself is frontmost (its settings window is open), hand focus
    /// back to the app that was frontmost when the disc appeared and wait for
    /// the switch before posting.
    @MainActor
    private func performKeyboardBinding(_ binding: QuickActionBinding) {
        let selfPID = ProcessInfo.processInfo.processIdentifier
        // An accessory app is not always reported as frontmost, so also check
        // whether one of our own windows currently owns the keyboard.
        let ownsKeyboard = NSApp.keyWindow != nil
            || NSWorkspace.shared.frontmostApplication?.processIdentifier == selfPID
        guard ownsKeyboard,
              let target = frontmostBeforeDisc,
              target.processIdentifier != selfPID,
              !target.isTerminated else {
            binding.perform()
            return
        }
        target.activate(options: [])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            MainActor.assumeIsolated { binding.perform() }
        }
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
            let ok = keyMappingEngine.apply(keyMappings)
            lastMappingApplyTime = Date()
            lastMappingApplySucceeded = ok
            if !ok {
                connectionText = LocalizedMessage("error.mapping")
            }
            let summary = keyMappings
                .map { "\($0.remote.displayName) → \(KeyboardTarget.label(for: $0.targetUsage))" }
                .joined(separator: "\n")
            writeDiagnosticLog(
                "applyMapping ok=\(ok) inputMonitor=\(KeyEventMonitor.inputMonitoringGranted) "
                + "accessibility=\(AXIsProcessTrusted())\n\(summary)"
            )
        } else {
            keyMappingEngine.restore()
            writeDiagnosticLog("applyMapping disabled (restored)")
        }
    }

    /// Manual re-apply, useful when a wake or device reconnect dropped the mapping.
    func reapplyMapping() {
        applyMapping()
    }

    func setKeyMapping(_ mapping: KeyMapping) {
        guard let index = keyMappings.firstIndex(where: { $0.remote == mapping.remote }) else { return }
        var updated = keyMappings
        updated[index] = mapping
        keyMappings = updated
        applyMapping()
    }

    private static func loadKeyMappings() -> [KeyMapping] {
        if let data = UserDefaults.standard.data(forKey: Self.keyMappingsKey),
           let decoded = try? JSONDecoder().decode([KeyMapping].self, from: data) {
            // Merge with defaults so newly added remote keys get an entry.
            var merged = decoded
            for fallback in KeyMappingEngine.defaults() where !merged.contains(where: { $0.remote == fallback.remote }) {
                merged.append(fallback)
            }
            return merged
        }
        return KeyMappingEngine.defaults()
    }

    private func persistKeyMappings() {
        if let data = try? JSONEncoder().encode(keyMappings) {
            UserDefaults.standard.set(data, forKey: Self.keyMappingsKey)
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
        keyMappingEngine.restore()
    }

    // MARK: - XiaomiBluetoothBridgeDelegate

    func bluetoothBridge(_ bridge: XiaomiBluetoothBridge, didChange state: BluetoothBridgeState) {
        DispatchQueue.main.async { self.connectionText = state.message }
    }

    func bluetoothBridgeDidStartVoice(_ bridge: XiaomiBluetoothBridge) {
        audioOutput.ensureRunning()
        DispatchQueue.main.async {
            self.isStreaming = true
            self.audioOutput.reset()
        }
    }

    func bluetoothBridgeDidStopVoice(_ bridge: XiaomiBluetoothBridge) {
        // Keep draining in-flight PCM before marking idle, then release the
        // audio engine so an idle app does not hold a running output unit.
        DispatchQueue.main.async {
            self.isStreaming = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self, !self.isStreaming else { return }
            self.audioOutput.suspend()
        }
    }

    func bluetoothBridge(_ bridge: XiaomiBluetoothBridge, didDecode samples: [Int16]) {
        audioBatches += 1
        audioSampleCount += samples.count
        audioOutput.enqueue(samples: samples)
        if audioBatches == 1 || audioBatches % 100 == 0 {
            let batches = audioBatches
            let total = audioSampleCount
            DispatchQueue.main.async { self.audioStats = LocalizedMessage("diagnostics.audio.stats", arguments: ["\(batches)", "\(total)"]) }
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
