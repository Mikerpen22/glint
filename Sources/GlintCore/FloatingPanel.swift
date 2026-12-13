import AppKit

/// The borderless, transparent, non-activating panel every floating surface in Glint is built
/// on: preview cards, pins, toasts, recording chrome and the capture bubble. It shows on every
/// Space and over full-screen apps, stays up when another app is active, and never activates
/// Glint.
open class FloatingPanel: NSPanel {
    public enum Focus {
        /// Never becomes key, so the app the user is working in keeps keyboard focus.
        case never
        /// Becomes key only when a click lands on a view that needs the keyboard.
        case whenNeeded
        /// Becomes key on any click.
        case onClick
    }

    private let focus: Focus
    private let constrainsToScreen: Bool

    /// - Parameters:
    ///   - stationary: Stays in place and visible in Mission Control, instead of being arranged
    ///     with the other windows.
    ///   - constrainsToScreen: Lets AppKit move the panel down when its top edge overlaps the
    ///     menu bar.
    public init(
        level: NSWindow.Level, focus: Focus, hasShadow: Bool = false, stationary: Bool = true, constrainsToScreen: Bool = true
    ) {
        self.focus = focus
        self.constrainsToScreen = constrainsToScreen
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        self.level = level
        self.hasShadow = hasShadow
        collectionBehavior = stationary
            ? [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            : [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        becomesKeyOnlyIfNeeded = focus == .whenNeeded
        isOpaque = false
        backgroundColor = .clear
        hidesOnDeactivate = false
        // Glint is never the active app while its panels float, so tooltips need this.
        allowsToolTipsWhenApplicationIsInactive = true
        isReleasedWhenClosed = false
        animationBehavior = .none
    }

    override public var canBecomeKey: Bool { focus != .never }

    override public func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        constrainsToScreen ? super.constrainFrameRect(frameRect, to: screen) : frameRect
    }
}
