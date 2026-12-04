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

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.title = "🎤"
        item.menu = buildMenu()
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
        menu.addItem(withTitle: "设置…", action: #selector(showStatus), keyEquivalent: ",")
        menu.addItem(withTitle: "重新连接", action: #selector(reconnect), keyEquivalent: "")
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: "退出", action: #selector(quit), keyEquivalent: "q")
        return menu
    }

    @objc private func showStatus() {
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
            self.window = window
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func reconnect() { coordinator.reconnect() }
    @objc private func quit() { NSApp.terminate(nil) }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
