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
        #if DEBUG
        // Demo and verify runs capture and save whatever their arguments ask for. Shipped builds
        // ignore them, or any local process could borrow Glint's Screen Recording permission.
        if let request = VerifyRequest.parse(CommandLine.arguments) {
            return VerifyRun.start(request)
        }
        if let demo = DemoSurface.requested(in: CommandLine.arguments) {
            let coordinator = CaptureCoordinator(preferences: DemoSurface.scratchPreferences())
            self.coordinator = coordinator
            NSApp.appearance = DemoSurface.appearance(in: CommandLine.arguments)
            DemoSurface.present(demo, with: coordinator)
            DemoRecording.requested(in: CommandLine.arguments)?.start()
            return
        }
        #endif
        let coordinator = CaptureCoordinator(preferences: Preferences())
        self.coordinator = coordinator
        coordinator.start()
    }

    /// Quitting mid-recording would leave an unfinished movie in a temporary folder.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let coordinator, coordinator.isRecording else { return .terminateNow }
        coordinator.stopRecording { sender.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }
}
