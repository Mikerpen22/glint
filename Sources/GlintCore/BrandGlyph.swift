import AppKit

/// The app icon's mark (four viewfinder corners around a glint) as a template image, so the
/// menu bar and the capture bubble carry the same symbol as the Dock.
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

            // Each quarter of the four-point star bows inward through two control points,
            // matching the curve in the icon's glint.svg.
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let reach = rect.width * 0.2
            let star = NSBezierPath()
            let tips = [CGPoint(x: 0, y: 1), CGPoint(x: 1, y: 0), CGPoint(x: 0, y: -1), CGPoint(x: -1, y: 0)]
            star.move(to: CGPoint(x: center.x, y: center.y + reach))
            for index in tips.indices {
                let from = tips[index], to = tips[(index + 1) % tips.count]
                func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: center.x + x * reach, y: center.y + y * reach) }
                star.curve(
                    to: point(to.x, to.y),
                    controlPoint1: point(from.x * 0.36 + to.x * 0.1, from.y * 0.36 + to.y * 0.1),
                    controlPoint2: point(from.x * 0.1 + to.x * 0.36, from.y * 0.1 + to.y * 0.36)
                )
            }
            star.close()
            NSColor.black.setFill()
            star.fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}
