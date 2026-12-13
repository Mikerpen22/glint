import AppKit
import GlintCore

/// Demo states for `Glint --demo shell:<state>`, used to screenshot this module's UI
/// against `DemoScene`. Returns false for an unknown state.
public enum ShellDemo {
    public static func present(_ state: String, preferences: Preferences) -> Bool {
        guard let state = State(rawValue: state), let screen = NSScreen.screens.first else { return false }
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
            PermissionWindow.present(.demo(granted: false))
        case .permissionGranted:
            PermissionWindow.present(.demo(granted: true))
        case .toast:
            showBackdrop(on: screen)
            Toast.present("Copied text", symbol: "doc.on.doc", on: screen)
        case .onboardingWelcome:
            Onboarding.present(preferences: preferences, system: .demo(granted: false), at: .welcome)
        case .onboardingPermission:
            Onboarding.present(preferences: preferences, system: .demo(granted: false), at: .permission)
        case .onboardingPermissionGranted:
            Onboarding.present(preferences: preferences, system: .demo(granted: true), at: .permission)
        case .onboardingShortcut:
            Onboarding.present(preferences: preferences, system: .demo(granted: true), at: .shortcut)
        case .onboardingShortcutDone:
            Onboarding.present(preferences: preferences, system: .demo(granted: true), at: .shortcut).captureFinished()
        case .onboardingBubble:
            Onboarding.present(preferences: preferences, system: .demo(granted: true), at: .bubble)
        case .onboardingReady:
            preferences.saveFolder = Preferences.defaultSaveFolder
            Onboarding.present(preferences: preferences, system: .demo(granted: true), at: .ready)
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
        case onboardingWelcome = "onboarding-welcome"
        case onboardingPermission = "onboarding-permission"
        case onboardingPermissionGranted = "onboarding-permission-granted"
        case onboardingShortcut = "onboarding-shortcut"
        case onboardingShortcutDone = "onboarding-shortcut-done"
        case onboardingBubble = "onboarding-bubble"
        case onboardingReady = "onboarding-ready"

        var opensWindow: Bool {
            ["settings", "permission", "onboarding"].contains { rawValue.hasPrefix($0) }
        }
    }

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
        let belowCards = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue - 1)
        backdrops = DemoScene.backdrop(on: screen, level: belowCards, coversSystemBars: true)
    }
}

private extension PermissionSystem {
    static func demo(granted: Bool) -> PermissionSystem {
        PermissionSystem(isGranted: { granted }, request: {}, openSettings: {})
    }
}
