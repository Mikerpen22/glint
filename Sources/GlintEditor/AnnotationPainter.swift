import AppKit
import CoreText

/// Draws one vector annotation into a context whose user space is screenshot points.
/// Pixelate and spotlight need the base image, so `MarkupRenderer` draws those itself.
nonisolated enum AnnotationPainter {
    static func draw(_ annotation: Annotation, in context: CGContext) {
        let color = annotation.color.cgColor
        let width = annotation.strokeWidth
        context.saveGState()
        defer { context.restoreGState() }
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.setStrokeColor(color)
        context.setFillColor(color)

        switch annotation.kind {
        case let .arrow(from, to):
            softShadow(context)
            context.addPath(arrowPath(from: from, to: to, width: width))
            context.setLineWidth(width * 0.3)
            context.drawPath(using: .fillStroke)
        case let .line(from, to):
            softShadow(context)
            context.setLineWidth(width)
            context.strokeLineSegments(between: [from, to])
        case let .rectangle(rect):
            softShadow(context)
            context.setLineWidth(width)
            context.addPath(CGPath(roundedRect: rect, cornerWidth: cornerRadius(rect, width), cornerHeight: cornerRadius(rect, width), transform: nil))
            context.strokePath()
        case let .filledRectangle(rect):
            softShadow(context)
            context.addPath(CGPath(roundedRect: rect, cornerWidth: cornerRadius(rect, width), cornerHeight: cornerRadius(rect, width), transform: nil))
            context.fillPath()
        case let .ellipse(rect):
            softShadow(context)
            context.setLineWidth(width)
            context.strokeEllipse(in: rect)
        case let .pen(points):
            softShadow(context)
            context.setLineWidth(width)
            context.addPath(smoothPath(points))
            context.strokePath()
        case let .highlighter(points):
            context.setBlendMode(.multiply)
            context.setStrokeColor(color.copy(alpha: 0.55) ?? color)
            context.setLineWidth(highlighterWidth(width))
            context.addPath(smoothPath(points))
            context.strokePath()
        case let .text(string, origin, size):
            TextStyle.draw(string, origin: origin, size: size, color: annotation.color, in: context)
        case let .counter(number, center):
            CounterStyle.draw(number, center: center, strokeWidth: width, color: annotation.color, in: context)
        case .pixelate, .spotlight:
            break
        }
    }

    static func highlighterWidth(_ strokeWidth: CGFloat) -> CGFloat {
        strokeWidth * 4 + 6
    }

    /// A tapered shaft that widens into a solid, slightly swept-back head. Every size is
    /// proportional to the stroke width, and the head shrinks on short arrows so it never
    /// swallows the shaft.
    static func arrowPath(from start: CGPoint, to end: CGPoint, width: CGFloat) -> CGPath {
        let dx = end.x - start.x, dy = end.y - start.y
        let length = hypot(dx, dy)
        let path = CGMutablePath()
        guard length > 0.5 else { return path }
        let ux = dx / length, uy = dy / length
        let px = -uy, py = ux

        let headLength = min(max(12, width * 4.2), length * 0.6)
        let headHalfWidth = headLength * 0.58
        let notchDepth = headLength * 0.78
        let tailHalfWidth = width * 0.22
        let neckHalfWidth = min(width * 0.62, headHalfWidth * 0.5)

        func point(along distance: CGFloat, across offset: CGFloat) -> CGPoint {
            CGPoint(x: start.x + ux * distance + px * offset, y: start.y + uy * distance + py * offset)
        }

        path.move(to: point(along: 0, across: tailHalfWidth))
        path.addLine(to: point(along: length - notchDepth, across: neckHalfWidth))
        path.addLine(to: point(along: length - headLength, across: headHalfWidth))
        path.addLine(to: end)
        path.addLine(to: point(along: length - headLength, across: -headHalfWidth))
        path.addLine(to: point(along: length - notchDepth, across: -neckHalfWidth))
        path.addLine(to: point(along: 0, across: -tailHalfWidth))
        path.closeSubpath()
        return path
    }

    /// Quadratic curves through the midpoints of the samples, so a fast scribble reads as
    /// one smooth stroke instead of a polygon.
    static func smoothPath(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        guard let first = points.first else { return path }
        path.move(to: first)
        guard points.count > 2 else {
            path.addLine(to: points.last ?? first)
            return path
        }
        for (current, next) in zip(points.dropFirst(), points.dropFirst(2)) {
            path.addQuadCurve(to: CGPoint(x: (current.x + next.x) / 2, y: (current.y + next.y) / 2), control: current)
        }
        path.addLine(to: points[points.count - 1])
        return path
    }

    /// Lifts marks off busy backgrounds. Shadow geometry ignores the CTM, so it is scaled by
    /// hand to look the same on the canvas and in a 2x export.
    static func softShadow(_ context: CGContext, offset: CGFloat = 1, blur: CGFloat = 3, alpha: CGFloat = 0.28) {
        let scale = hypot(context.ctm.a, context.ctm.b)
        context.setShadow(offset: CGSize(width: 0, height: -offset * context.ctm.d), blur: blur * scale, color: CGColor(gray: 0, alpha: alpha))
    }

    private static func cornerRadius(_ rect: CGRect, _ width: CGFloat) -> CGFloat {
        min(width * 1.2, rect.width / 2, rect.height / 2)
    }
}

