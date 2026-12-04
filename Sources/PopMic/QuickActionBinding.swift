import AppKit
import CoreGraphics
import Foundation

/// What a radial direction does when triggered.
enum QuickActionKind: String, Codable, CaseIterable, Identifiable {
    case none
    case appSwitcher
    case launchApp
    case keyShortcut
    case systemAction
    case openURL

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "无"
        case .appSwitcher: return "应用切换器"
        case .launchApp: return "启动 App"
        case .keyShortcut: return "键盘快捷键"
        case .systemAction: return "系统操作"
        case .openURL: return "打开网址"
        }
    }
}

/// Built-in system actions that do not need a recorded shortcut.
enum SystemActionKind: String, Codable, CaseIterable, Identifiable {
    case none
    case missionControl
    case appExpose
    case showDesktop
    case screenshot
    case lockScreen
    case sleep
    case volumeUp
    case volumeDown
    case mute
    case playPause
    case nextTrack
    case previousTrack

    var id: String { rawValue }

    /// Volume keys stay on the remote's native hardware buttons; they do not
    /// need a radial slot. Keep the cases for decoding old data but hide them.
    static var selectableCases: [SystemActionKind] {
        allCases.filter { $0 != .volumeUp && $0 != .volumeDown && $0 != .mute }
    }

    var title: String {
        switch self {
        case .none: return "无"
        case .missionControl: return "调度中心"
        case .appExpose: return "显示所有窗口"
        case .showDesktop: return "显示桌面"
        case .screenshot: return "截图"
        case .lockScreen: return "锁定屏幕"
        case .sleep: return "睡眠"
        case .volumeUp: return "音量 +"
        case .volumeDown: return "音量 −"
        case .mute: return "静音"
        case .playPause: return "播放 / 暂停"
        case .nextTrack: return "下一曲"
        case .previousTrack: return "上一曲"
        }
    }

    var systemImage: String {
        switch self {
        case .none: return "minus"
        case .missionControl: return "rectangle.3.group"
        case .appExpose: return "rectangle.split.3x1"
        case .showDesktop: return "menubar.dock.rectangle"
        case .screenshot: return "camera.viewfinder"
        case .lockScreen: return "lock.fill"
        case .sleep: return "moon.zzz.fill"
        case .volumeUp: return "speaker.plus.fill"
        case .volumeDown: return "speaker.minus.fill"
        case .mute: return "speaker.slash.fill"
        case .playPause: return "playpause.fill"
        case .nextTrack: return "forward.fill"
        case .previousTrack: return "backward.fill"
        }
    }

    /// Media keys are delivered as systemDefined events.
    var mediaKeyType: Int? {
        switch self {
        case .volumeUp: return 0
        case .volumeDown: return 1
        case .mute: return 7
        case .playPause: return 16
        case .nextTrack: return 17
        case .previousTrack: return 18
        default: return nil
        }
    }
}

/// One radial direction's binding. Each direction stores its own target.
struct QuickActionBinding: Codable, Equatable {
    var kind: QuickActionKind = .none
    var appPath: String = ""
    var keyCode: UInt16 = 0
    var modifiers: UInt64 = 0
    var keyLabel: String = ""
    var systemAction: SystemActionKind = .none
    var urlString: String = ""

    static let empty = QuickActionBinding()

    var title: String {
        switch kind {
        case .none:
            return "无"
        case .appSwitcher:
            return "应用切换器"
        case .launchApp:
            return appPath.isEmpty ? "未选择 App" : (appPath as NSString).lastPathComponent
        case .keyShortcut:
            return keyLabel.isEmpty ? "未录制" : keyLabel
        case .systemAction:
            return systemAction.title
        case .openURL:
            return urlString.isEmpty ? "未设置网址" : urlString
        }
    }

    var systemImage: String {
        switch kind {
        case .none: return "minus"
        case .appSwitcher: return "rectangle.on.rectangle"
        case .launchApp: return "app.fill"
        case .keyShortcut: return "command"
        case .systemAction: return systemAction.systemImage
        case .openURL: return "link"
        }
    }

    var isConfigured: Bool {
        switch kind {
        case .none: return false
        case .appSwitcher: return true
        case .launchApp: return !appPath.isEmpty
        case .keyShortcut: return !keyLabel.isEmpty
        case .systemAction: return systemAction != .none
        case .openURL: return !urlString.isEmpty
        }
    }

    @MainActor
    func perform() {
        switch kind {
        case .none:
            break
        case .appSwitcher:
            // Focus restoration is handled by the coordinator before this runs.
            AppSwitcherSession.shared.begin()
        case .launchApp:
            launchApp()
        case .keyShortcut:
            Self.postKey(keyCode: keyCode, flags: CGEventFlags(rawValue: modifiers))
        case .systemAction:
            systemAction.perform()
        case .openURL:
            if let url = URL(string: urlString) {
                NSWorkspace.shared.open(url)
            }
        }
    }

