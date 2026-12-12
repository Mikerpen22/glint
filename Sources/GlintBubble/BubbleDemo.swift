import AppKit
import GlintCore

/// Demo states for `Glint --demo bubble:<state>`, used to screenshot this module's UI
/// against `DemoScene`. Returns false for an unknown state.
public enum BubbleDemo {
    public static func present(_ state: String, preferences: Preferences) -> Bool {
        false
    }
}
