import Carbon
import Foundation

/// Registers a global hot key for F20 (keyCode 90).
///
/// The remote power button is remapped to F20 via `UserKeyMapping`, so the
/// system delivers an ordinary F20 key event. Carbon hot keys can observe it
/// without Accessibility permission.
final class PowerKeyHotKey {
    private static let signature: OSType = 0x504D4943 // 'PMIC'
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?
    var onPressed: (() -> Void)?

    @discardableResult
    func start() -> Bool {
        guard hotKeyRef == nil else { return true }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let handlerStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData in
                guard let userData else { return noErr }
                let owner = Unmanaged<PowerKeyHotKey>.fromOpaque(userData)
                    .takeUnretainedValue()
                DispatchQueue.main.async { owner.onPressed?() }
                return noErr
            },
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandler
        )
        guard handlerStatus == noErr else {
            AppLogger.shared.write("POWER HOTKEY install_handler_failed status=\(handlerStatus)")
            return false
        }

        var hotKeyID = EventHotKeyID(signature: Self.signature, id: 1)
        let registerStatus = RegisterEventHotKey(
            UInt32(90), // F20
            0,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
        guard registerStatus == noErr else {
            AppLogger.shared.write("POWER HOTKEY register_failed status=\(registerStatus)")
            if let eventHandler { RemoveEventHandler(eventHandler) }
            eventHandler = nil
            return false
        }
        AppLogger.shared.write("POWER HOTKEY registered key=F20")
        return true
    }

    func stop() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let eventHandler {
            RemoveEventHandler(eventHandler)
            self.eventHandler = nil
        }
    }

    deinit {
        stop()
    }
}
