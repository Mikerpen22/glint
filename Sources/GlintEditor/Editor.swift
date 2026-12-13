import AppKit
import GlintCore

public enum Editor {
    /// Opens a markup window for `screenshot`. `onUpdate` receives the flattened result each
    /// time the user copies or saves it, carrying the original `id` and `fileURL`.
    public static func open(_ screenshot: Screenshot, preferences: Preferences, onUpdate: @escaping (Screenshot) -> Void) {
        EditorWindowController.show(screenshot, preferences: preferences, onUpdate: onUpdate)
    }
}
