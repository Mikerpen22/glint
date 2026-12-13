import AppKit
import Carbon.HIToolbox
import Testing

@testable import GlintShell

struct PinGeometryTests {
    @Test func opensAtPointSizeAndShrinksOnlyWhatDoesNotFit() {
        let screen = CGSize(width: 1000, height: 800)

        #expect(PinGeometry.initialScale(for: CGSize(width: 400, height: 300), on: screen) == 1)
        #expect(PinGeometry.initialScale(for: CGSize(width: 1600, height: 400), on: screen) == 0.5)
        #expect(PinGeometry.initialScale(for: CGSize(width: 400, height: 1280), on: screen) == 0.5)
    }

    @Test func zoomStaysBetweenItsLimits() {
        #expect(PinGeometry.scale(1, zoomedBy: 100, baseWidth: 400) == 5)
        #expect(PinGeometry.scale(1, zoomedBy: 0.001, baseWidth: 400) == 0.2)
        // Already narrower than the minimum: it may grow but never shrink.
        #expect(PinGeometry.scale(1, zoomedBy: 0.5, baseWidth: 40) == 1)
    }

    @Test func zoomKeepsThePointUnderThePointerInPlace() {
        let frame = CGRect(x: 100, y: 100, width: 200, height: 100)
        let zoomed = PinGeometry.frame(frame, resizedTo: CGSize(width: 400, height: 200), around: CGPoint(x: 150, y: 175))

        // The anchor was a quarter across and three quarters up, and still is.
        #expect(zoomed == CGRect(x: 50, y: 25, width: 400, height: 200))
    }
}

struct PinPanelTests {
    /// Handed straight to an off-screen panel; nothing is posted to the system.
    private func key(_ code: Int, _ characters: String, _ modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: UInt16(code)
        ))
    }

    @Test func escapeClosesAndCommandCCopies() throws {
        _ = NSApplication.shared
        let panel = PinPanel()
        var commands: [String] = []
        panel.onClose = { commands.append("close") }
        panel.onCopy = { commands.append("copy") }

        _ = panel.performKeyEquivalent(with: try key(kVK_ANSI_C, "c", .command))
        panel.sendEvent(try key(kVK_Escape, "\u{1b}"))

        #expect(commands == ["copy", "close"])
    }
}
