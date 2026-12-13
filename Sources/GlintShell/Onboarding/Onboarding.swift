import AppKit
import GlintCore
import SwiftUI

extension NSUserInterfaceItemIdentifier {
    public static let onboarding = NSUserInterfaceItemIdentifier("onboarding")
}

/// The first-launch window that teaches Glint by doing: permission, a real capture with the
/// shortcut, the bubble, and where Glint lives. Closing it at any step counts as finishing.
public enum Onboarding {
    public static func show(preferences: Preferences) {
        present(preferences: preferences, system: .live)
        NSApp.activate()
    }

    /// Called after every delivered capture. Only the shortcut step is waiting for one.
    public static func captureFinished() {
        guard let session, session.model.step == .shortcut else { return }
        session.model.captureFinished()
        // The capture may have started from another app, which now covers this window.
        session.window.orderFrontRegardless()
        session.window.makeKey()
    }

    /// The open window's step, nil when none is open. Verify journeys read it.
    public static var step: OnboardingStep? { session?.model.step }
    public static var hasCaptured: Bool { session?.model.hasCaptured ?? false }

    /// What the footer's main button does. Verify journeys move through steps with it.
    public static func primary() {
        session?.model.primary()
    }

    private struct Session {
        let window: NSWindow
        let model: OnboardingModel
        let delegate: WindowDelegate
    }

    private static var session: Session?

    @discardableResult
    static func present(preferences: Preferences, system: PermissionSystem, at step: OnboardingStep? = nil) -> OnboardingModel {
        if let session, session.window.isVisible {
            session.window.makeKeyAndOrderFront(nil)
            return session.model
        }
        let model = OnboardingModel(preferences: preferences, system: system, step: step)
        let host = NSHostingController(rootView: OnboardingView(model: model))
        // The view lays itself out under the title bar, so the window keeps one size instead of
        // growing by the title bar's safe area when SwiftUI re-measures.
        host.sizingOptions = []
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.setContentSize(OnboardingView.size)
        window.title = "Glint"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.identifier = .onboarding
        let delegate = WindowDelegate {
            preferences.hasCompletedOnboarding = true
            session = nil
        }
        window.delegate = delegate
        model.finish = { [weak window] in window?.close() }
        model.relaunch = PermissionWindow.relaunch
        window.center()
        window.makeKeyAndOrderFront(nil)
        session = Session(window: window, model: model, delegate: delegate)
        return model
    }

    private final class WindowDelegate: NSObject, NSWindowDelegate {
        let onClose: () -> Void

        init(onClose: @escaping () -> Void) {
            self.onClose = onClose
        }

        func windowWillClose(_ notification: Notification) {
            onClose()
        }
    }
}
