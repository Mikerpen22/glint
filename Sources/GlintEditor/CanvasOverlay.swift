import AppKit
import GlintCore

/// Editing chrome drawn over the canvas in view points: selection handles and the crop frame.
/// None of it reaches an export.
enum CanvasOverlay {
    /// How far from a handle, in view points, a click still grabs it.
    static let handleReach: CGFloat = 9

    static func drawSelection(_ annotation: Annotation, geometry: CanvasGeometry, context: CGContext) {
        let accent = Accent.nsColor.cgColor
        let handles = annotation.handles
        context.saveGState()
        defer { context.restoreGState() }

        if handles.isEmpty || annotation.kind.needsSelectionOutline {
            let outline = geometry.view(annotation.bounds).insetBy(dx: handles.isEmpty ? -5 : 0, dy: handles.isEmpty ? -5 : 0)
            context.setStrokeColor(accent)
            context.setLineWidth(1)
            context.addPath(CGPath(roundedRect: outline.insetBy(dx: 0.5, dy: 0.5), cornerWidth: 4, cornerHeight: 4, transform: nil))
            context.strokePath()
        }
        for (_, point) in handles {
            drawHandle(at: geometry.view(point), accent: accent, in: context)
        }
    }

    static func drawCrop(_ crop: CGRect, in image: CGRect, active: Bool, context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }

        context.addRect(image)
        context.addRect(crop)
        context.setFillColor(CGColor(gray: 0, alpha: 0.55))
        context.fillPath(using: .evenOdd)

        context.setStrokeColor(CGColor(gray: 1, alpha: 0.9))
        context.setLineWidth(1)
        context.stroke(crop.insetBy(dx: -0.5, dy: -0.5))

        if active {
            context.setStrokeColor(CGColor(gray: 1, alpha: 0.4))
            let thirds = [1.0 / 3, 2.0 / 3]
            for fraction in thirds {
                let x = crop.minX + crop.width * fraction, y = crop.minY + crop.height * fraction
                context.strokeLineSegments(between: [CGPoint(x: x, y: crop.minY), CGPoint(x: x, y: crop.maxY)])
                context.strokeLineSegments(between: [CGPoint(x: crop.minX, y: y), CGPoint(x: crop.maxX, y: y)])
            }
        }

        // Photos-style corner brackets and edge bars, just outside the frame.
        context.setStrokeColor(CGColor(gray: 1, alpha: 1))
        context.setLineWidth(4)
        context.setLineCap(.round)
        let arm = min(18, crop.width / 3, crop.height / 3)
        let frame = crop.insetBy(dx: -2, dy: -2)
        for handle in RectHandle.corners {
            let corner = handle.point(on: frame)
            let dx: CGFloat = handle.x == .min ? arm : -arm, dy: CGFloat = handle.y == .min ? arm : -arm
            context.move(to: CGPoint(x: corner.x + dx, y: corner.y))
            context.addLine(to: corner)
            context.addLine(to: CGPoint(x: corner.x, y: corner.y + dy))
        }
        for handle in RectHandle.edges {
            let center = handle.point(on: frame)
            let half = arm * 0.7
            if handle.x != nil {
                context.move(to: CGPoint(x: center.x, y: center.y - half))
                context.addLine(to: CGPoint(x: center.x, y: center.y + half))
            } else {
                context.move(to: CGPoint(x: center.x - half, y: center.y))
                context.addLine(to: CGPoint(x: center.x + half, y: center.y))
            }
        }
        context.strokePath()
    }

    private static func drawHandle(at point: CGPoint, accent: CGColor, in context: CGContext) {
        let rect = CGRect(x: point.x - 5, y: point.y - 5, width: 10, height: 10)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -1), blur: 3, color: CGColor(gray: 0, alpha: 0.35))
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fillEllipse(in: rect)
        context.restoreGState()
        context.setStrokeColor(accent)
        context.setLineWidth(1.5)
        context.strokeEllipse(in: rect.insetBy(dx: 0.75, dy: 0.75))
    }
}

extension Annotation.Kind {
    /// Shapes whose own edge doesn't trace their bounds get a thin outline when selected.
    var needsSelectionOutline: Bool {
        switch self {
        case .ellipse, .pixelate, .spotlight: true
        default: false
        }
    }
}
