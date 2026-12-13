import AppKit
import GlintCore

/// Demo states for `Glint --demo shell:<state>`, used to screenshot this module's UI
/// against `DemoScene`. Returns false for an unknown state.
public enum ShellDemo {
    public static func present(_ state: String, preferences: Preferences) -> Bool {
        guard let state = State(rawValue: state), let screen = NSScreen.screens.first else { return false }
        // Demos render the defaults and never touch the user's own settings.
        let preferences = demoPreferences ?? preferences
        switch state {
        case .cards:
            showCards(on: screen, preferences: preferences)
        case .cardHover:
            showCards(on: screen, preferences: preferences, hovering: 1)
        case .cardCopied:
            let items = showCards(on: screen, preferences: preferences, hovering: 1)
            quickAccess?.markCopied(id: items[1].id)
        case .recordingHover:
            showCards(on: screen, preferences: preferences, hovering: 2)
        case .pin:
            Pin.present(DemoScene.screenshot(on: screen), on: screen)?.ignorePointer()
        case .pinHover:
            Pin.present(DemoScene.screenshot(on: screen), on: screen)?.model.isHovering = true
        case .settingsGeneral:
            SettingsWindow.present(preferences: preferences, tab: .general)
        case .settingsShortcuts:
            SettingsWindow.present(preferences: preferences, tab: .shortcuts)
        case .settingsShortcutTaken:
            showTakenShortcut(preferences: preferences)
        case .settingsRecording:
            SettingsWindow.present(preferences: preferences, tab: .recording)
        case .permission:
            PermissionWindow.present(PermissionSystem(isGranted: { false }, request: {}, openSettings: {}))
        case .permissionGranted:
            PermissionWindow.present(PermissionSystem(isGranted: { true }, request: {}, openSettings: {}))
        case .toast:
            showBackdrop(on: screen)
            Toast.present("Copied text", symbol: "doc.on.doc", on: screen)
        }
        // What `show` does for the real windows, so they snapshot in their active look.
        if state.opensWindow { NSApp.activate() }
        return true
    }

    private enum State: String {
        case cards
        case cardHover = "card-hover"
        case cardCopied = "card-copied"
        case recordingHover = "recording-hover"
        case pin
        case pinHover = "pin-hover"
        case settingsGeneral = "settings-general"
        case settingsShortcuts = "settings-shortcuts"
        case settingsShortcutTaken = "settings-shortcut-taken"
        case settingsRecording = "settings-recording"
        case permission
        case permissionGranted = "permission-granted"
        case toast

        var opensWindow: Bool {
            rawValue.hasPrefix("settings") || rawValue.hasPrefix("permission")
        }
    }

    /// Cleared per run, so a click in an earlier demo can't change what a snapshot shows.
    private static let demoPreferences: Preferences? = {
        let suite = "io.github.mikerpen22.glint.demo"
        let defaults = UserDefaults(suiteName: suite)
        defaults?.removePersistentDomain(forName: suite)
        return defaults.map { Preferences(defaults: $0) }
    }()
    private static var quickAccess: QuickAccess?
    private static var backdrops: [NSWindow] = []

    @discardableResult
    private static func showCards(on screen: NSScreen, preferences: Preferences, hovering: Int? = nil) -> [CaptureItem] {
        showBackdrop(on: screen)
        let scene = DemoScene.make(on: screen)
        let display = scene.display
        let chart = display.crop(scene.windows[0].frame)!
        let notes = display.crop(scene.windows[2].frame.insetBy(dx: -24, dy: -24))!
        let poster = display.crop(scene.windows[1].frame)!
        let items: [CaptureItem] = [
            .screenshot(Screenshot(image: notes, scale: display.scale, fileURL: URL.temporaryDirectory.appending(path: "Notes.png"))),
            .screenshot(Screenshot(image: chart, scale: display.scale)),
            .recording(Recording(
                fileURL: URL.temporaryDirectory.appending(path: "Demo.mp4"), duration: 42,
                pixelSize: CGSize(width: poster.width, height: poster.height), poster: poster
            )),
        ]
        let stack = QuickAccess(preferences: preferences, actions: QuickAccessActions(annotate: { _ in }, exportGIF: { _ in }))
        stack.targetScreen = { screen }
        items.forEach(stack.show)
        if let hovering {
            stack.setHovering(true, id: items[hovering].id)
        }
        quickAccess = stack
        return items
    }

    private static func showTakenShortcut(preferences: Preferences) {
        let recorder = ShortcutRecorder(preferences: preferences)
        SettingsWindow.present(preferences: preferences, tab: .shortcuts, recorder: recorder)
        recorder.toggle(.captureWindow)
        if let taken = preferences.hotkeys[.captureArea] {
            recorder.handle(keyCode: Int(taken.keyCode), modifiers: taken.modifiers)
        }
    }

    /// Covers the real desktop and menu bar, so full-screen snapshots never contain
    /// anyone's screen.
    private static func showBackdrop(on screen: NSScreen) {
        let display = DemoScene.make(on: screen).display
        let menuBarHeight = screen.frame.maxY - screen.visibleFrame.maxY
        let menuBar = CGRect(x: screen.frame.minX, y: screen.visibleFrame.maxY, width: screen.frame.width, height: menuBarHeight)
        let below = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue - 1)
        let above = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        backdrops = [(screen.frame, below), (menuBar, above)].compactMap { frame, level in
            display.crop(frame).map { image in
                let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
                window.level = level
                window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
                window.contentView = NSImageView(image: NSImage(cgImage: image, size: frame.size))
                window.orderFrontRegardless()
                return window
            }
        }
    }
}
