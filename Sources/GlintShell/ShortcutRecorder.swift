import AppKit
import GlintCore
import Observation
import SwiftUI

/// Records one shortcut at a time. Global hotkeys are suspended while it listens, so a
/// combo that is already bound reaches the recorder instead of starting a capture.
@Observable
final class ShortcutRecorder {
    private(set) var action: HotkeyAction?
    /// Why the last combo was refused.
    private(set) var problem: String?

    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private var monitor: Any?

    init(preferences: Preferences) {
        self.preferences = preferences
    }

    func toggle(_ target: HotkeyAction) {
        let wasRecording = action
        stop()
        guard wasRecording != target else { return }
        HotkeyCenter.shared.suspend()
        action = target
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handle(keyCode: Int(event.keyCode), modifiers: event.modifierFlags)
            return nil
        }
    }

    func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        action = nil
        problem = nil
        HotkeyCenter.shared.resume()
    }

    func handle(keyCode: Int, modifiers: NSEvent.ModifierFlags) {
        guard let action else { return }
        let input = ShortcutInput(
            keyCode: keyCode, modifiers: modifiers, for: action,
            bindings: preferences.hotkeys, systemCombos: ShortcutInput.systemCombos()
        )
        switch input {
        case .cancel:
            stop()
        case .clear:
            preferences.hotkeys = preferences.hotkeys.filter { $0.key != action }
            stop()
        case let .assign(combo):
            preferences.hotkeys = preferences.hotkeys.merging([action: combo]) { _, new in new }
            stop()
        case .needsModifier:
            refuse("Add ⌘ or ⌃")
        case .commandAlone:
            refuse("Add ⇧, ⌥ or ⌃")
        case let .takenBy(owner):
            refuse("Used by \(owner.title)")
        case .heldBySystem:
            refuse("Used by macOS")
        }
    }

    private func refuse(_ reason: String) {
        NSSound.beep()
        withAnimation(Motion.standard) { problem = reason }
    }
}
