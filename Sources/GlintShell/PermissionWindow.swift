import AppKit
import GlintCore
import SwiftUI

/// Asks for Screen Recording, then offers the relaunch macOS often needs.
public enum PermissionWindow {
    public static func show() {
        present(.live)
        NSApp.activate()
    }

    private static var window: NSWindow?

    static func present(_ system: PermissionSystem) {
        if let window, window.isVisible {
            window.makeKeyAndOrderFront(nil)
            return
        }
        let model = PermissionModel(system: system)
        let host = NSHostingController(rootView: PermissionView(model: model, relaunch: relaunch))
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.title = "Glint"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        self.window = window
        poll(model, while: window)
    }

    private static func poll(_ model: PermissionModel, while window: NSWindow) {
        Task {
            while window.isVisible, !model.isGranted {
                try? await Task.sleep(for: .seconds(1))
                withAnimation(Motion.standard) { model.refresh() }
            }
        }
    }

    static func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        // Without a new instance, opening the running app only brings it forward.
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, error in
            Task { @MainActor in
                if error == nil { NSApp.terminate(nil) }
            }
        }
    }
}

extension PermissionSystem {
    private static let requestedKey = "requestedScreenRecording"

    /// The real system, shared by this window and onboarding so macOS's one prompt is asked once.
    static let live = PermissionSystem(
        isGranted: { ScreenRecordingPermission.isGranted },
        request: { ScreenRecordingPermission.request() },
        openSettings: { ScreenRecordingPermission.openSystemSettings() },
        hasRequested: { UserDefaults.standard.bool(forKey: requestedKey) },
        markRequested: { UserDefaults.standard.set(true, forKey: requestedKey) }
    )
}

private struct PermissionView: View {
    let model: PermissionModel
    let relaunch: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: model.isGranted ? "checkmark.circle.fill" : "camera.aperture")
                .font(.system(size: 56, weight: .light))
                .foregroundStyle(.tint)
                .frame(height: 64)
                .contentTransition(.symbolEffect(.replace))
            Text(model.isGranted ? "Screen Recording is on." : "Glint needs Screen Recording to capture your screen.")
                .font(.title3)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            // A solid fill: AppKit and glass tints grey out while the user is over in System
            // Settings, which reads as disabled.
            Button {
                if model.isGranted { relaunch() } else { model.allow() }
            } label: {
                Text(model.isGranted ? "Relaunch Glint" : "Open System Settings")
                    .fontWeight(.semibold)
                    .foregroundStyle(Accent.onFill)
                    .padding(.horizontal, 22)
                    .frame(height: 36)
                    .background(Accent.color, in: .capsule)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 40)
        .padding(.top, 16)
        .padding(.bottom, 36)
        .frame(width: 460)
        .tint(Accent.color)
    }
}
