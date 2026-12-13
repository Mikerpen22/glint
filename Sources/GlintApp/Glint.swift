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
        if let request = VerifyRequest.parse(CommandLine.arguments) {
            return VerifyRun.start(request)
        }
        let demo = DemoSurface.requested(in: CommandLine.arguments)
        let coordinator = CaptureCoordinator(preferences: demo == nil ? Preferences() : DemoSurface.scratchPreferences())
        self.coordinator = coordinator
        if let demo {
            NSApp.appearance = DemoSurface.appearance(in: CommandLine.arguments)
            DemoSurface.present(demo, with: coordinator)
        } else {
            coordinator.start()
        }
    }

    /// Quitting mid-recording would leave an unfinished movie in a temporary folder.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let coordinator, coordinator.isRecording else { return .terminateNow }
        coordinator.stopRecording { sender.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }
}
