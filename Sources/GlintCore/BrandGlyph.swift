import AppKit

/// The app icon's mark (four viewfinder corners around a winking face) as a template image, so
/// the menu bar and the capture bubble carry the same character as the app icon.
public enum BrandGlyph {
    public static func image(size: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            let line = max(1.4, rect.width * 0.085)
            let box = rect.insetBy(dx: line / 2 + rect.width * 0.03, dy: line / 2 + rect.width * 0.03)
            let arm = box.width * 0.3
            let radius = box.width * 0.15

            let frame = NSBezierPath()
            frame.lineWidth = line
            frame.lineCapStyle = .round
            frame.lineJoinStyle = .round
            let corners: [(corner: CGPoint, horizontal: CGFloat, vertical: CGFloat)] = [
                (CGPoint(x: box.minX, y: box.maxY), 1, -1),
                (CGPoint(x: box.maxX, y: box.maxY), -1, -1),
                (CGPoint(x: box.maxX, y: box.minY), -1, 1),
                (CGPoint(x: box.minX, y: box.minY), 1, 1),
            ]
            for (corner, horizontal, vertical) in corners {
                frame.move(to: CGPoint(x: corner.x, y: corner.y + vertical * arm))
                frame.appendArc(from: corner, to: CGPoint(x: corner.x + horizontal * arm, y: corner.y), radius: radius)
                frame.line(to: CGPoint(x: corner.x + horizontal * arm, y: corner.y))
            }
            NSColor.black.setStroke()
            frame.stroke()

            // The icon's face (an open eye, a wink and a smile), laid out on a 36-point grid
            // that matches the icon's art.
            let unit = rect.width / 36
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * unit, y: rect.maxY - y * unit) }
            NSColor.black.setFill()
            NSBezierPath(ovalIn: NSRect(x: rect.minX + 10.8 * unit, y: rect.maxY - 20 * unit, width: 5.2 * unit, height: 6.8 * unit)).fill()
            for (from, control, to, width) in [
                (point(20.2, 17.2), point(22.8, 13.4), point(25.4, 17.2), 2.6 * unit),
                (point(16.1, 23.2), point(18.1, 25.6), point(20.1, 23.2), 2.2 * unit),
            ] {
                let stroke = NSBezierPath()
                stroke.lineWidth = width
                stroke.lineCapStyle = .round
                stroke.move(to: from)
                stroke.curve(to: to, controlPoint: control)
                stroke.stroke()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
