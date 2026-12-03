import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let coordinator = VoiceCoordinator()
    private var statusItem: NSStatusItem?
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.title = "🎤"
        item.menu = buildMenu()
        statusItem = item
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator.stop()
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "状态", action: #selector(showStatus), keyEquivalent: "")
        menu.addItem(withTitle: "重新连接", action: #selector(reconnect), keyEquivalent: "")
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: "退出", action: #selector(quit), keyEquivalent: "q")
        return menu
    }

    @objc private func showStatus() {
        if window == nil {
            let view = StatusView(coordinator: coordinator)
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 380, height: 300),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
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
