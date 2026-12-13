import AppKit
import Carbon.HIToolbox
import GlintCore

/// What a keystroke typed into a shortcut recorder means.
enum ShortcutInput: Equatable {
    case cancel
    case clear
    case assign(KeyCombo)
    case needsModifier
    case commandAlone
    case takenBy(HotkeyAction)
    case heldBySystem

    init(
        keyCode: Int,
        modifiers: NSEvent.ModifierFlags,
        for action: HotkeyAction,
        bindings: [HotkeyAction: KeyCombo],
        systemCombos: Set<KeyCombo>
    ) {
        // Caps Lock, Fn and the keypad flag ride along on events and would defeat duplicate checks.
        let held = modifiers.intersection([.command, .option, .control, .shift])
        switch keyCode {
        case kVK_Escape where held.isEmpty:
            self = .cancel
        case kVK_Delete where held.isEmpty, kVK_ForwardDelete where held.isEmpty:
            self = .clear
        default:
            let combo = KeyCombo(keyCode: keyCode, modifiers: held)
            if held.isDisjoint(with: [.command, .control]) {
                self = .needsModifier
            } else if held == .command {
                self = .commandAlone
            } else if let owner = bindings.first(where: { $0.key != action && $0.value == combo })?.key {
                self = .takenBy(owner)
            } else if systemCombos.contains(combo) {
                self = .heldBySystem
            } else {
                self = .assign(combo)
            }
        }
    }

    /// The enabled shortcuts macOS keeps for itself: Spotlight, Mission Control, screenshots.
    static func systemCombos() -> Set<KeyCombo> {
        var hotKeys: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&hotKeys) == noErr,
              let entries = hotKeys?.takeRetainedValue() as? [[String: Any]]
        else { return [] }
        let modifiers: [(Int, NSEvent.ModifierFlags)] = [(cmdKey, .command), (optionKey, .option), (controlKey, .control), (shiftKey, .shift)]
        return Set(entries.compactMap { entry in
            guard entry[kHISymbolicHotKeyEnabled] as? Bool == true,
                  let keyCode = entry[kHISymbolicHotKeyCode] as? Int,
                  let carbon = entry[kHISymbolicHotKeyModifiers] as? Int
            else { return nil }
            let flags = modifiers.reduce(into: NSEvent.ModifierFlags()) { flags, pair in
                if carbon & pair.0 != 0 { flags.insert(pair.1) }
            }
            return KeyCombo(keyCode: keyCode, modifiers: flags)
        })
    }
}
