import AppKit
import Carbon.HIToolbox
import GlintCore
import ImageIO

enum CaptureJourneys {
    static let overlayPanel = "GlintOverlay.OverlayPanel"

    static func tileArea(_ fixture: FixtureSpec) -> CGRect { fixture.global(fromWindowLocal: CGRect(x: 80, y: 250, width: 300, height: 150)) }

    static let copies: (Preferences) -> Void = { $0.copyToClipboard = true }

    static func area(_ v: Verifier) async throws {
        let rect = tileArea(v.fixture)
        try await v.requireFixtureOnTop(covering: rect)
        v.clearClipboard()
        v.coordinator.perform(.captureArea)
        try await selectArea(rect, in: v)
        let file = try await v.waitFor("the saved capture") { v.savedFiles().first }
        checkFile(file, shows: rect, in: v, label: "area")
        try await v.checkClipboardImage(shows: rect, label: "area clipboard")
        let card = try? await v.waitFor("a preview card", timeout: 3) { cards(in: v).first }
        check(card: card, in: v)
        guard let pixels = Pixels(contentsOf: file) else { return }
        let scale = v.fixture.scale
        let shift = 2 / scale
        v.control("the crop checker rejects the area 2 px to the right", rejectedBy: "edge") { v.checkCrop(pixels, shows: rect.offsetBy(dx: shift, dy: 0), scale: scale, label: "shifted x") }
        v.control("the crop checker rejects the area 2 px lower", rejectedBy: "edge") { v.checkCrop(pixels, shows: rect.offsetBy(dx: 0, dy: -shift), scale: scale, label: "shifted y") }
        v.control("the crop checker rejects a wrong scale", rejectedBy: "size") { v.checkCrop(pixels, shows: rect, scale: scale == 1 ? 2 : 1, label: "wrong scale") }
        v.control("the crop checker rejects the image upside down", rejectedBy: "every flat fixture pixel") { v.checkCrop(pixels.flippedVertically(), shows: rect, scale: scale, label: "flipped") }
        let patch = pixels.painting(CGRect(x: pixels.width / 2, y: pixels.height / 4, width: 16, height: 16), RGB(60, 60, 60))
        v.control("the crop checker rejects a 16 px patch of another window", rejectedBy: "every flat fixture pixel") { v.checkCrop(patch, shows: rect, scale: scale, label: "patched") }
    }

    static func previousArea(_ v: Verifier) async throws {
        let rect = tileArea(v.fixture)
        try await v.requireFixtureOnTop(covering: rect)
        v.coordinator.perform(.captureArea)
        try await selectArea(rect, in: v)
        _ = try await v.waitFor("the first capture") { v.savedFiles().first }
        try await v.waitForOverlayToClose()
        try await v.requireFixtureOnTop(covering: rect)
        v.coordinator.perform(.capturePreviousArea)
        _ = try await v.waitFor("the selection overlay") { v.visibleWindows(named: overlayPanel).first }
        await v.driver.settle(.milliseconds(300))
        try await v.driver.key(kVK_Return, "\r")
        let second = try await v.waitFor("the second capture") { v.savedFiles().dropFirst().first }
        checkFile(second, shows: rect, in: v, label: "previous area")
    }

    static func window(_ v: Verifier) async throws {
        let frame = v.fixture.windowFrame
        try await v.requireFixtureOnTop(covering: frame)
        v.coordinator.perform(.captureWindow)
        let center = CGPoint(x: frame.midX, y: frame.midY)
        let overlay = try await v.waitFor("the selection overlay") { v.driver.window(at: center).flatMap { v.visibleWindows(named: overlayPanel).contains($0) ? $0 : nil } }
        try await v.driver.move(to: center, in: overlay)
        try await v.driver.click(center, in: overlay)
        let file = try await v.waitFor("the window capture") { v.savedFiles().first }
        checkFile(file, shows: frame, in: v, label: "window")
        guard let pixels = Pixels(contentsOf: file) else { return }
        let scale = v.fixture.scale
        let text = v.fixture.textFrame
        let overText = pixels.painting(CGRect(x: (text.minX - frame.minX + 300) * scale, y: (frame.maxY - text.maxY + 20) * scale, width: 16, height: 16), RGB(220, 40, 40))
        v.control("the crop checker rejects a colored patch over the text strip", rejectedBy: "strips hold only grays") { v.checkCrop(overText, shows: frame, scale: scale, label: "patched text") }
    }

