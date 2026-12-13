#if DEBUG
import AppKit
import Carbon.HIToolbox
import GlintCore

enum EditorJourney {
    static let editorWindow = "GlintEditor.EditorWindow"

    static func editor(_ v: Verifier) async throws {
        let rect = CaptureJourneys.tileArea(v.fixture)
        try await v.requireFixtureOnTop(covering: rect)
        v.coordinator.perform(.captureArea)
        try await CaptureJourneys.selectArea(rect, in: v)
        let file = try await v.waitFor("the saved capture") { v.savedFiles().first }
        guard let original = Pixels(contentsOf: file) else { throw Failed(reason: "the capture didn't decode") }
        v.checkCrop(original, shows: rect, scale: v.fixture.scale, label: "editor original")
        let card = try await v.waitFor("a preview card") { CaptureJourneys.cards(in: v).first }
        try await v.waitUntilStill(card)
        await v.driver.hover(card, entering: true)
        try await v.driver.click(CGPoint(x: card.frame.maxX - 18, y: card.frame.maxY - 18), in: card)
        let editor = try await v.waitFor("the editor") { v.visibleWindows(named: editorWindow).first }
        try await v.waitUntilStill(editor)
        try await v.requireActive(for: "the editor")
        let key = try? await v.waitFor("the editor to become key", timeout: 3) { editor.isKeyWindow ? true : nil }
        v.check("the editor opens as the key window", expected: "key", observed: key == nil ? "not key" : "key", key != nil)

        let frame = editor.frame
        let shown = Pixels(try await v.windowImage(editor))
        let windowScale = CGFloat(shown.width) / frame.width
        guard let canvas = shownRect(of: original, in: shown) else { throw Failed(reason: "the capture's corner tiles aren't visible in the editor") }
        let (shownAspect, aspect) = (canvas.width / canvas.height, CGFloat(original.width) / CGFloat(original.height))
        v.check("the editor shows the whole capture", expected: String(format: "aspect %.2f", aspect), observed: String(format: "aspect %.2f", shownAspect), abs(shownAspect - aspect) / aspect < 0.02)
        func imagePoint(_ screen: CGPoint) -> CGPoint {
            let ratio = CGFloat(original.width) / canvas.width
            return CGPoint(x: ((screen.x - frame.minX) * windowScale - canvas.minX) * ratio, y: ((frame.maxY - screen.y) * windowScale - canvas.minY) * ratio)
        }
        let start = CGPoint(x: frame.minX + frame.width * 0.35, y: frame.midY)
        let end = CGPoint(x: start.x + frame.width * 0.25, y: start.y - frame.height * 0.12)
        try await v.driver.drag(from: start, to: end, in: editor)
        let before = try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date
        try await v.driver.key(kVK_ANSI_S, "s", flags: .command)
        _ = try await v.waitFor("⌘S to rewrite the capture's file") {
            let now = try? FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date
            return now != before ? true : nil
        }
        await v.driver.settle(.milliseconds(300))
        v.expect("one file, saved in place", v.savedFiles().count, equals: 1)
        guard let edited = Pixels(contentsOf: file) else { throw Failed(reason: "the edited file didn't decode") }
        v.expect("edited size", "\(edited.width)×\(edited.height)", equals: "\(original.width)×\(original.height)")
        let (from, to) = (imagePoint(start), imagePoint(end))
        judgeMarkup(original, edited, from: from, to: to, in: v, label: "saved file")
        v.control("the markup check rejects an unedited file", rejectedBy: "unedited markup covers") { judgeMarkup(original, original, from: from, to: to, in: v, label: "unedited") }
        let tilted = CGPoint(x: from.x + (to.x - from.x) * cos(.pi / 7.2) - (to.y - from.y) * sin(.pi / 7.2), y: from.y + (to.x - from.x) * sin(.pi / 7.2) + (to.y - from.y) * cos(.pi / 7.2))
        v.control("the markup check rejects a drag 25° off", rejectedBy: "tilted markup runs along") { judgeMarkup(original, edited, from: from, to: tilted, in: v, label: "tilted") }
        let shift = CGVector(dx: 0, dy: 40)
        v.control("the markup check rejects a stroke 40 px from the drag", rejectedBy: "shifted markup starts where") {
            judgeMarkup(original, edited, from: CGPoint(x: from.x + shift.dx, y: from.y + shift.dy), to: CGPoint(x: to.x + shift.dx, y: to.y + shift.dy), in: v, label: "shifted")
        }
        v.keepEvidence(file, as: "edited")

        try await v.driver.key(kVK_ANSI_W, "w", flags: .command)
        let closed = try? await v.waitFor("⌘W to close the editor", timeout: 3) { editor.isVisible ? nil : true }
        v.check("⌘W closes the editor", expected: "closed", observed: closed == nil ? "still open" : "closed", closed != nil)
    }

