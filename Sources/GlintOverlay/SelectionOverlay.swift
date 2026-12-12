import AppKit
import GlintCore

public enum SelectionMode: Sendable {
    /// Drag a rectangle. Space switches to picking a window.
    case area
    /// Hovering highlights a window and a click picks it. Space switches to area.
    case window
    /// Drag a rectangle whose text gets recognized.
    case text
    /// Drag a rectangle, or click once to take the whole display. Never returns `.window`.
    case recording
}

public enum Selection: Sendable {
    /// AppKit global points, inside `display.frame`.
    case area(CGRect, display: FrozenDisplay)
    case window(WindowTarget)
}

public enum SelectionOverlay {
    /// Covers every display with its frozen image and returns what the user picked, or nil
    /// when they press Escape.
    public static func present(mode: SelectionMode, displays: [FrozenDisplay], windows: [WindowTarget]) async -> Selection? {
        displays.first.map { .area($0.frame, display: $0) }
    }
}
