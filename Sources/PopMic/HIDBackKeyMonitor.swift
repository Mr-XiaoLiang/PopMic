import CoreGraphics
import Foundation
import IOKit.hid

/// Non-exclusive HID report observer for keys macOS does not expose as
/// ordinary keyboard events (notably the back button usage 0xF1).
///
/// It opens the remote with `kIOHIDOptionsTypeNone`, so it only listens:
/// native key handling is untouched. Opening fails if another tool has seized
/// the device, which is an environment issue rather than a side effect.
final class HIDBackKeyMonitor {
    private let vendorID = 0x2717
    private let productID = 0x32B8
    private let backUsage: UInt16 = 0xF1

    private var manager: IOHIDManager?
    private var reportBuffer = [UInt8](repeating: 0, count: 64)
    private var backWasPressed = false

    /// Called on press edge only.
    var onBackPressed: (() -> Void)?

    @discardableResult
    func start() -> Bool {
        guard manager == nil else { return true }
        guard CGPreflightListenEventAccess() else {
            AppLogger.shared.write("HID BACK failed reason=input_monitoring")
            return false
        }
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(manager, [
            kIOHIDVendorIDKey: vendorID,
            kIOHIDProductIDKey: productID,
        ] as CFDictionary)
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterInputReportCallback(manager, hidBackReportCallback, context)
        IOHIDManagerScheduleWithRunLoop(
            manager,
            CFRunLoopGetMain(),
            CFRunLoopMode.defaultMode.rawValue
        )
        let result = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        guard result == kIOReturnSuccess else {
            IOHIDManagerUnscheduleFromRunLoop(
                manager,
                CFRunLoopGetMain(),
                CFRunLoopMode.defaultMode.rawValue
            )
            AppLogger.shared.write("HID BACK open_failed status=\(result)")
            return false
        }
        self.manager = manager
        AppLogger.shared.write("HID BACK started mode=listen")
        return true
    }

    func stop() {
        guard let manager else { return }
        IOHIDManagerUnscheduleFromRunLoop(
            manager,
            CFRunLoopGetMain(),
            CFRunLoopMode.defaultMode.rawValue
        )
        IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        self.manager = nil
    }

    fileprivate func handle(report: UnsafePointer<UInt8>, length: Int) {
        guard length >= 3 else { return }
        // Standard boot-keyboard layout: byte 0 modifiers, byte 1 reserved,
        // bytes 2... key usages. The back button reports 0xF1 here.
        var pressed = false
        for index in 2..<min(length, 8) {
            if report[index] == UInt8(backUsage & 0xFF) {
                pressed = true
                break
            }
        }
        if pressed && !backWasPressed {
            backWasPressed = true
            AppLogger.shared.write("HID BACK triggered usage=0xF1")
            DispatchQueue.main.async { self.onBackPressed?() }
        } else if !pressed {
            backWasPressed = false
        }
    }

    deinit {
        stop()
    }
}

private func hidBackReportCallback(
    context: UnsafeMutableRawPointer?,
    result: IOReturn,
    sender: UnsafeMutableRawPointer?,
    type: IOHIDReportType,
    reportID: UInt32,
    report: UnsafeMutablePointer<UInt8>,
    reportLength: CFIndex
) {
    guard let context else { return }
    Unmanaged<HIDBackKeyMonitor>.fromOpaque(context)
        .takeUnretainedValue()
        .handle(report: report, length: reportLength)
}
