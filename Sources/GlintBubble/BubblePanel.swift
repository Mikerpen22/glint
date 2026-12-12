import AppKit
import Carbon.HIToolbox
import GlintCore

/// A borderless, transparent, non-activating panel that floats on every Space and over
/// full-screen apps, and never becomes key, so the app the user is working in keeps focus.
final class BubblePanel: NSPanel {
    init(level: NSWindow.Level) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isFloatingPanel = true
        // After isFloatingPanel, which resets the level to .floating.
        self.level = level
        hidesOnDeactivate = false
        isMovable = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

enum MousePhase {
    case down
    case dragged
    case up
}

/// Takes every click in the bubble panel and reports it in global coordinates, so the
/// bubble can follow the pointer while its own window moves underneath it.
final class BubbleInputView: NSView {
    var onMouse: ((MousePhase, CGPoint, TimeInterval) -> Void)?

    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) { onMouse?(.down, NSEvent.mouseLocation, event.timestamp) }
    override func mouseDragged(with event: NSEvent) { onMouse?(.dragged, NSEvent.mouseLocation, event.timestamp) }
    override func mouseUp(with event: NSEvent) { onMouse?(.up, NSEvent.mouseLocation, event.timestamp) }
}

/// Escape closes the fan without the bubble taking keyboard focus: a Carbon hot key needs
/// no Accessibility permission, and it is held only while the fan is open.
final class EscapeKey {
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private static var action: (() -> Void)?
    private static let signature = OSType(0x474C_4242) // "GLBB"

    func register(_ action: @escaping () -> Void) {
        guard hotKey == nil else { return }
        Self.action = action
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        // Installed fresh on every open so it runs before HotkeyCenter's handler, which
        // swallows every hot key event it sees.
        InstallEventHandler(GetApplicationEventTarget(), { next, event, _ in
            var hotKeyID = EventHotKeyID()
            GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID
            )
            // Carbon delivers hot key events on the main thread.
            let handled = MainActor.assumeIsolated {
                guard hotKeyID.signature == EscapeKey.signature else { return false }
                EscapeKey.action?()
                return true
            }
            return handled ? noErr : CallNextEventHandler(next, event)
        }, 1, &eventType, nil, &handler)
        RegisterEventHotKey(
            UInt32(kVK_Escape), 0, EventHotKeyID(signature: Self.signature, id: 1),
            GetApplicationEventTarget(), 0, &hotKey
        )
    }

    func unregister() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
        hotKey = nil
        handler = nil
        Self.action = nil
    }
}

/// The resting center, remembered across launches. A nil store remembers nothing (demos).
struct BubblePositionStore {
    let defaults: UserDefaults?
    private static let key = "GlintBubble.restCenter"

    func load() -> CGPoint? {
        guard let values = defaults?.array(forKey: Self.key) as? [Double], values.count == 2 else { return nil }
        return CGPoint(x: values[0], y: values[1])
    }

    func save(_ center: CGPoint) {
        defaults?.set([Double(center.x), Double(center.y)], forKey: Self.key)
    }
}
