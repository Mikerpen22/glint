import AppKit
import SwiftUI

/// The one spring every Glint surface moves with, so the whole app feels like one thing.
public enum Motion {
    public static let spring = Animation.spring(response: 0.32, dampingFraction: 0.86)

    /// `spring`, or a quick ease when the user turned on Reduce Motion. Works for AppKit too:
    /// `NSAnimationContext.animate(Motion.standard) { window.animator().setFrame(...) }`.
    public static var standard: Animation {
        reduceMotion ? .easeOut(duration: 0.15) : spring
    }

    public static var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
}
