import AppKit
import CoreGraphics
import SwiftUI

/// A radial disc triggered by the remote power key.
///
/// The disc is an overlay, not a window: it never becomes key and never
/// activates PopMic, so the frontmost app keeps its text insertion point.
/// That is what lets a bound shortcut such as Command-Return reach the
/// message field the user was typing in.
///
/// While the disc is visible, a short-lived consuming event tap takes over
/// the bare arrow keys, Return and Escape. Without it those keys would fall
/// through to the app underneath and move the caret or change a selection in
/// addition to firing the bound action.
final class QuickActionPanelController {
    private var panel: NSPanel?
    private var bindings: [QuickActionBinding] = []
    private let keyTap = DiscKeyTap()
    private(set) var isVisible = false
    var onSelect: ((QuickActionBinding) -> Void)?

    func toggle(bindings: [QuickActionBinding]) {
        if isVisible { hide() } else { show(bindings: bindings) }
    }

    func show(bindings: [QuickActionBinding]) {
        self.bindings = bindings
        panel?.orderOut(nil)
        let panel = makePanel(bindings: bindings)
        self.panel = panel
        let screen = NSScreen.screens.first {
            NSMouseInRect(NSEvent.mouseLocation, $0.frame, false)
        } ?? NSScreen.main
        if let visible = screen?.visibleFrame {
            let size = panel.frame.size
            panel.setFrameOrigin(NSPoint(
                x: visible.midX - size.width / 2,
                y: visible.midY - size.height / 2
            ))
        }
        // orderFrontRegardless shows the panel without making it key or
        // activating PopMic. makeKeyAndOrderFront / NSApp.activate would move
        // the keyboard focus away from the app we are about to send keys to.
        panel.orderFrontRegardless()
        isVisible = true
        keyTap.onDirection = { [weak self] index in self?.fire(index) }
        keyTap.onDismiss = { [weak self] in self?.hide() }
        keyTap.start()
    }

    func hide() {
        keyTap.stop()
        panel?.orderOut(nil)
        panel = nil
        isVisible = false
    }

    /// Mouse clicks and the event tap both land here, so a bound action always
    /// dismisses the disc before its synthetic keystrokes are posted.
    private func fire(_ index: Int) {
        guard bindings.indices.contains(index) else { return }
        let binding = bindings[index]
        // Unconfigured slots do nothing; keep the disc open.
        guard binding.isConfigured else { return }
        hide()
        onSelect?(binding)
    }

    private func makePanel(bindings: [QuickActionBinding]) -> NSPanel {
        // Panel is larger than the disc so the drop shadow is not clipped.
        let size = NSSize(width: 460, height: 460)
        let view = RadialDiscView(
            bindings: bindings,
            onSelectIndex: { [weak self] index in self?.fire(index) },
            onDismiss: { [weak self] in self?.hide() }
        )
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: size)
        // The disc never takes keyboard focus; no AppKit focus ring either.
        hosting.focusRingType = .none
        let panel = QuickActionPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.contentView = hosting
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        return panel
    }
}

/// Consumes the disc's navigation keys only while the disc is visible.
/// Installed on a dedicated run loop: a stalled tap callback would otherwise
/// block system-wide keyboard input.
private final class DiscKeyTap {
    private let upKey: CGKeyCode = 126
    private let rightKey: CGKeyCode = 124
    private let downKey: CGKeyCode = 125
    private let leftKey: CGKeyCode = 123
    private let returnKey: CGKeyCode = 36
    private let escapeKey: CGKeyCode = 53
    /// Genuine user modifiers. Fn / NumericPad are intrinsic to arrow keys on
    /// a real keyboard and must not stop us from consuming them.
    private static let userModifiers: CGEventFlags = [
        .maskCommand, .maskAlternate, .maskControl, .maskShift
    ]

    var onDirection: ((Int) -> Void)?
    var onDismiss: (() -> Void)?

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var thread: Thread?
    private var runLoop: CFRunLoop?
    /// Swallowed keyDowns, so the matching keyUp is swallowed too.
    private var consumed: Set<UInt16> = []
    private let lock = NSLock()

