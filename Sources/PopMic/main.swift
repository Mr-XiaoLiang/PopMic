import AppKit
import SwiftUI

extension Notification.Name {
    static let popMicOpenSettings = Notification.Name("popmic.openSettings")
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let coordinator = VoiceCoordinator()
    private let loginItem = LoginItemService()
    private var statusItem: NSStatusItem?
    private var window: NSWindow?
    /// Whether the settings window has ever been opened in this process.
    /// Opening it loads SwiftUI; a restart is the only way to release it.
    private var hasOpenedWindow = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        // Build a multi-representation image so Retina screens use the 2x/3x
        // bitmap instead of upscaling the 1x one (which looked blurry).
        let icon = NSImage(size: NSSize(width: 18, height: 18))
        var loaded = false
        for name in ["StatusIconTemplate", "StatusIconTemplate@2x", "StatusIconTemplate@3x"] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
                  let data = try? Data(contentsOf: url),
                  let rep = NSBitmapImageRep(data: data) else { continue }
            rep.size = NSSize(width: 18, height: 18)
            icon.addRepresentation(rep)
            loaded = true
        }
        if loaded {
            icon.isTemplate = true
            item.button?.image = icon
            item.button?.imageScaling = .scaleProportionallyDown
        } else {
            item.button?.title = "◉"
        }
        let menu = buildMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(showStatus),
            name: .popMicOpenSettings,
            object: nil
        )
        // Refresh login state when the app returns to the foreground, so a
        // pending approval in System Settings is reflected without a restart.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(refreshLoginItem),
            name: NSApplication.didBecomeActiveNotification,
            object: nil
        )
        loginItem.refresh()
        coordinator.activate()
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator.stop()
    }

    @objc private func refreshLoginItem() {
        loginItem.refresh()
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()

        let settingsItem = NSMenuItem(title: L("menu.settings"), action: #selector(showStatus), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let reconnectItem = NSMenuItem(title: L("menu.reconnect"), action: #selector(reconnect), keyEquivalent: "")
        reconnectItem.target = self
        menu.addItem(reconnectItem)

        let reapply = NSMenuItem(
            title: L("menu.reapply"),
            action: #selector(reapplyMapping),
            keyEquivalent: ""
        )
        reapply.target = self
        menu.addItem(reapply)

        let lightweight = NSMenuItem(
            title: L("menu.lightweight"),
            action: #selector(restartForLightweight),
            keyEquivalent: ""
        )
        lightweight.target = self
        menu.addItem(lightweight)

        menu.addItem(NSMenuItem.separator())
        let quitItem = NSMenuItem(title: L("menu.quit"), action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        return menu
    }

    /// Restarts the process so the SwiftUI framework loaded by the settings
    /// window is released. Permissions survive because the app is signed with
    /// a stable identity.
    @objc private func restartForLightweight() {
        let path = Bundle.main.bundlePath
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 1; /usr/bin/open -n \"\(path)\""]
        try? task.run()
        NSApp.terminate(nil)
    }

    @objc private func showStatus() {
        hasOpenedWindow = true
        if window == nil {
            let view = StatusView(coordinator: coordinator, loginItem: loginItem)
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 520, height: 760),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.title = "PopMic"
            window.contentView = NSHostingView(rootView: view)
            window.center()
            window.isReleasedWhenClosed = false
            window.delegate = self
            self.window = window
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func reconnect() { coordinator.reconnect() }

    @objc private func reapplyMapping() {
        coordinator.reapplyMapping()
    }

    @objc private func quit() { NSApp.terminate(nil) }

    private static let applyTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .medium
        return formatter
    }()
}

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        // Titles are refreshed on every open, so a language change in Settings
        // takes effect without rebuilding the status item.
        let localizedTitles: [(Selector, String)] = [
            (#selector(showStatus), L("menu.settings")),
            (#selector(reconnect), L("menu.reconnect")),
            (#selector(reapplyMapping), L("menu.reapply")),
            (#selector(restartForLightweight), L("menu.lightweight")),
            (#selector(quit), L("menu.quit")),
        ]
        for (action, title) in localizedTitles {
            if let item = menu.items.first(where: { $0.action == action }) {
                item.title = title
            }
        }

        if let mappingItem = menu.items.first(where: { $0.action == #selector(reapplyMapping) }) {
            if let time = coordinator.lastMappingApplyTime {
                let stamp = Self.applyTimeFormatter.string(from: time)
                mappingItem.title = L("menu.reapply_with_time", [stamp])
                mappingItem.image = NSImage(
                    systemSymbolName: coordinator.lastMappingApplySucceeded
                        ? "checkmark.circle"
                        : "exclamationmark.circle",
                    accessibilityDescription: nil
                )
            } else {
                mappingItem.title = L("menu.reapply")
                mappingItem.image = nil
            }
        }

        guard let item = menu.items.first(where: { $0.action == #selector(restartForLightweight) }) else {
            return
        }
        item.image = NSImage(
            systemSymbolName: hasOpenedWindow ? "circle" : "checkmark.circle.fill",
            accessibilityDescription: hasOpenedWindow ? L("menu.lightweight.off") : L("menu.lightweight.on")
        )
        item.toolTip = hasOpenedWindow
            ? L("menu.lightweight.tooltip_off")
            : L("menu.lightweight.tooltip_on")
    }
}

extension AppDelegate: NSWindowDelegate {
    /// Drop the hosting view when the window closes so the SwiftUI tree stops
    /// observing the coordinator. Otherwise every @Published update (audio
    /// counters, connection state) still triggers a redraw while hidden.
    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow, closing === window else { return }
        closing.contentView = nil
        window = nil
        // Hint the allocator to return freed pages from the destroyed view tree.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            malloc_zone_pressure_relief(nil, 0)
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
