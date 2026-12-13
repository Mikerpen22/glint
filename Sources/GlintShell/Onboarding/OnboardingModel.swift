import GlintCore
import Observation
import SwiftUI

public enum OnboardingStep: Int, CaseIterable, Sendable {
    case welcome
    case permission
    case shortcut
    case bubble
    case ready

    /// Where a new window opens. macOS's own "Quit & Reopen" after the grant relaunches Glint in
    /// the middle of onboarding, and that person has already been through the first two steps.
    static func first(isGranted: Bool, hasRequested: Bool, hasCompleted: Bool) -> OnboardingStep {
        !hasCompleted && isGranted && hasRequested ? .shortcut : .welcome
    }

    var next: OnboardingStep? { OnboardingStep(rawValue: rawValue + 1) }
    var previous: OnboardingStep? { OnboardingStep(rawValue: rawValue - 1) }
}

/// The onboarding window's state. Every step change goes through here, on `Motion.standard`.
@Observable
final class OnboardingModel {
    private(set) var step: OnboardingStep
    /// A real capture landed while the shortcut step was showing.
    private(set) var hasCaptured = false
    let permission: PermissionModel
    let preferences: Preferences
    /// macOS often needs a relaunch before a grant made while Glint runs takes effect.
    private let grantedAtLaunch: Bool
    @ObservationIgnored var finish: () -> Void = {}
    @ObservationIgnored var relaunch: () -> Void = {}

    init(preferences: Preferences, system: PermissionSystem, step: OnboardingStep? = nil) {
        self.preferences = preferences
        permission = PermissionModel(system: system)
        grantedAtLaunch = system.isGranted()
        self.step = step ?? .first(isGranted: system.isGranted(), hasRequested: system.hasRequested(), hasCompleted: preferences.hasCompletedOnboarding)
    }

    var captureBinding: KeyCombo? { preferences.hotkeys[.captureArea] }

    private var needsRelaunch: Bool { permission.isGranted && !grantedAtLaunch }

    var title: String {
        switch step {
        case .welcome: "Glint"
        case .permission: permission.isGranted ? "Screen recording is on" : "Allow screen recording"
        case .shortcut where hasCaptured: "That’s it"
        case .shortcut: captureBinding.map { "Press \($0.displayString)" } ?? "Choose Capture Area"
        case .bubble: "Or drag the bubble"
        case .ready: "You’re set"
        }
    }

    var line: String {
        switch step {
        case .welcome: "Screenshots and recordings from the menu bar."
        case .permission: "Glint uses it only to capture. Nothing leaves your Mac."
        case .shortcut where hasCaptured:
            preferences.showQuickAccess ? "Your capture is waiting in the corner." : "Every capture works the same way."
        case .shortcut: captureBinding == nil ? "In the Glint menu, then drag over anything." : "Then drag over anything."
        case .bubble: "Drop it on a window, or click it for every capture."
        case .ready: "Glint lives in the menu bar."
        }
    }

    /// The footer's main button. nil while the shortcut step waits for a capture: that step's
    /// action is the person's own shortcut, so the footer offers only a quiet Skip.
    var primaryTitle: String? {
        switch step {
        case .welcome: "Get Started"
        case .permission: !permission.isGranted ? "Allow" : needsRelaunch ? "Relaunch Glint" : "Continue"
        case .shortcut: hasCaptured ? "Continue" : nil
        case .bubble: "Continue"
        case .ready: "Done"
        }
    }

    /// What the footer's main button does.
    func primary() {
        switch step {
        case .permission where !permission.isGranted: permission.allow()
        case .permission where needsRelaunch: relaunch()
        case .ready: finish()
        default: advance()
        }
    }

    func advance() {
        guard let next = step.next else { return }
        withAnimation(Motion.standard) { step = next }
    }

    func back() {
        guard let previous = step.previous else { return }
        withAnimation(Motion.standard) { step = previous }
    }

    func captureFinished() {
        guard step == .shortcut, !hasCaptured else { return }
        withAnimation(Motion.standard) { hasCaptured = true }
    }

    func refreshPermission() {
        withAnimation(Motion.standard) { permission.refresh() }
    }
}
