import AppKit

/// The app icon's mark (an aperture of six blades inside a ring) as a template image, so the
/// menu bar and the capture bubble carry the same mark as the app icon.
public enum BrandGlyph {
    public static func image(size: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let outer = rect.width * 0.46
            let ring = max(1.2, rect.width * 0.075)
            let gap = max(1, rect.width * 0.05)
            let blades = outer - ring - gap
            let opening = blades * 0.45
            func circle(_ radius: CGFloat) -> NSBezierPath {
                NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            }
            NSColor.black.set()
            let rim = circle(outer - ring / 2)
            rim.lineWidth = ring
            rim.stroke()

            // Clockwise, so the blades turn the same way as the icon's.
            let corners = (0..<6).map { k -> CGPoint in
                let angle = -CGFloat(k) * .pi / 3
                return CGPoint(x: center.x + opening * cos(angle), y: center.y + opening * sin(angle))
            }
            func direction(_ from: CGPoint, _ to: CGPoint) -> CGVector {
                let length = hypot(to.x - from.x, to.y - from.y)
                return CGVector(dx: (to.x - from.x) / length, dy: (to.y - from.y) / length)
            }
            // Each blade is the wedge outside one corner of the opening, between the two sides
            // that meet there, pushed out by `gap` and cut off by the disc.
            NSGraphicsContext.saveGraphicsState()
            circle(blades).addClip()
            let reach = rect.width * 2
            for (index, corner) in corners.enumerated() {
                let incoming = direction(corners[(index + 5) % 6], corner)
                let outgoing = direction(corner, corners[(index + 1) % 6])
                let bisector = direction(.zero, CGPoint(x: incoming.dx + outgoing.dx, y: incoming.dy + outgoing.dy))
                let apex = CGPoint(x: corner.x + bisector.dx * gap, y: corner.y + bisector.dy * gap)
                let blade = NSBezierPath()
                blade.move(to: apex)
                blade.line(to: CGPoint(x: apex.x + incoming.dx * reach, y: apex.y + incoming.dy * reach))
                blade.line(to: CGPoint(x: apex.x + outgoing.dx * reach, y: apex.y + outgoing.dy * reach))
                blade.close()
                blade.fill()
            }
            NSGraphicsContext.restoreGraphicsState()
            return true
        }
        image.isTemplate = true
        return image
    }
}