    func start() {
        guard tap == nil else { return }
        var mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        mask |= CGEventMask(1 << CGEventType.keyUp.rawValue)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: discTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            let reason = CGPreflightListenEventAccess()
                ? "tap_create_failed"
                : "input_monitoring_not_granted"
            AppLogger.shared.write("DISC KEY TAP disabled reason=\(reason)")
            return
        }
        self.tap = tap
        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            CFMachPortInvalidate(tap)
            self.tap = nil
            AppLogger.shared.write("DISC KEY TAP runloop_source_failed")
            return
        }
        self.source = source
        // Wait until the tap is live: otherwise the first arrow press after
        // showing the disc would leak into the app underneath.
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [weak self] in
            guard let self else { return }
            self.runLoop = CFRunLoopGetCurrent()
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            ready.signal()
            let timer = CFRunLoopTimerCreateWithHandler(
                kCFAllocatorDefault,
                CFAbsoluteTimeGetCurrent() + 3600,
                3600,
                0, 0
            ) { _ in }
            CFRunLoopAddTimer(CFRunLoopGetCurrent(), timer, .commonModes)
            CFRunLoopRun()
        }
        thread.name = "popmic.disctap"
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
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        tap = nil
        source = nil
        lock.lock()
        consumed.removeAll()
        lock.unlock()
    }

    deinit { stop() }

    fileprivate func reenable() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
    }

    fileprivate func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)
        // Bound shortcuts are synthesized after the disc closes; they must
        // reach the target app untouched.
        if event.getIntegerValueField(.eventSourceUserData) == QuickActionBinding.syntheticMarker {
            return pass
        }
        let code = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
        switch type {
        case .keyUp:
            lock.lock()
            let wasConsumed = consumed.remove(code) != nil
            lock.unlock()
            return wasConsumed ? nil : pass
        case .keyDown:
            // Modified arrows (Command-Left, Shift-Up, ...) belong to the app
            // underneath; auto-repeat must not fire the action repeatedly.
            guard event.flags.intersection(Self.userModifiers).isEmpty,
                  event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else {
                return pass
            }
            let index: Int
            switch code {
            case upKey: index = 0
            case rightKey: index = 1
            case downKey: index = 2
            case leftKey: index = 3
            case returnKey: index = 4
            case escapeKey:
                markConsumed(code)
                DispatchQueue.main.async { [weak self] in self?.onDismiss?() }
                return nil
            default:
                return pass
            }
            markConsumed(code)
            DispatchQueue.main.async { [weak self] in self?.onDirection?(index) }
            return nil
        default:
            return pass
        }
    }

    private func markConsumed(_ code: UInt16) {
        lock.lock()
        consumed.insert(code)
        lock.unlock()
    }
}

private func discTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let tap = Unmanaged<DiscKeyTap>.fromOpaque(userInfo).takeUnretainedValue()
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        tap.reenable()
        return Unmanaged.passUnretained(event)
    }
    return tap.handle(type: type, event: event)
}

/// NSPanel subclass that deliberately refuses keyboard focus.
final class QuickActionPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Four-sector disc. Sector 0 = top, 1 = right, 2 = bottom, 3 = left.
/// Keyboard input is handled by the controller's event tap, not by SwiftUI
/// focus, so this view stays presentational and clickable.
struct RadialDiscView: View {
    let bindings: [QuickActionBinding]
    let onSelectIndex: (Int) -> Void
    let onDismiss: () -> Void

    private let canvasSize: CGFloat = 460
    private let diameter: CGFloat = 340
    private let labelRadius: CGFloat = 100
    private let hubRadius: CGFloat = 46
    private let centerIndex = 4

    /// Macaron palette, one per sector.
    private let macarons: [Color] = [
        Color(red: 0.99, green: 0.80, blue: 0.84), // pink
        Color(red: 0.78, green: 0.90, blue: 0.99), // blue
        Color(red: 0.82, green: 0.95, blue: 0.82), // green
        Color(red: 1.00, green: 0.93, blue: 0.74), // yellow
    ]

