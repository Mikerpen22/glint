#if DEBUG
import AppKit
import GlintCore
import GlintShell

enum OnboardingJourney {
    static let firstLaunch: (Preferences) -> Void = { $0.hasCompletedOnboarding = false }

    static func onboarding(_ v: Verifier) async throws {
        let opened = try? await v.waitFor("the onboarding window", timeout: 5) { v.visibleWindows(identified: .onboarding).first }
        v.check("start() opens onboarding on a first launch", expected: "onboarding", observed: opened == nil ? "nothing" : "onboarding at \(describe(Onboarding.step))", opened != nil)
        guard let window = opened else { return }
        // An earlier Allow plus the terminal's grant opens straight at the shortcut step, as
        // after macOS's Quit & Reopen. Otherwise the main button walks there.
        guard ScreenRecordingPermission.isGranted else {
            throw Inconclusive(reason: "Screen Recording isn't granted, so the permission step's Allow would ask the person")
        }
        for _ in 0..<2 where Onboarding.step != .shortcut { Onboarding.primary() }
        v.expect("the main button leads to the shortcut step", describe(Onboarding.step), equals: describe(.shortcut))

        let rect = CaptureJourneys.tileArea(v.fixture)
        try await v.requireFixtureOnTop(covering: rect)
        v.coordinator.perform(.captureArea)
        try await CaptureJourneys.selectArea(rect, in: v)
        let file = try await v.waitFor("the saved capture") { v.savedFiles().first }
        CaptureJourneys.checkFile(file, shows: rect, in: v, label: "practice capture")
        let captured = try? await v.waitFor("onboarding to see the capture", timeout: 3) { Onboarding.hasCaptured ? true : nil }
        v.check("the capture moves onboarding to its done state", expected: "captured", observed: captured == nil ? "still waiting" : "captured", captured != nil)

        // The main button, not Return: Return needs Glint active, and macOS refuses that while
        // the person works in another app, so the keyboard path is checked by hand.
        for next in [OnboardingStep.bubble, .ready] {
            Onboarding.primary()
            v.expect("the main button moves on to \(next)", describe(Onboarding.step), equals: describe(next))
        }
        Onboarding.primary()
        let closed = try? await v.waitFor("Done to close onboarding", timeout: 3) { window.isVisible ? nil : true }
        v.check("Done closes onboarding", expected: "closed", observed: closed == nil ? "still open" : "closed", closed != nil)
        v.expect("finishing marks onboarding complete", v.preferences.hasCompletedOnboarding, equals: true)

        // A relaunch: fresh preferences read back from disk, and a fresh coordinator.
        guard let defaults = UserDefaults(suiteName: Verifier.preferencesSuite) else { return }
        let relaunched = Preferences(defaults: defaults)
        v.expect("the completion survives a relaunch", relaunched.hasCompletedOnboarding, equals: true)
        let coordinator = CaptureCoordinator(preferences: relaunched)
        coordinator.start()
        await v.driver.settle(.seconds(1))
        let reopened = v.visibleWindows(identified: .onboarding)
        v.check("start() after finishing opens no onboarding", expected: "none", observed: reopened.isEmpty ? "none" : "onboarding", reopened.isEmpty)
        withExtendedLifetime(coordinator) {}
    }

    private static func describe(_ step: OnboardingStep?) -> String {
        step.map { "\($0)" } ?? "closed"
    }
}
#endif
