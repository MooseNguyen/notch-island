import AppKit

/// Menu-bar icon: the only always-visible way to reach settings or quit.
final class StatusItemController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let onToggle: () -> Void
    private let onSettings: () -> Void

    init(onToggle: @escaping () -> Void, onSettings: @escaping () -> Void) {
        self.onToggle = onToggle
        self.onSettings = onSettings
        super.init()
        item.button?.image = NSImage(systemSymbolName: "capsule.fill", accessibilityDescription: "NotchIsland")
        let menu = NSMenu()
        menu.addItem(makeItem("Toggle Notch", action: #selector(toggle), key: ""))
        menu.addItem(makeItem("Settings…", action: #selector(settings), key: ","))
        menu.addItem(.separator())
        menu.addItem(makeItem("Quit NotchIsland", action: #selector(quit), key: "q"))
        item.menu = menu
    }

    private func makeItem(_ title: String, action: Selector, key: String) -> NSMenuItem {
        let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: key)
        menuItem.target = self
        return menuItem
    }

    @objc private func toggle() { onToggle() }
    @objc private func settings() { onSettings() }
    @objc private func quit() { NSApp.terminate(nil) }
}
