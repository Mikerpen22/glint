import AppKit
import Carbon.HIToolbox
import GlintCore

enum CardJourneys {
    static let pinPanel = "GlintShell.PinPanel"
    static let cardPanel = "GlintShell.FloatingPanel"

    static let buttonsOnly: (Preferences) -> Void = { preferences in
        preferences.saveToDisk = false
        preferences.copyToClipboard = false
    }

    enum Button {
        case close, pin, copy, save

        func point(on card: NSWindow) -> CGPoint {
            let size = card.frame.size
            let local: CGPoint = switch self {
            case .close: CGPoint(x: 18, y: 18)
            case .pin: CGPoint(x: 18, y: size.height - 18)
            case .copy: CGPoint(x: size.width / 2, y: size.height / 2 - 15)
            case .save: CGPoint(x: size.width / 2, y: size.height / 2 + 15)
            }
            return CGPoint(x: card.frame.minX + local.x, y: card.frame.maxY - local.y)
        }
    }

    static func cards(_ v: Verifier) async throws {
        let rect = CaptureJourneys.tileArea(v.fixture)
        try await v.requireFixtureOnTop(covering: rect)
        v.clearClipboard()
        let card = try await capture(rect, in: v)
        v.expect("nothing saved before Save", v.savedFiles().count, equals: 0)
        v.expect("clipboard empty before Copy", v.clipboardImage() == nil, equals: true)

        let hovered = try await checkHover(card, in: v)
        try await v.driver.click(Button.save.point(on: card), in: card)
        let file = try await v.waitFor("the file Save writes") { v.savedFiles().first }
        CaptureJourneys.checkFile(file, shows: rect, in: v, label: "card save")
        v.keepEvidence(hovered, as: "hovered-card")

        try await v.driver.click(Button.pin.point(on: card), in: card)
        let pin = try await v.waitFor("a pin") { v.visibleWindows(named: pinPanel).first }
        try await v.waitUntilStill(pin)
        try v.requirePointerOff(pin, "the pin, which opens at the screen's center")
        try await checkPin(pin, shows: rect, in: v)

        v.clearClipboard()
        await v.driver.hover(card, entering: true)
        try await v.driver.click(Button.copy.point(on: card), in: card)
        try await v.checkClipboardImage(shows: rect, label: "card copy")
        let gone = try? await v.waitFor("the copied card to leave", timeout: 3) { CaptureJourneys.cards(in: v).isEmpty ? true : nil }
        v.check("Copy dismisses the card", expected: "no card", observed: gone == nil ? "still shown" : "no card", gone != nil)

        try await v.requireFixtureOnTop(covering: rect)
        let second = try await capture(rect, in: v)
        await v.driver.hover(second, entering: true)
        try await v.driver.click(Button.close.point(on: second), in: second)
        let closed = try? await v.waitFor("the closed card to leave", timeout: 3) { CaptureJourneys.cards(in: v).isEmpty ? true : nil }
        v.check("Close dismisses the card", expected: "no card", observed: closed == nil ? "still shown" : "no card", closed != nil)
    }

    private static func capture(_ rect: CGRect, in v: Verifier) async throws -> NSWindow {
        v.coordinator.perform(.captureArea)
        try await CaptureJourneys.selectArea(rect, in: v)
        let card = try await v.waitFor("a preview card") { CaptureJourneys.cards(in: v).first }
        try await v.waitUntilStill(card)
        return card
    }

    private static func checkHover(_ card: NSWindow, in v: Verifier) async throws -> CGImage {
        let resting = Pixels(try await v.windowImage(card))
        let idle = changedFraction(resting, Pixels(try await v.windowImage(card)))
        v.check("card holds still without hover", expected: "< 1% of pixels change", observed: percent(idle), idle < 0.01)
        await v.driver.hover(card, entering: false)
        await v.driver.hover(card, entering: true)
        let hoveredImage = try await v.windowImage(card)
        func judgeShown(_ hovered: Pixels, _ name: String) {
            let shown = changedFraction(resting, hovered)
            v.check(name, expected: "> 30% of pixels change", observed: percent(shown), shown > 0.3)
        }
        judgeShown(Pixels(hoveredImage), "hover shows the card's actions")
        v.control("the hover check rejects a card that didn't change", rejectedBy: "unchanged card") { judgeShown(resting, "unchanged card") }
        await v.driver.hover(card, entering: false)
        let left = changedFraction(resting, Pixels(try await v.windowImage(card)))
        v.check("leaving hides the actions", expected: "< 1% of pixels differ from resting", observed: percent(left), left < 0.01)
        await v.driver.hover(card, entering: true)
        return hoveredImage
    }

    private static func checkPin(_ pin: NSWindow, shows rect: CGRect, in v: Verifier) async throws {
        v.expect("pin size (points)", pin.frame.size, equals: rect.size)
        let image = try await v.windowImage(pin)
        let pinCornerRadius: CGFloat = 10
        let continuousCornerReach = pinCornerRadius * 1.6
        let hairline: CGFloat = 1
        let straightEdges = rect.insetBy(dx: continuousCornerReach, dy: continuousCornerReach)
        v.checkCrop(Pixels(image), shows: rect, scale: v.fixture.scale, label: "pin") { point in
            !rect.insetBy(dx: hairline, dy: hairline).contains(point)
                || (!(straightEdges.minX...straightEdges.maxX).contains(point.x) && !(straightEdges.minY...straightEdges.maxY).contains(point.y))
        }
        v.keepEvidence(image, as: "pin")
        v.clearClipboard()
        try await v.driver.click(CGPoint(x: pin.frame.midX, y: pin.frame.midY), in: pin)
        v.check("clicking a pin makes it key", expected: "key", observed: pin.isKeyWindow ? "key" : "not key", pin.isKeyWindow)
        try await v.driver.key(kVK_ANSI_C, "c", flags: .command)
        try await v.checkClipboardImage(shows: rect, label: "pin ⌘C")
        v.check("the pin stays key after ⌘C", expected: "key", observed: pin.isKeyWindow ? "key" : "not key", pin.isKeyWindow)
        try await v.driver.key(kVK_Escape, "\u{1b}")
        let closed = try? await v.waitFor("the pin to close", timeout: 3) { pin.isVisible ? nil : true }
        v.check("Escape closes the pin", expected: "closed", observed: closed == nil ? "still open" : "closed", closed != nil)
    }

    static func changedFraction(_ a: Pixels, _ b: Pixels) -> Double {
        guard a.width == b.width, a.height == b.height, a.width > 0 else { return 1 }
        var changed = 0
        for y in stride(from: 0, to: a.height, by: 2) {
            for x in stride(from: 0, to: a.width, by: 2) where a.color(x: x, y: y).distance(to: b.color(x: x, y: y)) > 1600 {
                changed += 1
            }
        }
        return Double(changed) / Double(((a.width + 1) / 2) * ((a.height + 1) / 2))
    }

    static func percent(_ fraction: Double) -> String { String(format: "%.1f%%", fraction * 100) }
}
