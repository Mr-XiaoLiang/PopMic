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

/// System actions expressed as the standard F1-F12 function row.
/// These are real keyboard keys, so macOS handles them natively.
enum SystemActionKind: String, Codable, CaseIterable, Identifiable {
    case none
    case f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12

    var id: String { rawValue }

    static var selectableCases: [SystemActionKind] { allCases }

    /// macOS virtual key code for F1-F12.
    var keyCode: UInt16? {
        switch self {
        case .none: return nil
        case .f1: return 122
        case .f2: return 120
        case .f3: return 99
        case .f4: return 118
        case .f5: return 96
        case .f6: return 97
        case .f7: return 98
        case .f8: return 100
        case .f9: return 101
        case .f10: return 109
        case .f11: return 103
        case .f12: return 111
        }
    }

    var title: String {
        switch self {
        case .none: return "无"
        case .f1: return "F1 屏幕亮度 −"
        case .f2: return "F2 屏幕亮度 +"
        case .f3: return "F3 调度中心"
        case .f4: return "F4 启动台"
        case .f5: return "F5 键盘亮度 −"
        case .f6: return "F6 键盘亮度 +"
        case .f7: return "F7 上一曲"
        case .f8: return "F8 播放 / 暂停"
        case .f9: return "F9 下一曲"
        case .f10: return "F10 静音"
        case .f11: return "F11 显示桌面"
        case .f12: return "F12 音量 +"
        }
    }

    var systemImage: String {
        switch self {
        case .none: return "minus"
        case .f1, .f2: return "sun.max"
        case .f3: return "rectangle.3.group"
        case .f4: return "square.grid.3x3"
        case .f5, .f6: return "keyboard"
        case .f7, .f9: return "forward.backward"
        case .f8: return "playpause"
        case .f10: return "speaker.slash"
        case .f11: return "menubar.dock.rectangle"
        case .f12: return "speaker.wave.3"
        }
    }
}

extension SystemActionKind {
    @MainActor
    func perform() {
        guard let keyCode else { return }
        // Send the bare function key; macOS maps it according to the user's
        // "Use F1, F2 as standard function keys" setting.
        QuickActionBinding.postSymbolic(
            keyCode: keyCode,
            modifierFlags: [],
            keyFlags: [],
            modifierKeyCodes: []
        )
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
            return appDisplayName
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

    /// The app's official display name, localized to the user's language.
    /// The filename is not authoritative: bundles can set CFBundleDisplayName
    /// and ship localized InfoPlist.strings (e.g. zh_CN.lproj).
    var appDisplayName: String {
        guard !appPath.isEmpty else { return "未选择 App" }
        let bundle = Bundle(path: appPath)
        let localized = bundle?.localizedInfoDictionary
        if let name = (localized?["CFBundleDisplayName"] as? String)
            ?? (localized?["CFBundleName"] as? String), !name.isEmpty {
            return name
        }
        if let name = (bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String), !name.isEmpty {
            return name
        }
        // Last resort for a bundle with no Info.plist (or a plain file).
        return URL(fileURLWithPath: appPath).deletingPathExtension().lastPathComponent
    }

    /// The real application icon, when this binding launches an App.
    /// NSWorkspace returns a full-color icon — it must be drawn as-is, not as
    /// a tinted template, or it collapses into a solid square.
    @MainActor
    func applicationIcon() -> NSImage? {
        guard kind == .launchApp, !appPath.isEmpty else { return nil }
        return NSWorkspace.shared.icon(forFile: appPath)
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


