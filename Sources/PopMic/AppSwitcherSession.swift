import AppKit
import CoreGraphics

/// Drives the native macOS Command-Tab switcher.
///
/// Entering holds Command down and sends one Tab so the switcher appears and
/// stays open. Each further trigger sends another Tab while Command is still
/// held, moving the highlight. OK releases Command to commit; Return/Escape
/// cancels. The session installs a consuming tap so remote keys drive the
/// switcher instead of leaking into the frontmost app.
final class AppSwitcherSession {
    static let shared = AppSwitcherSession()

    private let tabKey: CGKeyCode = 48
    private let leftKey: CGKeyCode = 123
    private let rightKey: CGKeyCode = 124
    private let upKey: CGKeyCode = 126
    private let downKey: CGKeyCode = 125
    private let returnKey: CGKeyCode = 36
    private let escapeKey: CGKeyCode = 53
    private let deleteKey: CGKeyCode = 51
    private let commandKey: CGKeyCode = 55
    private let optionKey: CGKeyCode = 58

    private(set) var isActive = false
    private var commandDown = false

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var thread: Thread?
    private var runLoop: CFRunLoop?
    private var timeoutWork: DispatchWorkItem?

    /// Fired when the session ends, so the UI can reflect state.
    var onStateChange: ((Bool) -> Void)?

    // MARK: - Lifecycle

    func toggle() {
        if isActive { confirm() } else { begin() }
    }

    func begin() {
        if isActive {
            advance(backward: false)
            return
        }
        isActive = true
        installTap()
        pressCommand()
        // The modifier state must settle before Tab arrives, otherwise macOS
        // 14/15 ignores the synthetic Command-Tab and never opens the switcher.
        // Run it asynchronously so the disc dismissal finishes first and the
        // main thread is not blocked.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            guard let self, self.isActive else { return }
            self.postTab(backward: false)
        }
        scheduleTimeout()
        DispatchQueue.main.async { self.onStateChange?(true) }
        AppLogger.shared.write("APP SWITCHER entered")
    }

    /// A repeat trigger while active advances the highlight.
    func advance(backward: Bool) {
        guard isActive else { return }
        sendTab(backward: backward)
        scheduleTimeout()
    }

    func confirm() {
        guard isActive else { return }
        // Option before releasing Command restores a minimized target window.
        postRaw(keyCode: optionKey, down: true)
        releaseCommand()
        postRaw(keyCode: optionKey, down: false)
        finish(reason: "confirmed")
    }

    func cancel() {
        guard isActive else { return }
        postRaw(keyCode: escapeKey, down: true)
        postRaw(keyCode: escapeKey, down: false)
        releaseCommand()
        finish(reason: "cancelled")
    }

    private func finish(reason: String) {
        isActive = false
        timeoutWork?.cancel()
        timeoutWork = nil
        removeTap()
        DispatchQueue.main.async { self.onStateChange?(false) }
        AppLogger.shared.write("APP SWITCHER ended reason=\(reason)")
    }

    // MARK: - Key handling

    /// Returns true when the session consumed the key.
    fileprivate func handle(keyCode: UInt16, flags: CGEventFlags) -> Bool {
        guard isActive else { return false }
        switch keyCode {
        case rightKey, tabKey:
            advance(backward: false)
            return true
        case leftKey:
            advance(backward: true)
            return true
        case returnKey:
            confirm()
            return true
        case escapeKey, deleteKey:
            cancel()
            return true
        case upKey, downKey:
            // Window layer: send Command-down/up to descend into windows.
            postRaw(keyCode: upKey, down: true, flags: .maskCommand)
            postRaw(keyCode: upKey, down: false, flags: .maskCommand)
            scheduleTimeout()
            return true
        default:
            // Any other key ends the session and does not run its own action.
            cancel()
            return true
        }
    }

    // MARK: - Key posting

    private func pressCommand() {
        guard !commandDown else { return }
        commandDown = true
        // Modifiers must be delivered as flagsChanged; a plain keyDown for a
        // modifier key does not keep Command "held" for WindowServer.
        postModifier(keyCode: commandKey, down: true, flags: .maskCommand)
    }

    private func releaseCommand() {
        guard commandDown else { return }
        commandDown = false
        postModifier(keyCode: commandKey, down: false, flags: [])
    }

    private func postModifier(keyCode: CGKeyCode, down: Bool, flags: CGEventFlags) {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: down) else {
            return
        }
        event.type = .flagsChanged
        event.flags = flags
        event.setIntegerValueField(.eventSourceUserData, value: QuickActionBinding.syntheticMarker)
        event.post(tap: .cghidEventTap)
    }

    private func sendTab(backward: Bool) {
        postTab(backward: backward)
    }

    /// Posts Tab down/up in two run-loop turns so the switcher registers the
    /// press before the release.
    private func postTab(backward: Bool) {
        let flags: CGEventFlags = backward ? [.maskCommand, .maskShift] : .maskCommand
        postRaw(keyCode: tabKey, down: true, flags: flags)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.025) { [weak self] in
            self?.postRaw(keyCode: self?.tabKey ?? 48, down: false, flags: flags)
        }
    }

    private func postRaw(keyCode: CGKeyCode, down: Bool, flags: CGEventFlags = []) {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: down) else {
            return
        }
        event.flags = flags
        event.setIntegerValueField(.eventSourceUserData, value: QuickActionBinding.syntheticMarker)
        event.post(tap: .cghidEventTap)
    }

    private func scheduleTimeout() {
        timeoutWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.cancel()
        }
        timeoutWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: work)
    }

    // MARK: - Consuming tap

    private func installTap() {
        guard tap == nil else { return }
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: switcherCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            AppLogger.shared.write("APP SWITCHER tap_create_failed")
            return
        }
        self.tap = tap
        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            CFMachPortInvalidate(tap)
            self.tap = nil
            return
        }
        self.source = source
        let thread = Thread { [weak self] in
            guard let self else { return }
            self.runLoop = CFRunLoopGetCurrent()
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            let timer = CFRunLoopTimerCreateWithHandler(
                kCFAllocatorDefault,
                CFAbsoluteTimeGetCurrent() + 3600,
                3600,
                0, 0
            ) { _ in }
            CFRunLoopAddTimer(CFRunLoopGetCurrent(), timer, .commonModes)
            CFRunLoopRun()
        }
        thread.name = "popmic.switcher"
        thread.qualityOfService = .userInteractive
        self.thread = thread
        thread.start()
    }

    private func removeTap() {
        if let runLoop {
            CFRunLoopStop(runLoop)
            CFRunLoopWakeUp(runLoop)
        }
        runLoop = nil
        thread = nil
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        tap = nil
        source = nil
    }

    deinit {
        removeTap()
    }
}

private func switcherCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let session = Unmanaged<AppSwitcherSession>.fromOpaque(userInfo).takeUnretainedValue()
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        return Unmanaged.passUnretained(event)
    }
    // Ignore our own synthetic keystrokes.
    if event.getIntegerValueField(.eventSourceUserData) == QuickActionBinding.syntheticMarker {
        return Unmanaged.passUnretained(event)
    }
    let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
    if session.handle(keyCode: keyCode, flags: event.flags) {
        return nil // consume
    }
    return Unmanaged.passUnretained(event)
}
