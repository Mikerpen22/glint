import GlintCore
import Testing

@testable import GlintShell

struct OnboardingModelTests {
    private final class System {
        var granted = false
        var requested = false
        var calls: [String] = []

        var interface: PermissionSystem {
            PermissionSystem(
                isGranted: { self.granted },
                request: { self.calls.append("request") },
                openSettings: { self.calls.append("settings") },
                hasRequested: { self.requested },
                markRequested: { self.requested = true }
            )
        }
    }

    private func preferences(completed: Bool = false) -> Preferences {
        let preferences = Preferences.scratch(suite: "io.github.mikerpen22.glint.tests.onboarding")
        preferences.hasCompletedOnboarding = completed
        return preferences
    }

    @Test func aGrantMadeDuringOnboardingAsksForARelaunch() {
        let system = System()
        let model = OnboardingModel(preferences: preferences(), system: system.interface, step: .permission)
        var relaunched = false
        model.relaunch = { relaunched = true }

        system.granted = true
        model.refreshPermission()
        #expect(model.primaryTitle == "Relaunch Glint")
        model.primary()
        #expect(relaunched)
        #expect(model.step == .permission)
    }

    @Test func aGrantPresentAtLaunchJustContinues() {
        let system = System()
        system.granted = true
        let model = OnboardingModel(preferences: preferences(), system: system.interface, step: .permission)

        #expect(model.primaryTitle == "Continue")
        model.primary()
        #expect(model.step == .shortcut)
    }

    @Test func aFirstLaunchOpensOnWelcome() {
        let model = OnboardingModel(preferences: preferences(), system: System().interface)

        #expect(model.step == .welcome)
    }

    @Test func theRelaunchAfterGrantingResumesAtTheShortcut() {
        let system = System()
        system.requested = true
        system.granted = true

        let model = OnboardingModel(preferences: preferences(), system: system.interface)

        #expect(model.step == .shortcut)
    }

    @Test func aGrantGlintNeverAskedForStillStartsAtWelcome() {
        let system = System()
        system.granted = true

        let model = OnboardingModel(preferences: preferences(), system: system.interface)

        #expect(model.step == .welcome)
    }

    @Test func reopeningAfterFinishingStartsAtWelcome() {
        let system = System()
        system.requested = true
        system.granted = true

        let model = OnboardingModel(preferences: preferences(completed: true), system: system.interface)

        #expect(model.step == .welcome)
    }

    @Test func thePermissionStepAsksInsteadOfMovingOn() {
        let system = System()
        let model = OnboardingModel(preferences: preferences(), system: system.interface, step: .permission)

        model.primary()
        #expect(model.step == .permission)
        #expect(system.calls == ["request"])
    }

    @Test func onlyTheShortcutStepCountsACapture() {
        let model = OnboardingModel(preferences: preferences(), system: System().interface, step: .bubble)

        model.captureFinished()
        #expect(!model.hasCaptured)

        model.back()
        model.captureFinished()
        #expect(model.hasCaptured)
        #expect(model.primaryTitle == "Continue")
    }

    @Test func theLastStepFinishes() {
        let model = OnboardingModel(preferences: preferences(), system: System().interface, step: .ready)
        var finished = false
        model.finish = { finished = true }

        model.primary()

        #expect(finished)
    }
}
