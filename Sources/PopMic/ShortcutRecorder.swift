import AppKit
import CoreGraphics

/// Records one key combination by installing a temporary consuming tap.
/// The captured keystroke is swallowed so it does not reach the system.
final class ShortcutRecorder {
    struct Recording {
        let keyCode: UInt16
        let modifiers: CGEventFlags
        let label: String
    }

    var onRecorded: ((Recording) -> Void)?
    var onCancelled: (() -> Void)?

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private let thread = RecorderThread()
    private var modifierOnlyKeyCode: UInt16?
    private var modifierOnlyStart: TimeInterval = 0
    private var didFinish = false

    var isRecording: Bool { tap != nil }

    @discardableResult
    func start() -> Bool {
        guard tap == nil else { return true }
        guard CGPreflightListenEventAccess() else { return false }
        didFinish = false
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
            | CGEventMask(1 << CGEventType.flagsChanged.rawValue)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: recorderCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            return false
        }
        self.tap = tap
        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            CFMachPortInvalidate(tap)
            self.tap = nil
            return false
        }
        self.source = source
        thread.start(source: source, tap: tap)
        return true
    }

    func cancel() {
        guard tap != nil else { return }
        stop()
        DispatchQueue.main.async { self.onCancelled?() }
    }

    fileprivate func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            return Unmanaged.passUnretained(event)
        }
        if event.getIntegerValueField(.eventSourceUserData) == QuickActionBinding.syntheticMarker {
            return Unmanaged.passUnretained(event)
        }

        let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
        let flags = event.flags

        if type == .flagsChanged {
            // A lone modifier: record it as its own shortcut when released.
            let isPressed = Self.isModifierPressed(keyCode: keyCode, flags: flags)
            if isPressed {
                modifierOnlyKeyCode = keyCode
                modifierOnlyStart = ProcessInfo.processInfo.systemUptime
            } else if modifierOnlyKeyCode == keyCode {
                let held = ProcessInfo.processInfo.systemUptime - modifierOnlyStart
                modifierOnlyKeyCode = nil
                if held < 2.0 {
                    let label = Self.modifierLabel(keyCode: keyCode)
                    finish(Recording(keyCode: keyCode, modifiers: flags, label: label))
                    return nil
                }
            }
            return nil // swallow modifier events while recording
        }

        guard type == .keyDown else { return Unmanaged.passUnretained(event) }
        guard !Self.isRepeat(event) else { return nil }

        let label = Self.label(keyCode: keyCode, flags: flags)
        finish(Recording(keyCode: keyCode, modifiers: flags, label: label))
        return nil
    }

    private func finish(_ recording: Recording) {
        guard !didFinish else { return }
        didFinish = true
        stop()
        DispatchQueue.main.async { self.onRecorded?(recording) }
    }

    private func stop() {
        thread.stop()
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        tap = nil
        source = nil
    }

    // MARK: - Labels

    static func label(keyCode: UInt16, flags: CGEventFlags) -> String {
        var parts: [String] = []
        if flags.contains(.maskControl) { parts.append("⌃") }
        if flags.contains(.maskAlternate) { parts.append("⌥") }
        if flags.contains(.maskShift) { parts.append("⇧") }
        if flags.contains(.maskCommand) { parts.append("⌘") }
        parts.append(keyName(keyCode))
        return parts.joined()
    }

    static func modifierLabel(keyCode: UInt16) -> String {
        switch keyCode {
        case 55, 54: return "⌘"
        case 58, 61: return "⌥"
        case 59, 62: return "⌃"
        case 56, 60: return "⇧"
        case 63: return "Fn"
        default: return "?"
        }
    }

    static func keyName(_ keyCode: UInt16) -> String {
        let map: [UInt16: String] = [
            0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X",
            8: "C", 9: "V", 11: "B", 12: "Q", 13: "W", 14: "E", 15: "R",
            16: "Y", 17: "T", 18: "1", 19: "2", 20: "3", 21: "4", 22: "6",
            23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0",
            30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 37: "L",
            38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",", 44: "/",
            45: "N", 46: "M", 47: ".", 48: "⇥", 49: "Space", 50: "`",
            36: "↩", 51: "⌫", 53: "⎋", 117: "⌦",
            123: "←", 124: "→", 125: "↓", 126: "↑",
            115: "↖", 119: "↘", 116: "⇞", 121: "⇟",
        ]
        if let name = map[keyCode] { return name }
        if keyCode >= 122 && keyCode <= 129 { return "F\(keyCode - 121)" }
        if keyCode >= 96 && keyCode <= 99 { return "F\(keyCode - 95)" }
        if keyCode >= 100 && keyCode <= 103 { return "F\(keyCode - 91)" }
        return "Key\(keyCode)"
    }

    static func isModifierPressed(keyCode: UInt16, flags: CGEventFlags) -> Bool {
        switch keyCode {
        case 55, 54: return flags.contains(.maskCommand)
        case 58, 61: return flags.contains(.maskAlternate)
        case 59, 62: return flags.contains(.maskControl)
        case 56, 60: return flags.contains(.maskShift)
        case 63: return flags.contains(.maskSecondaryFn)
        default: return true
        }
    }

    static func isRepeat(_ event: CGEvent) -> Bool {
        event.getIntegerValueField(.keyboardEventAutorepeat) != 0
    }
}

private func recorderCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    return Unmanaged<ShortcutRecorder>.fromOpaque(userInfo)
        .takeUnretainedValue()
        .handle(type: type, event: event)
}

private final class RecorderThread {
    private var thread: Thread?
    private var runLoop: CFRunLoop?
    private let ready = DispatchSemaphore(value: 0)

    func start(source: CFRunLoopSource, tap: CFMachPort) {
        let thread = Thread { [weak self] in
            guard let self else { return }
            self.runLoop = CFRunLoopGetCurrent()
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            self.ready.signal()
            let timer = CFRunLoopTimerCreateWithHandler(
                kCFAllocatorDefault,
                CFAbsoluteTimeGetCurrent() + 3600,
                3600,
                0, 0
            ) { _ in }
            CFRunLoopAddTimer(CFRunLoopGetCurrent(), timer, .commonModes)
            CFRunLoopRun()
        }
        thread.name = "popmic.recorder"
        thread.qualityOfService = .userInteractive
        self.thread = thread
        thread.start()
        _ = ready.wait(timeout: .now() + 1)
    }

    func stop() {
        if let runLoop {
            CFRunLoopStop(runLoop)
            CFRunLoopWakeUp(runLoop)
        }
        runLoop = nil
        thread = nil
    }
}