/// Bold rounded text with a thin contrasting outline so it reads on any background.
nonisolated enum TextStyle {
    static func font(size: CGFloat) -> NSFont {
        let bold = NSFont.systemFont(ofSize: size, weight: .bold)
        return bold.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? bold
    }

    /// The text's box in screenshot points. An empty string measures as one space so the
    /// caret has room while typing.
    static func frame(of string: String, origin: CGPoint, size: CGFloat) -> CGRect {
        let measured = framesetter(string.isEmpty ? " " : string, size: size, attributes: [:])
        let fitted = CTFramesetterSuggestFrameSizeWithConstraints(
            measured, CFRange(), nil, CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude), nil
        )
        let height = max(fitted.height, lineHeight(size: size))
        return CGRect(x: origin.x, y: origin.y - height, width: fitted.width, height: height)
    }

    static func lineHeight(size: CGFloat) -> CGFloat {
        let font = font(size: size)
        return font.ascender - font.descender + font.leading
    }

    static func outline(for color: AnnotationColor) -> CGColor {
        color.isLight ? CGColor(gray: 0, alpha: 0.55) : CGColor(gray: 1, alpha: 0.92)
    }

    static func draw(_ string: String, origin: CGPoint, size: CGFloat, color: AnnotationColor, in context: CGContext) {
        guard !string.isEmpty else { return }
        let box = frame(of: string, origin: origin, size: size)
        // Wider than needed so CoreText never wraps a line the measurement kept whole.
        let path = CGPath(rect: CGRect(x: box.minX, y: box.minY - 4, width: box.width + 4096, height: box.height + 4), transform: nil)
        context.textMatrix = .identity
        context.setLineJoin(.round)
        let outline: [NSAttributedString.Key: Any] = [CoreTextKey.strokeColor: outline(for: color), CoreTextKey.strokeWidth: 16]
        let fill: [NSAttributedString.Key: Any] = [CoreTextKey.foregroundColor: color.cgColor]
        for attributes in [outline, fill] {
            let frame = CTFramesetterCreateFrame(framesetter(string, size: size, attributes: attributes), CFRange(), path, nil)
            CTFrameDraw(frame, context)
        }
    }

    private static func framesetter(_ string: String, size: CGFloat, attributes: [NSAttributedString.Key: Any]) -> CTFramesetter {
        let all = attributes.merging([.font: font(size: size)]) { current, _ in current }
        return CTFramesetterCreateWithAttributedString(NSAttributedString(string: string, attributes: all))
    }
}

/// A numbered step marker.
nonisolated enum CounterStyle {
    static func radius(_ strokeWidth: CGFloat) -> CGFloat {
        10 + strokeWidth * 1.5
    }

    static func draw(_ number: Int, center: CGPoint, strokeWidth: CGFloat, color: AnnotationColor, in context: CGContext) {
        let radius = radius(strokeWidth)
        let circle = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        context.saveGState()
        AnnotationPainter.softShadow(context, offset: 1, blur: 4, alpha: 0.3)
        context.fillEllipse(in: circle)
        context.restoreGState()

        let font = TextStyle.font(size: radius * (number < 10 ? 1.15 : 0.95))
        let ink = color.isLight ? CGColor(gray: 0.08, alpha: 1) : CGColor(gray: 1, alpha: 1)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: "\(number)", attributes: [.font: font, CoreTextKey.foregroundColor: ink]))
        let glyphs = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: center.x - glyphs.midX, y: center.y - glyphs.midY)
        CTLineDraw(line, context)
    }
}

/// CoreText reads its own attribute names, which differ from AppKit's for colors.
nonisolated enum CoreTextKey {
    static let foregroundColor = NSAttributedString.Key(kCTForegroundColorAttributeName as String)
    static let strokeColor = NSAttributedString.Key(kCTStrokeColorAttributeName as String)
    static let strokeWidth = NSAttributedString.Key(kCTStrokeWidthAttributeName as String)
}