    private func launchApp() {
        guard !appPath.isEmpty else { return }
        let url = URL(fileURLWithPath: appPath)
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration, completionHandler: nil)
    }

    /// Posts a key combination the way a real keyboard does it: modifiers are
    /// pressed first, the key is held briefly, then modifiers are released in
    /// reverse order. Setting `flags` alone is silently dropped by WindowServer
    /// for symbolic shortcuts such as Control-Up or Command-Shift-3.
    static func postKey(keyCode: UInt16, flags: CGEventFlags) {
        let modifiers = modifierKeyCodes(for: flags)
        var active: CGEventFlags = []
        for (index, modifier) in modifiers.enumerated() {
            active.insert(Self.flag(for: modifier))
            postRaw(keyCode: modifier, down: true, flags: active)
            if index < modifiers.count - 1 { usleep(12_000) }
        }
        usleep(12_000)
        let effective = active.union(flags)
        postRaw(keyCode: keyCode, down: true, flags: effective)
        usleep(25_000)
        postRaw(keyCode: keyCode, down: false, flags: effective)
        usleep(12_000)
        for modifier in modifiers.reversed() {
            active.remove(Self.flag(for: modifier))
            postRaw(keyCode: modifier, down: false, flags: active)
        }
    }

    /// Like `postKey`, but with extra key-intrinsic flags. Arrow keys on a real
    /// keyboard always carry SecondaryFn | NumericPad; Control-Up needs them.
    static func postSymbolic(
        keyCode: UInt16,
        modifierFlags: CGEventFlags,
        keyFlags: CGEventFlags,
        modifierKeyCodes: [CGKeyCode]
    ) {
        var active: CGEventFlags = []
        for (index, modifier) in modifierKeyCodes.enumerated() {
            active.insert(Self.flag(for: modifier))
            postRaw(keyCode: modifier, down: true, flags: active)
            if index < modifierKeyCodes.count - 1 { usleep(12_000) }
        }
        usleep(12_000)
        let effective = active.union(keyFlags)
        postRaw(keyCode: keyCode, down: true, flags: effective)
        usleep(25_000)
        postRaw(keyCode: keyCode, down: false, flags: effective)
        usleep(12_000)
        for modifier in modifierKeyCodes.reversed() {
            active.remove(Self.flag(for: modifier))
            postRaw(keyCode: modifier, down: false, flags: active)
        }
    }

    static func postRaw(keyCode: CGKeyCode, down: Bool, flags: CGEventFlags) {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: down) else {
            return
        }
        event.flags = flags
        event.setIntegerValueField(.eventSourceUserData, value: syntheticMarker)
        event.post(tap: .cghidEventTap)
    }

    private static func modifierKeyCodes(for flags: CGEventFlags) -> [CGKeyCode] {
        var codes: [CGKeyCode] = []
        if flags.contains(.maskControl) { codes.append(59) }
        if flags.contains(.maskAlternate) { codes.append(58) }
        if flags.contains(.maskShift) { codes.append(56) }
        if flags.contains(.maskCommand) { codes.append(55) }
        return codes
    }

    private static func flag(for keyCode: CGKeyCode) -> CGEventFlags {
        switch keyCode {
        case 55, 54: return .maskCommand
        case 56, 60: return .maskShift
        case 58, 61: return .maskAlternate
        case 59, 62: return .maskControl
        default: return []
        }
    }

    static let syntheticMarker: Int64 = 0x504F_504D // 'POPM'
}

extension SystemActionKind {
    @MainActor
    func perform() {
        if let mediaKeyType {
            Self.postMediaKey(mediaKeyType)
            return
        }
        switch self {
        case .missionControl:
            // Launching Mission Control directly is far more reliable than
            // synthesizing Control-Up, which depends on the user's shortcut.
            let path = "/System/Applications/Mission Control.app"
            if FileManager.default.fileExists(atPath: path) {
                NSWorkspace.shared.open(URL(fileURLWithPath: path))
            } else {
                Self.run("/usr/bin/open", ["-b", "com.apple.exposelauncher"])
            }
        case .appExpose:
            // App Exposé has no launchable bundle; fall back to Control-Down.
            QuickActionBinding.postSymbolic(
                keyCode: 125,
                modifierFlags: .maskControl,
                keyFlags: [.maskSecondaryFn, .maskNumericPad],
                modifierKeyCodes: [59]
            )
        case .showDesktop:
            // Ask System Events to send F11 with the Fn layer, which is how
            // "Show Desktop" is bound by default.
            Self.run("/usr/bin/osascript", [
                "-e",
                "tell application \"System Events\" to key code 103 using {function down}",
            ])
        case .screenshot:
            // screencapture writes a full-screen shot to the Desktop.
            Self.run("/usr/sbin/screencapture", ["-x"])
        case .lockScreen:
            QuickActionBinding.postSymbolic(
                keyCode: 12,
                modifierFlags: [.maskControl, .maskCommand],
                keyFlags: [],
                modifierKeyCodes: [59, 55]
            )
        case .sleep:
            Self.run("/usr/bin/pmset", ["sleepnow"])
        default:
            break
        }
    }

    static func run(_ path: String, _ arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        try? process.run()
    }

    static func postMediaKey(_ keyType: Int) {
        for isDown in [true, false] {
            let flags = (isDown ? 0xA : 0xB) << 16
            let data1 = flags | keyType
            guard let event = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: [],
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            ) else { continue }
            event.cgEvent?.post(tap: .cghidEventTap)
        }
    }
}
