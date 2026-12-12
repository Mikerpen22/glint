import AppKit
import GlintCore

/// Demo states for `Glint --demo recording:<state>`, used to screenshot this module's UI
/// against `DemoScene`. Returns false for an unknown state.
public enum RecordingDemo {
    /// Keeps the demo's windows alive until the app quits.
    private static var retained: [AnyObject] = []

    public static func present(_ state: String, preferences: Preferences) -> Bool {
        guard let screen = NSScreen.main else { return false }
        let frame = screen.frame
        let area = CGRect(x: frame.midX - frame.width * 0.24, y: frame.midY - frame.width * 0.135, width: frame.width * 0.48, height: frame.width * 0.27)
        let outline = AreaOutline()

        switch state {
        case "prepare", "prepare-audio":
            let bar = ControlBar(preferences: state == "prepare" ? preferences : audioOn(), onRecord: {}, onCancel: {})
            showBackdrop(on: screen)
            outline.show(around: area)
            bar.show(below: area)
            retained += [outline, bar]
        case "countdown":
            let countdown = Countdown {}
            showBackdrop(on: screen)
            outline.show(around: area)
            countdown.show(3, centeredOn: area)
            retained += [outline, countdown]
        case "recording":
            let statusItem = RecordingStatusItem {}
            showBackdrop(on: screen)
            outline.show(around: area, recording: true)
            statusItem.show(since: .now - 83)
            retained += [outline, statusItem]
        default:
            return false
        }
        return true
    }

    /// The synthetic desktop behind the chrome, so screenshots never show a real screen.
    private static func showBackdrop(on screen: NSScreen) {
        let scene = DemoScene.make(on: screen)
        let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        window.contentView = NSImageView(image: NSImage(cgImage: scene.display.image, size: screen.frame.size))
        window.setFrame(screen.frame, display: true)
        window.orderFrontRegardless()
        retained.append(window)
    }

    /// Microphone and system audio on, without touching the user's real settings.
    private static func audioOn() -> Preferences {
        let suite = "Glint Recording Demo"
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        defaults.removePersistentDomain(forName: suite)
        let preferences = Preferences(defaults: defaults)
        preferences.recordMicrophone = true
        preferences.recordSystemAudio = true
        return preferences
    }
}