    static func fullscreen(_ v: Verifier) async throws {
        let rect = v.fixture.global(fromWindowLocal: CGRect(x: 26, y: 218, width: 628, height: 204))
        try await v.requireFixtureOnTop(covering: rect)
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }), screen.frame.contains(rect) else {
            throw Inconclusive(reason: "the pointer is on a display without the fixture")
        }
        let pin = try await pinOverFixture(in: v)
        v.check("a pin covers fixture tiles", expected: "overlap", observed: "\(pin.frame.intersection(rect).size)", pin.frame.intersection(rect).height > 40)
        let earlier = Set(v.savedFiles())
        try await v.requireFixtureOnTop(covering: rect)
        v.coordinator.perform(.captureFullscreen)
        let realScreen = try await v.waitFor("the fullscreen capture") { v.savedFiles().first { !earlier.contains($0) } }
        defer { try? FileManager.default.removeItem(at: realScreen) }
        guard let source = CGImageSourceCreateWithURL(realScreen as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return v.check("fullscreen file decodes", expected: "an image", observed: realScreen.lastPathComponent, false)
        }
        let scale = v.fixture.scale
        v.expect("fullscreen size", "\(image.width)×\(image.height)", equals: "\(Int(screen.frame.width * scale))×\(Int(screen.frame.height * scale))")
        let region = CGRect(x: (rect.minX - screen.frame.minX) * scale, y: (screen.frame.maxY - rect.maxY) * scale, width: rect.width * scale, height: rect.height * scale)
        guard let fixturePart = image.cropping(to: region) else { return v.check("fixture region inside the capture", expected: "\(region)", observed: "outside", false) }
        v.checkCrop(Pixels(fixturePart), shows: rect, scale: scale, label: "fullscreen under a pin")
    }

    private static func pinOverFixture(in v: Verifier) async throws -> NSWindow {
        v.coordinator.perform(.captureArea)
        try await selectArea(tileArea(v.fixture), in: v)
        let card = try await v.waitFor("a preview card") { cards(in: v).first }
        try await v.waitUntilStill(card)
        await v.driver.hover(card, entering: true)
        try await v.driver.click(CardJourneys.Button.pin.point(on: card), in: card)
        let pin = try await v.waitFor("a pin") { v.visibleWindows(named: CardJourneys.pinPanel).first }
        try await v.waitUntilStill(pin)
        try v.requirePointerOff(pin, "the pin, which opens at the screen's center")
        return pin
    }

    static func text(_ v: Verifier) async throws {
        let rect = v.fixture.textFrame
        try await v.requireFixtureOnTop(covering: rect)
        v.clearClipboard()
        v.coordinator.perform(.captureText)
        try await selectArea(rect, in: v)
        await v.checkClipboardText(equals: v.fixture.textLines, label: "lines copied by Capture Text")
        v.expect("nothing saved for Capture Text", v.savedFiles().count, equals: 0)
        let fixtureWindow = try await ScreenCapturer.captureWindow(WindowTarget(id: CGWindowID(v.fixture.windowID), frame: v.fixture.windowFrame, appName: "fixture", title: ""), includeShadow: false)
        let scale = v.fixture.scale
        let local = CGRect(x: (rect.minX - v.fixture.windowFrame.minX) * scale, y: (v.fixture.windowFrame.maxY - rect.maxY) * scale, width: rect.width * scale, height: rect.height * scale)
        guard let crop = fixtureWindow.image.cropping(to: local) else { return }
        v.expect("lines the recognizer reads straight from the fixture", lines(try await TextRecognizer.text(in: crop)), equals: v.fixture.textLines)
    }

    static func lines(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
    }

    static func selectArea(_ rect: CGRect, in v: Verifier) async throws {
        let start = CGPoint(x: rect.minX, y: rect.maxY)
        _ = try await v.waitFor("the selection overlay") { v.driver.window(at: start).flatMap { v.visibleWindows(named: overlayPanel).contains($0) ? $0 : nil } }
        try await v.driver.drag(from: start, to: CGPoint(x: rect.maxX, y: rect.minY))
        await v.driver.settle(.milliseconds(300))
        if !v.visibleWindows(named: overlayPanel).isEmpty {
            try await v.driver.key(kVK_Return, "\r")
        }
    }

    static func checkFile(_ file: URL, shows rect: CGRect, in v: Verifier, label: String) {
        guard let pixels = Pixels(contentsOf: file) else {
            return v.check("\(label) file decodes", expected: "an image", observed: file.lastPathComponent, false)
        }
        v.checkCrop(pixels, shows: rect, scale: v.fixture.scale, label: label)
        let properties = CGImageSourceCreateWithURL(file as CFURL, nil).flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [CFString: Any] }
        v.expect("\(label) DPI", properties?[kCGImagePropertyDPIWidth] as? Double, equals: 72 * v.fixture.scale)
        v.keepEvidence(file, as: label)
    }

    static func cards(in v: Verifier) -> [NSWindow] {
        v.visibleWindows(named: CardJourneys.cardPanel).filter { $0.level == .floating }
    }

    static func check(card: NSWindow?, in v: Verifier) {
        let visible = NSScreen.screens.first { $0.frame.contains(card?.frame.origin ?? .zero) }?.visibleFrame ?? .zero
        let observed = card.map { "at \(Int($0.frame.minX - visible.minX)),\(Int($0.frame.minY - visible.minY)) from the bottom-left" } ?? "no card"
        let nearCorner = card.map { $0.frame.minX - visible.minX < 60 && $0.frame.minY - visible.minY < 60 } ?? false
        v.check("preview card shown at the bottom-left", expected: "a card within 60 pt of the corner", observed: observed, nearCorner)
    }
}
