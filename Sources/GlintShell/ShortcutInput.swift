import AppKit
import Carbon.HIToolbox
import GlintCore

/// What a keystroke typed into a shortcut recorder means.
enum ShortcutInput: Equatable {
    case cancel
    case clear
    case assign(KeyCombo)
    case needsModifier
    case takenBy(HotkeyAction)

    init(keyCode: Int, modifiers: NSEvent.ModifierFlags, for action: HotkeyAction, bindings: [HotkeyAction: KeyCombo]) {
        // Caps Lock, Fn and the keypad flag ride along on events and would defeat duplicate checks.
        let held = modifiers.intersection([.command, .option, .control, .shift])
        switch keyCode {
        case kVK_Escape where held.isEmpty:
            self = .cancel
        case kVK_Delete where held.isEmpty, kVK_ForwardDelete where held.isEmpty:
            self = .clear
        default:
            let combo = KeyCombo(keyCode: keyCode, modifiers: held)
            if held.isDisjoint(with: [.command, .option, .control]) {
                self = .needsModifier
            } else if let owner = bindings.first(where: { $0.key != action && $0.value == combo })?.key {
                self = .takenBy(owner)
            } else {
                self = .assign(combo)
            }
        }
    }
}
