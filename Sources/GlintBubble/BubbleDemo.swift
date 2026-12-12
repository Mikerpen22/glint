import AppKit
import GlintCore

/// Demo states for `Glint --demo bubble:<state>`, used to screenshot this module's UI
/// against `DemoScene`. Returns false for an unknown state.
public enum BubbleDemo {
    private static var retained: [AnyObject] = []

    public static func present(_ state: String, preferences: Preferences) -> Bool {
        guard let screen = NSScreen.screens.first else { return false }
        let scene = DemoScene.make(on: screen)
        let bubble = CaptureBubble(
            actions: BubbleActions(perform: { _ in }, captureWindow: { _ in }, stopRecording: {}, dismiss: {}),
            defaults: nil,
            windowSource: { scene.windows }
        )
        let frame = screen.frame
        switch state {
        case "rest":
            bubble.show()
        case "expanded":
            bubble.show()
            after(0.4) { bubble.expand() }
        case "expanded-hover":
            bubble.show()
            after(0.4) {
                bubble.expand()
                bubble.simulateHover(.captureWindow)
            }
        case "dragging":
            bubble.show()
            // Over the Editor window, clear of the Charts window in front of it.
            after(0.4) { bubble.simulateDrag(to: CGPoint(x: frame.minX + frame.width * 0.5, y: frame.minY + frame.height * 0.7)) }
        case "dismissing":
            bubble.show()
            after(0.4) { bubble.simulateDrag(to: BubbleLayout.dismissCenter(in: screen.visibleFrame).offset(by: CGVector(dx: 40, dy: 50))) }
        case "recording":
            bubble.show()
            bubble.setRecording(since: Date(timeIntervalSinceNow: -83))
        default:
            return false
        }
        retained = [bubble, backdrop(scene.display.image, on: screen)]
        return true
    }

    /// The synthetic desktop behind the bubble, so screenshots show known windows and never
    /// the real screen.
    private static func backdrop(_ image: CGImage, on screen: NSScreen) -> NSWindow {
        let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        // Click-through and above normal windows, so the person using this Mac can keep
        // working and their own windows never end up in the screenshot.
        window.ignoresMouseEvents = true
        window.level = .floating
        let view = NSView()
        view.wantsLayer = true
        view.layer?.contents = image
        view.layer?.contentsGravity = .resize
        // DemoScene's wallpaper gradient stops short of the top-right corner; continue its
        // last color there instead of showing the window background.
        view.layer?.backgroundColor = CGColor(srgbRed: 0.10, green: 0.20, blue: 0.52, alpha: 1)
        window.contentView = view
        window.setFrame(screen.frame, display: true)
        window.orderFrontRegardless()
        return window
    }

    private static func after(_ seconds: TimeInterval, _ action: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { MainActor.assumeIsolated(action) }
    }
}
