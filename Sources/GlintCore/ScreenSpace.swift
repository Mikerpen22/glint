import AppKit

/// Glint keeps every rectangle in AppKit's global space: origin at the bottom-left of the
/// primary display, y pointing up. ScreenCaptureKit and CGWindowList use Quartz space
/// (origin at the top-left of the primary display, y pointing down). Convert only at the
/// calls into those APIs, so no other code has to know Quartz space exists.
public enum ScreenSpace {
    public static func flip(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// `NSScreen.screens[0]` is always the display that holds the menu bar.
    public static var primaryHeight: CGFloat {
        NSScreen.screens.first?.frame.height ?? 0
    }

    public static func displayID(of screen: NSScreen) -> CGDirectDisplayID? {
        screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }

    public static func screen(containing point: CGPoint) -> NSScreen? {
        NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) }
    }
}
