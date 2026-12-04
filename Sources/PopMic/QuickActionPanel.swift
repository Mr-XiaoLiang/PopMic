import AppKit
import SwiftUI

/// A radial disc triggered by the remote power key.
/// Each of the four directions holds its own binding. Arrow keys fire the
/// matching direction immediately; clicking a sector does the same.
final class QuickActionPanelController {
    private var panel: NSPanel?
    private(set) var isVisible = false
    var onSelect: ((QuickActionBinding) -> Void)?

    func toggle(bindings: [QuickActionBinding]) {
        if isVisible { hide() } else { show(bindings: bindings) }
    }

    func show(bindings: [QuickActionBinding]) {
        panel = nil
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
        panel.makeKeyAndOrderFront(nil)
        // Activating is required for SwiftUI to receive arrow-key presses.
        // The app-switcher path restores the previous frontmost app before
        // posting Command-Tab, so this does not break the session.
        NSApp.activate(ignoringOtherApps: true)
        isVisible = true
    }

    func hide() {
        panel?.orderOut(nil)
        isVisible = false
    }

    private func makePanel(bindings: [QuickActionBinding]) -> NSPanel {
        // Panel is larger than the disc so the drop shadow is not clipped.
        let size = NSSize(width: 460, height: 460)
        let view = RadialDiscView(
            bindings: bindings,
            onSelect: { [weak self] binding in
                self?.hide()
                self?.onSelect?(binding)
            },
            onDismiss: { [weak self] in self?.hide() }
        )
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: size)
        // Suppress the AppKit focus ring as well; otherwise the focusable
        // SwiftUI tree can draw a blue ring around the enlarged canvas.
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

/// NSPanel subclass that can take keyboard focus.
final class QuickActionPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Four-sector disc. Sector 0 = top, 1 = right, 2 = bottom, 3 = left.
struct RadialDiscView: View {
    let bindings: [QuickActionBinding]
    let onSelect: (QuickActionBinding) -> Void
    let onDismiss: () -> Void

    @FocusState private var focused: Bool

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
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { focused = true }
        .onKeyPress(.upArrow) { fire(0); return .handled }
        .onKeyPress(.rightArrow) { fire(1); return .handled }
        .onKeyPress(.downArrow) { fire(2); return .handled }
        .onKeyPress(.leftArrow) { fire(3); return .handled }
        .onKeyPress(.return) { fire(centerIndex); return .handled }
        .onKeyPress(.escape) { onDismiss(); return .handled }
    }

    private func fire(_ index: Int) {
        guard bindings.indices.contains(index) else { return }
        let binding = bindings[index]
        // Unconfigured slots do nothing; keep the disc open.
        if binding.isConfigured { onSelect(binding) }
    }

    private func handleClick(at location: CGPoint) {
        let dx = location.x - canvasSize / 2
        let dy = location.y - canvasSize / 2
        let distance = sqrt(dx * dx + dy * dy)
        if distance <= hubRadius {
            fire(centerIndex) // center button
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
        fire(index)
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