    /// Where the capture sits in an image of the editor window: the box its four corner tiles
    /// span. Rows and columns with only a few matches are dropped, because antialiased edges of
    /// the window's own controls (the red close button) can match a tile color.
    static func shownRect(of original: Pixels, in window: Pixels) -> CGRect? {
        let corners = [(0, 0), (original.width - 1, 0), (0, original.height - 1), (original.width - 1, original.height - 1)].map { original.color(x: $0.0, y: $0.1) }
        let hits = (0..<window.height).flatMap { y in (0..<window.width).compactMap { x in corners.contains { window.color(x: x, y: y).matches($0) } ? (x, y) : nil } }
        let columns = Dictionary(grouping: hits, by: \.0).filter { $0.value.count >= 10 }.keys
        let rows = Dictionary(grouping: hits, by: \.1).filter { $0.value.count >= 10 }.keys
        guard let minX = columns.min(), let maxX = columns.max(), let minY = rows.min(), let maxY = rows.max() else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    /// The changed pixels form one thin arrow from `start` to `end` (image pixels, top-left
    /// origin) with its head at `end`, and nothing changed away from it.
    static func judgeMarkup(_ original: Pixels, _ edited: Pixels, from start: CGPoint, to end: CGPoint, in v: Verifier, label: String) {
        var points: [(x: Double, y: Double)] = []
        for y in 0..<edited.height {
            for x in 0..<edited.width where original.color(x: x, y: y).distance(to: edited.color(x: x, y: y)) > 1600 {
                points.append((Double(x), Double(y)))
            }
        }
        let fraction = Double(points.count) / Double(edited.width * edited.height)
        v.check("\(label) markup covers 0.1%–25% of the image", expected: "0.1%–25%", observed: CardJourneys.percent(fraction), (0.001...0.25).contains(fraction))
        guard points.count > 20 else { return }
        let count = Double(points.count)
        let (meanX, meanY) = (points.map(\.x).reduce(0, +) / count, points.map(\.y).reduce(0, +) / count)
        let (xx, yy, xy) = points.reduce((0.0, 0.0, 0.0)) { sums, point in
            let (dx, dy) = (point.x - meanX, point.y - meanY)
            return (sums.0 + dx * dx, sums.1 + dy * dy, sums.2 + dx * dy)
        }
        let direction = 0.5 * atan2(2 * xy, xx - yy)
        let spread = ((xx - yy) * (xx - yy) + 4 * xy * xy).squareRoot()
        let thinness = (xx + yy - spread) / (xx + yy + spread)
        let farthest = points.map { abs(-($0.x - meanX) * sin(direction) + ($0.y - meanY) * cos(direction)) }.max() ?? 0
        let (degrees, expected) = (direction * 180 / .pi, atan2(end.y - start.y, end.x - start.x) * 180 / .pi)
        v.check("\(label) markup runs along the drag", expected: String(format: "%.1f° ± 6°", expected), observed: String(format: "%.1f°", degrees), abs(degrees - expected) <= 6)
        v.check("\(label) markup is a stroke, not a filled shape", expected: "spread ratio < 0.05", observed: String(format: "%.3f", thinness), thinness < 0.05)
        v.check("\(label) nothing changed away from the stroke", expected: "≤ 40 px from its line", observed: String(format: "%.0f px", farthest), farthest <= 40)

        func gap(to target: CGPoint) -> Double { points.map { hypot($0.x - target.x, $0.y - target.y) }.min() ?? .infinity }
        v.check("\(label) markup starts where the drag started", expected: "≤ 12 px away", observed: String(format: "%.0f px", gap(to: start)), gap(to: start) <= 12)
        v.check("\(label) markup ends where the drag ended", expected: "≤ 12 px away", observed: String(format: "%.0f px", gap(to: end)), gap(to: end) <= 12)
        let length = hypot(end.x - start.x, end.y - start.y)
        func along(_ p: (x: Double, y: Double)) -> Double { ((p.x - start.x) * (end.x - start.x) + (p.y - start.y) * (end.y - start.y)) / length }
        func across(_ p: (x: Double, y: Double)) -> Double { abs((p.x - start.x) * (end.y - start.y) - (p.y - start.y) * (end.x - start.x)) / length }
        let tail = points.filter { along($0) < length * 0.15 }.map(across).max() ?? 0
        let head = points.filter { along($0) > length * 0.85 }.map(across).max() ?? 0
        v.check("\(label) markup has its head at the drag's end", expected: "head at least twice as wide as the tail", observed: String(format: "head %.0f px, tail %.0f px", head, tail), head >= 2 * max(tail, 1))
    }
}
#endif
