import AppKit
import CoreGraphics

/// Observes global keyboard events through a session-level CGEvent tap.
///
/// This deliberately avoids raw HID report reading. The tap runs on a
/// dedicated thread because a stalled tap callback blocks system-wide input.
final class KeyEventMonitor {
    struct CapturedEvent {
        let type: CGEventType
        let keyCode: UInt16
        let flags: CGEventFlags
        let time: TimeInterval
    }

    /// Double-click window and long-press threshold, mirroring the remote timing.
    var doubleTapInterval: TimeInterval = 0.3
    var longPressInterval: TimeInterval = 0.55

    var onEvent: ((CapturedEvent) -> Void)?
    var onDoubleTap: ((UInt16) -> Void)?
    var onLongPress: ((UInt16) -> Void)?
    var onSystemDefined: ((Int, Int) -> Void)?

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private let thread = EventTapThread()

    private var lastDownKeyCode: UInt16?
    private var lastDownTime: TimeInterval = 0
    private var pressStart: [UInt16: TimeInterval] = [:]
    private var longPressTimers: [UInt16: DispatchWorkItem] = [:]

    var isRunning: Bool { tap != nil }
    private(set) var lastFailureReason: String?

    static var inputMonitoringGranted: Bool {
        CGPreflightListenEventAccess()
    }

    @discardableResult
    func start() -> Bool {
        guard tap == nil else { return true }
        lastFailureReason = nil
        guard CGPreflightListenEventAccess() else {
            lastFailureReason = "输入监控权限未授予"
            AppLogger.shared.write("KEY MONITOR failed reason=input_monitoring")
            return false
        }
        var mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        mask |= CGEventMask(1 << CGEventType.keyUp.rawValue)
        mask |= CGEventMask(1 << CGEventType.flagsChanged.rawValue)
        mask |= CGEventMask(1 << 14) // systemDefined: media / volume keys

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: keyEventCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            lastFailureReason = "CGEvent tap 创建失败（权限或系统限制）"
            AppLogger.shared.write("KEY MONITOR failed reason=tap_create")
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
        AppLogger.shared.write("KEY MONITOR started tap=session_head")
        return true
    }

    func stop() {
        longPressTimers.values.forEach { $0.cancel() }
        longPressTimers.removeAll()
        thread.stop()
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        tap = nil
        source = nil
        AppLogger.shared.write("KEY MONITOR stopped")
    }

    fileprivate func handle(type: CGEventType, event: CGEvent) {
        let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
        let flags = event.flags
        let now = ProcessInfo.processInfo.systemUptime
        let captured = CapturedEvent(type: type, keyCode: keyCode, flags: flags, time: now)
        DispatchQueue.main.async { self.onEvent?(captured) }

        if type.rawValue == 14 {
            // Media and volume keys arrive as systemDefined, not keyDown.
            let data1 = event.getIntegerValueField(.eventSourceUserData)
            let nsEvent = NSEvent(cgEvent: event)
            let mediaKey = nsEvent?.data1 ?? Int(data1)
            let keyType = mediaKey & 0xFFFF
            DispatchQueue.main.async {
                self.onEvent?(captured)
                self.onSystemDefined?(keyType, mediaKey)
            }
            return
        }

        switch type {
        case .keyDown:
            // Ignore auto-repeat: a repeated keyDown has the same key still pressed.
            if pressStart[keyCode] != nil { return }
            pressStart[keyCode] = now
            armLongPress(keyCode: keyCode, now: now)

            if lastDownKeyCode == keyCode, now - lastDownTime <= doubleTapInterval {
                lastDownKeyCode = nil
                cancelLongPress(keyCode: keyCode)
                DispatchQueue.main.async { self.onDoubleTap?(keyCode) }
            } else {
                lastDownKeyCode = keyCode
                lastDownTime = now
            }
        case .keyUp:
            let start = pressStart.removeValue(forKey: keyCode)
            let firedLong = cancelLongPress(keyCode: keyCode)
            if let start, !firedLong, now - start < longPressInterval {
                // short press: double-tap candidate already handled on keyDown
                _ = start
            }
        default:
            break
        }
    }

    private func armLongPress(keyCode: UInt16, now: TimeInterval) {
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.longPressTimers[keyCode] = nil
            if self.pressStart[keyCode] != nil {
                self.pressStart[keyCode] = nil
                self.lastDownKeyCode = nil
                DispatchQueue.main.async { self.onLongPress?(keyCode) }
            }
        }
        longPressTimers[keyCode] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + longPressInterval, execute: work)
    }

    @discardableResult
    private func cancelLongPress(keyCode: UInt16) -> Bool {
        guard let work = longPressTimers.removeValue(forKey: keyCode) else { return false }
        let wasPending = !work.isCancelled
        work.cancel()
        return wasPending
    }
}

private func keyEventCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        return Unmanaged.passUnretained(event)
    }
    if let userInfo {
        Unmanaged<KeyEventMonitor>.fromOpaque(userInfo)
            .takeUnretainedValue()
            .handle(type: type, event: event)
    }
    return Unmanaged.passUnretained(event)
}

/// Owns a dedicated run loop thread for the event tap.
private final class EventTapThread {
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
            // Long-lived keep-alive timer so the run loop never exits.
            let timer = CFRunLoopTimerCreateWithHandler(
                kCFAllocatorDefault,
                CFAbsoluteTimeGetCurrent() + 60 * 60 * 24,
                60 * 60 * 24,
                0, 0
            ) { _ in }
            CFRunLoopAddTimer(CFRunLoopGetCurrent(), timer, .commonModes)
            CFRunLoopRun()
        }
        thread.name = "popmic.keytap"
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
