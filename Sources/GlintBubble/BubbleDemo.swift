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
            preferences: preferences,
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
        // Above normal windows, so the person's own windows never end up in the screenshot.
        retained = [bubble] + DemoScene.backdrop(on: screen, level: .floating, coversSystemBars: true)
        return true
    }

    private static func after(_ seconds: TimeInterval, _ action: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { MainActor.assumeIsolated(action) }
    }
}
