#if DEBUG
import AppKit
import GlintBubble
import GlintCore
import GlintEditor
import GlintOverlay
import GlintRecording
import GlintShell

/// `Glint --demo <surface>` opens one piece of UI against the synthetic desktop in
/// `DemoScene`, so each surface can be screenshotted and reviewed on its own
/// (see Scripts/snap.sh). Surfaces that need a real capture use the live screen.
/// `--demo <module>:<state>` hands off to that module's own demo states.
enum DemoSurface: String, CaseIterable {
    case overlay
    case overlayWindow = "overlay-window"
    case overlayRecording = "overlay-recording"
    case editor
    case quickAccess = "quick-access"
    case pin
    case settings
    case permission
    case toast
    case bubble
    case fullscreen
    case record
    case tour

    static func requested(in arguments: [String]) -> String? {
        guard let flag = arguments.firstIndex(of: "--demo"), arguments.indices.contains(flag + 1) else { return nil }
        return arguments[flag + 1]
    }

    /// `--appearance dark|light` renders the demo in that appearance without touching the
    /// system setting.
    static func appearance(in arguments: [String]) -> NSAppearance? {
        guard let flag = arguments.firstIndex(of: "--appearance"), arguments.indices.contains(flag + 1) else { return nil }
        return NSAppearance(named: arguments[flag + 1] == "dark" ? .darkAqua : .aqua)
    }

    /// Demos never touch the person's settings, Desktop or clipboard: `fullscreen` and `record`
    /// run real captures, and every demo window can change preferences.
    static func scratchPreferences() -> Preferences {
        let preferences = Preferences.scratch(suite: "io.github.mikerpen22.glint.scratch")
        preferences.saveFolder = FileManager.default.temporaryDirectory.appending(path: "Glint Demo")
        preferences.copyToClipboard = false
        preferences.hasCompletedOnboarding = true
        return preferences
    }

    static func present(_ name: String, with coordinator: CaptureCoordinator) {
        let parts = name.split(separator: ":", maxSplits: 1).map(String.init)
        let preferences = coordinator.preferences
        let handled = switch (parts.first, parts.count == 2 ? parts[1] : nil) {
        case let ("overlay", state?): OverlayDemo.present(state, preferences: preferences)
        case let ("editor", state?): EditorDemo.present(state, preferences: preferences)
        case let ("recording", state?): RecordingDemo.present(state, preferences: preferences)
        case let ("shell", state?): ShellDemo.present(state, preferences: preferences)
        case let ("bubble", state?): BubbleDemo.present(state, preferences: preferences)
        default: DemoSurface(rawValue: name).map { $0.present(with: coordinator) } != nil
        }
        if !handled { NSApp.terminate(nil) }
    }

    private func present(with coordinator: CaptureCoordinator) {
        let scene = DemoScene.make()
        switch self {
        case .overlay: select(.area, in: scene, coordinator: coordinator)
        case .overlayWindow: select(.window, in: scene, coordinator: coordinator)
        case .overlayRecording: select(.recording, in: scene, coordinator: coordinator)
        case .editor:
            Editor.open(DemoScene.screenshot(), preferences: coordinator.preferences) { _ in }
        case .quickAccess:
            coordinator.quickAccess.show(.screenshot(DemoScene.screenshot()))
        case .pin:
            Pin.show(DemoScene.screenshot())
        case .settings:
            coordinator.showSettings()
        case .permission:
            PermissionWindow.show()
        case .toast:
            Toast.show("Copied text", symbol: "doc.on.doc")
        case .bubble:
            coordinator.start()
            coordinator.bubble.show()
        case .fullscreen:
            // A real capture of the person's screen: show it in the card, never write it to disk.
            coordinator.preferences.saveToDisk = false
            coordinator.start()
            coordinator.perform(.captureFullscreen)
        case .record:
            coordinator.start()
            coordinator.perform(.recordScreen)
        case .tour:
            DemoTour.run(with: coordinator)
        }
    }

    /// Runs the overlay on the synthetic desktop and shows what it returned in a preview card.
    private func select(_ mode: SelectionMode, in scene: DemoScene.Scene, coordinator: CaptureCoordinator) {
        Task {
            guard let selection = await SelectionOverlay.present(mode: mode, displays: [scene.display], windows: scene.windows) else {
                NSApp.terminate(nil)
                return
            }
            switch selection {
            case let .area(rect, display):
                guard let image = display.crop(rect) else { return }
                coordinator.quickAccess.show(.screenshot(Screenshot(image: image, scale: display.scale)))
            case let .window(target):
                guard let image = scene.display.crop(target.frame) else { return }
                coordinator.quickAccess.show(.screenshot(Screenshot(image: image, scale: scene.display.scale)))
            }
        }
    }
}
#endif
