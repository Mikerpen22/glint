import AppKit
import SwiftUI

/// Glint's one accent: the orange of its icon. Set explicitly, because `Color.accentColor`
/// follows whatever accent the person picked for macOS.
public enum Accent {
    public static let nsColor = NSColor.systemOrange
    public static let color = Color(nsColor: nsColor)
    /// Orange text and thin symbols on a window or glass background. System orange is about 2:1
    /// on white, so the light appearance uses a deeper orange that clears 4.5:1.
    public static let text = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? .systemOrange
            : NSColor(srgbRed: 0.66, green: 0.30, blue: 0, alpha: 1)
    })
    /// Text and symbols drawn on a solid accent fill. White on orange is about 2:1, too faint to read.
    public static let onFill = Color.black
}