    var body: some View {
        ZStack {
            discBackground
            sectorFills
            sectorDividers
            centerHub
            labels
        }
        .frame(width: canvasSize, height: canvasSize)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onEnded { value in handleClick(at: value.location) }
        )
    }

    private func handleClick(at location: CGPoint) {
        let dx = location.x - canvasSize / 2
        let dy = location.y - canvasSize / 2
        let distance = sqrt(dx * dx + dy * dy)
        if distance <= hubRadius {
            onSelectIndex(centerIndex) // center button
            return
        }
        guard distance <= diameter / 2 else { onDismiss(); return }
        var degrees = atan2(dy, dx) * 180 / .pi
        if degrees < 0 { degrees += 360 }
        let index: Int
        if degrees >= 315 || degrees < 45 { index = 1 }
        else if degrees < 135 { index = 2 }
        else if degrees < 225 { index = 3 }
        else { index = 0 }
        onSelectIndex(index)
    }

    private var discBackground: some View {
        Circle()
            .fill(Color(nsColor: .windowBackgroundColor))
            .overlay(Circle().fill(.white.opacity(0.02)))
            .overlay(
                Circle().strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.55), .white.opacity(0.12)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.5
                )
            )
            .frame(width: diameter, height: diameter)
    }

    private var sectorFills: some View {
        ForEach(0..<4, id: \.self) { index in
            SectorShape(
                startAngle: .degrees(Double(index) * 90 - 135),
                endAngle: .degrees(Double(index) * 90 - 45)
            )
            .fill(macarons[index].opacity(0.90))
            .frame(width: diameter, height: diameter)
            .allowsHitTesting(false)
        }
    }

    private var sectorDividers: some View {
        ForEach(0..<4, id: \.self) { index in
            Rectangle()
                .fill(Color.white.opacity(0.55))
                .frame(width: 1.5, height: diameter / 2 - hubRadius)
                .offset(y: -(diameter / 4 + hubRadius / 2))
                .rotationEffect(.degrees(Double(index) * 90 + 45))
                .allowsHitTesting(false)
        }
    }

    private var centerHub: some View {
        let binding = bindings.indices.contains(centerIndex) ? bindings[centerIndex] : .empty
        return VStack(spacing: 3) {
            if binding.isConfigured {
                if let icon = binding.applicationIcon() {
                    Image(nsImage: icon)
                        .renderingMode(.original)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 24, height: 24)
                } else {
                    Image(systemName: binding.systemImage)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.black.opacity(0.7))
                }
            } else {
                Image(systemName: "waveform")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.black.opacity(0.7))
            }
            Text(binding.isConfigured ? binding.title : "PopMic")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.black.opacity(0.55))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(width: 84, height: 84)
        .background(Circle().fill(Color.white))
        .overlay(Circle().strokeBorder(.white.opacity(0.9), lineWidth: 1))
        .allowsHitTesting(false)
    }

    private var labels: some View {
        ForEach(Array(bindings.prefix(4).enumerated()), id: \.offset) { index, binding in
            VStack(spacing: 6) {
                actionIcon(binding)
                Text(binding.title)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(.black.opacity(binding.isConfigured ? 0.78 : 0.35))
            }
            .frame(width: 96, height: 62)
            .offset(labelOffset(index: index))
            .allowsHitTesting(false)
        }
    }

    /// Real App icons stay full-color; other actions use a tinted SF Symbol.
    @ViewBuilder
    private func actionIcon(_ binding: QuickActionBinding) -> some View {
        if let icon = binding.applicationIcon() {
            Image(nsImage: icon)
                .renderingMode(.original)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 24, height: 24)
        } else {
            Image(systemName: binding.systemImage)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.black.opacity(binding.isConfigured ? 0.78 : 0.35))
        }
    }

    private func labelOffset(index: Int) -> CGSize {
        switch index {
        case 0: return CGSize(width: 0, height: -labelRadius)
        case 1: return CGSize(width: labelRadius, height: 0)
        case 2: return CGSize(width: 0, height: labelRadius)
        default: return CGSize(width: -labelRadius, height: 0)
        }
    }
}

struct SectorShape: Shape {
    let startAngle: Angle
    let endAngle: Angle

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        path.move(to: center)
        path.addArc(
            center: center,
            radius: radius,
            startAngle: startAngle,
            endAngle: endAngle,
            clockwise: false
        )
        path.closeSubpath()
        return path
    }
}
