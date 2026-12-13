import AppKit
import GlintCore

/// The menu bar item. The menu is rebuilt each time it opens, so shortcuts and the recording
/// state are always current without any observation plumbing.
final class StatusMenu: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private unowned let coordinator: CaptureCoordinator
    /// Indexed by each menu item's tag.
    private var handlers: [() -> Void] = []

    init(coordinator: CaptureCoordinator) {
        self.coordinator = coordinator
        super.init()
        item.button?.image = BrandGlyph.image(size: 18)
        item.button?.setAccessibilityLabel("Glint")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        handlers = []
        let preferences = coordinator.preferences
        for action in HotkeyAction.allCases {
            let recordingNow = action == .recordScreen && coordinator.isRecording
            let entry = add(to: menu, title: recordingNow ? "Stop Recording" : action.title) { [weak coordinator] in
                coordinator?.perform(action)
            }
            entry.image = NSImage(systemSymbolName: recordingNow ? "stop.circle" : action.symbolName, accessibilityDescription: nil)
            if let combo = preferences.hotkeys[action] {
                entry.keyEquivalent = KeyCombo.keyName(for: combo.keyCode).lowercased()
                entry.keyEquivalentModifierMask = combo.modifiers
            }
        }
        menu.addItem(.separator())
        add(to: menu, title: "Show Capture Bubble") { preferences.showCaptureBubble.toggle() }
            .state = preferences.showCaptureBubble ? .on : .off
        menu.addItem(.separator())
        add(to: menu, title: "Getting Started…") { [weak coordinator] in coordinator?.showOnboarding() }
        add(to: menu, title: "Settings…", key: ",") { [weak coordinator] in coordinator?.showSettings() }
        add(to: menu, title: "Quit Glint", key: "q") { NSApp.terminate(nil) }
    }

    @discardableResult
    private func add(to menu: NSMenu, title: String, key: String = "", handler: @escaping () -> Void) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: #selector(fire(_:)), keyEquivalent: key)
        entry.target = self
        entry.tag = handlers.count
        handlers.append(handler)
        menu.addItem(entry)
        return entry
    }

    @objc private func fire(_ sender: NSMenuItem) {
        handlers[sender.tag]()
    }
}
