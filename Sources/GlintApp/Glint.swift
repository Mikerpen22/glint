import AppKit
import GlintCore

public enum Glint {
    public static func run() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var coordinator: CaptureCoordinator?

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainMenu.install()
        let coordinator = CaptureCoordinator(preferences: Preferences())
        self.coordinator = coordinator
        if let demo = DemoSurface.requested(in: CommandLine.arguments) {
            NSApp.appearance = DemoSurface.appearance(in: CommandLine.arguments)
            DemoSurface.present(demo, with: coordinator)
        } else {
            coordinator.start()
        }
    }
}
