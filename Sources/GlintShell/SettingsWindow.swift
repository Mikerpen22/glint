import AppKit
import GlintCore
import SwiftUI

public enum SettingsWindow {
    public static func show(preferences: Preferences) {
        present(preferences: preferences)
        NSApp.activate()
    }

    private static var window: NSWindow?

    static func present(preferences: Preferences, tab: SettingsTab? = nil, recorder: ShortcutRecorder? = nil) {
        let window = window ?? makeWindow(
            preferences: preferences, recorder: recorder ?? ShortcutRecorder(preferences: preferences)
        )
        if let tab, let tabs = window.contentViewController as? NSTabViewController {
            tabs.selectedTabViewItemIndex = tab.rawValue
        }
        if !window.isVisible { window.center() }
        window.makeKeyAndOrderFront(nil)
        self.window = window
    }

    /// Toolbar tabs that resize the window are how Mac settings look; SwiftUI's `TabView`
    /// only offers that inside a `Settings` scene, and draws a bordered box elsewhere.
    private static func makeWindow(preferences: Preferences, recorder: ShortcutRecorder) -> NSWindow {
        let tabs = NSTabViewController()
        tabs.tabStyle = .toolbar
        tabs.tabViewItems = SettingsTab.allCases.map { tab in
            let pane = switch tab {
            case .general: AnyView(GeneralSettingsView(preferences: preferences))
            case .shortcuts: AnyView(ShortcutsSettingsView(preferences: preferences, recorder: recorder))
            case .recording: AnyView(RecordingSettingsView(preferences: preferences))
            }
            let host = NSHostingController(rootView: SettingsPane(content: pane))
            host.sizingOptions = .preferredContentSize
            host.title = tab.title
            let item = NSTabViewItem(viewController: host)
            item.label = tab.title
            item.image = NSImage(systemSymbolName: tab.symbol, accessibilityDescription: nil)
            return item
        }
        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        return window
    }
}

enum SettingsTab: Int, CaseIterable {
    case general, shortcuts, recording

    var title: String {
        switch self {
        case .general: "General"
        case .shortcuts: "Shortcuts"
        case .recording: "Recording"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .shortcuts: "keyboard"
        case .recording: "record.circle"
        }
    }
}

/// A grouped form at its natural height, so the window can fit each tab.
private struct SettingsPane: View {
    let content: AnyView

    var body: some View {
        content
            .formStyle(.grouped)
            .scrollDisabled(true)
            .tint(Accent.color)
            .frame(width: 460)
            .fixedSize(horizontal: false, vertical: true)
    }
}
