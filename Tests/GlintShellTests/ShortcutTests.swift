import AppKit
import Carbon.HIToolbox
import Foundation
import GlintCore
import Testing

@testable import GlintShell

private let area = KeyCombo(keyCode: kVK_ANSI_4, modifiers: [.command, .shift])

struct ShortcutInputTests {
    private func input(_ keyCode: Int, _ modifiers: NSEvent.ModifierFlags, for action: HotkeyAction = .captureWindow) -> ShortcutInput {
        ShortcutInput(keyCode: keyCode, modifiers: modifiers, for: action, bindings: [.captureArea: area])
    }

    @Test(arguments: [NSEvent.ModifierFlags.command, .option, .control])
    func acceptsACommandOptionOrControlCombo(modifier: NSEvent.ModifierFlags) {
        #expect(input(kVK_ANSI_W, modifier) == .assign(KeyCombo(keyCode: kVK_ANSI_W, modifiers: modifier)))
    }

    @Test(arguments: [NSEvent.ModifierFlags(), .shift])
    func refusesAComboWithoutOne(modifiers: NSEvent.ModifierFlags) {
        #expect(input(kVK_ANSI_W, modifiers) == .needsModifier)
    }

    @Test func refusesAnotherActionsComboButNotItsOwn() {
        #expect(input(kVK_ANSI_4, [.command, .shift]) == .takenBy(.captureArea))
        #expect(input(kVK_ANSI_4, [.command, .shift], for: .captureArea) == .assign(area))
    }

    @Test func ignoresCapsLockAndKeypadFlagsWhenComparing() {
        #expect(input(kVK_ANSI_4, [.command, .shift, .capsLock, .numericPad]) == .takenBy(.captureArea))
    }

    @Test func escapeCancelsAndDeleteClears() {
        #expect(input(kVK_Escape, []) == .cancel)
        #expect(input(kVK_Delete, []) == .clear)
        #expect(input(kVK_ForwardDelete, .function) == .clear)
    }
}

struct ShortcutRecorderTests {
    private func makePreferences() throws -> Preferences {
        // One suite is enough: these tests run one at a time on the main actor.
        let suite = "GlintShellTests"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        let preferences = Preferences(defaults: defaults)
        preferences.hotkeys = [.captureArea: area]
        return preferences
    }

    @Test func savesAnAcceptedComboAndStopsListening() throws {
        let preferences = try makePreferences()
        let recorder = ShortcutRecorder(preferences: preferences)

        recorder.toggle(.captureWindow)
        recorder.handle(keyCode: kVK_ANSI_W, modifiers: .command)

        #expect(preferences.hotkeys[.captureWindow] == KeyCombo(keyCode: kVK_ANSI_W, modifiers: .command))
        #expect(recorder.action == nil)
    }

    @Test func keepsListeningAfterATakenCombo() throws {
        let preferences = try makePreferences()
        let recorder = ShortcutRecorder(preferences: preferences)

        recorder.toggle(.captureWindow)
        recorder.handle(keyCode: kVK_ANSI_4, modifiers: [.command, .shift])

        #expect(preferences.hotkeys == [.captureArea: area])
        #expect(recorder.action == .captureWindow)
        #expect(recorder.problem == "Used by Capture Area")
        recorder.stop()
    }

    @Test func deleteRemovesTheBinding() throws {
        let preferences = try makePreferences()
        let recorder = ShortcutRecorder(preferences: preferences)

        recorder.toggle(.captureArea)
        recorder.handle(keyCode: kVK_Delete, modifiers: [])

        #expect(preferences.hotkeys.isEmpty)
    }
}
