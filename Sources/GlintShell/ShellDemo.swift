import AppKit
import GlintCore

/// Demo states for `Glint --demo shell:<state>`, used to screenshot this module's UI
/// against `DemoScene`. Returns false for an unknown state.
public enum ShellDemo {
    public static func present(_ state: String, preferences: Preferences) -> Bool {
        false
    }
}
