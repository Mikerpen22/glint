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
        var props: [AnyObject] = []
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
        case "tour":
            bubble.show()
            let cursor = GhostCursor(at: CGPoint(x: frame.midX, y: frame.midY))
            props = [cursor]
            let drop = CGPoint(x: frame.minX + frame.width * 0.5, y: frame.minY + frame.height * 0.7)
            after(1.2) { Task { await tour(bubble, cursor: cursor, dropAt: drop) } }
        default:
            return false
        }
        // Above normal windows, so the person's own windows never end up in the screenshot.
        retained = [bubble] + props + DemoScene.backdrop(on: screen, level: .floating, coversSystemBars: true)
        return true
    }

    private static func tour(_ bubble: CaptureBubble, cursor: GhostCursor, dropAt drop: CGPoint) async {
        let home = bubble.demoTargets.bubble
        await cursor.glide(to: home, duration: 0.9)
        await click(bubble, at: home)
        try? await Task.sleep(for: .milliseconds(450))
        // An unfinished take fails the recording, so a fan that never opened can't become a GIF.
        let actions = bubble.demoTargets.actions
        guard !actions.isEmpty else { return }
        for (action, point) in actions {
            await cursor.glide(to: point, duration: 0.35)
            bubble.simulateHover(action)
            try? await Task.sleep(for: .milliseconds(250))
        }
        await cursor.glide(to: home, duration: 0.45)
        await click(bubble, at: home)
        try? await Task.sleep(for: .milliseconds(500))
        bubble.simulatePointer(.down, at: home)
        await cursor.glide(to: drop, duration: 1.1) { bubble.simulatePointer(.dragged, at: $0) }
        try? await Task.sleep(for: .milliseconds(700))
        bubble.simulatePointer(.up, at: drop)
        try? await Task.sleep(for: .milliseconds(400))
        await cursor.glide(to: CGPoint(x: drop.x - 120, y: drop.y - 80), duration: 0.6)
        DemoTake.finish()
    }

    private static func click(_ bubble: CaptureBubble, at point: CGPoint) async {
        bubble.simulatePointer(.down, at: point)
        try? await Task.sleep(for: .milliseconds(110))
        bubble.simulatePointer(.up, at: point)
    }

    private static func after(_ seconds: TimeInterval, _ action: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { MainActor.assumeIsolated(action) }
    }
}
