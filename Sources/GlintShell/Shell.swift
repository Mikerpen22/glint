import AppKit
import GlintCore

public struct QuickAccessActions {
    public var annotate: (Screenshot) -> Void
    public var exportGIF: (Recording) -> Void

    public init(annotate: @escaping (Screenshot) -> Void, exportGIF: @escaping (Recording) -> Void) {
        self.annotate = annotate
        self.exportGIF = exportGIF
    }
}

/// The stack of floating preview cards that appears after each capture.
public final class QuickAccess {
    public init(preferences: Preferences, actions: QuickAccessActions) {}

    public func show(_ item: CaptureItem) {}

    /// Swaps in a newer version of a card's item, matched by `id`, after it was edited.
    public func update(_ item: CaptureItem) {}
}

public enum Pin {
    public static func show(_ screenshot: Screenshot) {}
}

public enum SettingsWindow {
    public static func show(preferences: Preferences) {}
}

public enum PermissionWindow {
    public static func show() {}
}

public enum Toast {
    public static func show(_ message: String, symbol: String) {}
}
