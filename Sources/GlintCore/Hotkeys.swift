import AppKit
import Carbon.HIToolbox

public struct KeyCombo: Codable, Hashable, Sendable {
    public let keyCode: UInt32
    /// Raw value of the device-independent `NSEvent.ModifierFlags`.
    public let modifierBits: UInt

    public init(keyCode: Int, modifiers: NSEvent.ModifierFlags) {
        self.keyCode = UInt32(keyCode)
        self.modifierBits = modifiers.intersection(.deviceIndependentFlagsMask).rawValue
    }

    public var modifiers: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: modifierBits) }

    /// "⌥⇧⌘4", in the order macOS menus print modifiers.
    public var displayString: String { keyCaps.joined() }

    /// One label per key, modifiers first in menu order: ["⌥", "⇧", "⌘", "4"].
    public var keyCaps: [String] {
        let symbols: [(NSEvent.ModifierFlags, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        return symbols.filter { modifiers.contains($0.0) }.map(\.1) + [Self.keyName(for: keyCode)]
    }

    var carbonModifiers: UInt32 {
        let pairs: [(NSEvent.ModifierFlags, Int)] = [(.command, cmdKey), (.option, optionKey), (.control, controlKey), (.shift, shiftKey)]
        return pairs.reduce(0) { bits, pair in modifiers.contains(pair.0) ? bits | UInt32(pair.1) : bits }
    }

    private static let namedKeys: [Int: String] = [
        kVK_Return: "↩", kVK_Tab: "⇥", kVK_Space: "Space", kVK_Delete: "⌫", kVK_Escape: "⎋",
        kVK_ForwardDelete: "⌦", kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
    ]

    /// The key's label on the user's current keyboard layout.
    public static func keyName(for keyCode: UInt32) -> String {
        if let name = namedKeys[Int(keyCode)] { return name }
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let layoutPointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return "?" }
        let layout = Unmanaged<CFData>.fromOpaque(layoutPointer).takeUnretainedValue() as Data
        var deadKeyState: UInt32 = 0
        var characters = [UniChar](repeating: 0, count: 4)
        var length = 0
        let status = layout.withUnsafeBytes { buffer in
            UCKeyTranslate(
                buffer.bindMemory(to: UCKeyboardLayout.self).baseAddress, UInt16(keyCode), UInt16(kUCKeyActionDisplay),
                0, UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeyState, 4, &length, &characters
            )
        }
        guard status == noErr, length > 0 else { return "?" }
        return String(utf16CodeUnits: characters, count: length).uppercased()
    }
}

public enum HotkeyAction: String, CaseIterable, Codable, Sendable {
    case captureArea
    case capturePreviousArea
    case captureWindow
    case captureFullscreen
    case captureText
    case recordScreen

    /// The everyday captures, in menu order. The capture bubble fans out exactly these.
    public static let primaryCaptures: [HotkeyAction] = [.captureArea, .captureWindow, .captureFullscreen, .captureText, .recordScreen]

    public var title: String {
        switch self {
        case .captureArea: "Capture Area"
        case .capturePreviousArea: "Capture Previous Area"
        case .captureWindow: "Capture Window"
        case .captureFullscreen: "Capture Fullscreen"
        case .captureText: "Capture Text"
        case .recordScreen: "Record Screen"
        }
    }

    public var symbolName: String {
        switch self {
        case .captureArea: "rectangle.dashed"
        case .capturePreviousArea: "repeat"
        case .captureWindow: "macwindow"
        case .captureFullscreen: "display"
        case .captureText: "text.viewfinder"
        case .recordScreen: "record.circle"
        }
    }

    /// ⌥⇧⌘ plus the digit macOS uses for the same job, so the system's ⇧⌘3/4/5 keep working
    /// until the user chooses to take them over.
    public var defaultCombo: KeyCombo? {
        let modifiers: NSEvent.ModifierFlags = [.option, .shift, .command]
        switch self {
        case .captureArea: return KeyCombo(keyCode: kVK_ANSI_4, modifiers: modifiers)
        case .captureFullscreen: return KeyCombo(keyCode: kVK_ANSI_3, modifiers: modifiers)
        case .recordScreen: return KeyCombo(keyCode: kVK_ANSI_5, modifiers: modifiers)
        case .captureText: return KeyCombo(keyCode: kVK_ANSI_2, modifiers: modifiers)
        case .capturePreviousArea, .captureWindow: return nil
        }
    }
}

/// System-wide shortcuts through Carbon's RegisterEventHotKey: it needs no Accessibility
/// permission, unlike an event tap.
public final class HotkeyCenter {
    public static let shared = HotkeyCenter()

    public var onTrigger: ((HotkeyAction) -> Void)?
    private var registered: [EventHotKeyRef] = []
    private var actionsByID: [UInt32: HotkeyAction] = [:]
    private var handlerInstalled = false
    private var bindings: [HotkeyAction: KeyCombo] = [:]

    private init() {}

    /// Returns the actions whose combo another app already holds.
    @discardableResult
    public func register(_ bindings: [HotkeyAction: KeyCombo]) -> [HotkeyAction] {
        self.bindings = bindings
        unregisterAll()
        installHandlerIfNeeded()
        return HotkeyAction.allCases.enumerated().compactMap { index, action in
            guard let combo = bindings[action] else { return nil }
            let hotKeyID = EventHotKeyID(signature: Self.signature, id: UInt32(index))
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(combo.keyCode, combo.carbonModifiers, hotKeyID, GetApplicationEventTarget(), 0, &ref)
            guard status == noErr, let ref else { return action }
            registered.append(ref)
            actionsByID[hotKeyID.id] = action
            return nil
        }
    }

    /// Lets a shortcut recorder capture a combo that is currently bound without firing it.
    public func suspend() { unregisterAll() }
    public func resume() { register(bindings) }

    private func unregisterAll() {
        registered.forEach { UnregisterEventHotKey($0) }
        registered = []
        actionsByID = [:]
    }

    private func installHandlerIfNeeded() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { next, event, _ in
            var hotKeyID = EventHotKeyID()
            GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID
            )
            // Other handlers in the app (the bubble's Escape key) register their own hot keys.
            guard hotKeyID.signature == HotkeyCenter.signature else { return CallNextEventHandler(next, event) }
            // Carbon delivers hot key events on the main thread.
            MainActor.assumeIsolated { HotkeyCenter.shared.fire(hotKeyID.id) }
            return noErr
        }, 1, &eventType, nil, nil)
    }

    private func fire(_ id: UInt32) {
        guard let action = actionsByID[id] else { return }
        onTrigger?(action)
    }

    nonisolated private static let signature = OSType(0x474C_4E54) // "GLNT"
}
