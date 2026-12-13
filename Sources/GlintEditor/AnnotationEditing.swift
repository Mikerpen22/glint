import CoreGraphics

/// A point the select tool can drag to reshape an annotation.
nonisolated enum AnnotationHandle: Hashable, Sendable {
    case start
    case end
    case rect(RectHandle)
}

/// Hit testing, moving and reshaping. All in screenshot points.
nonisolated extension Annotation {
    var bounds: CGRect {
        switch kind {
        case let .arrow(from, to), let .line(from, to):
            CGRect(corners: from, to).insetBy(dx: -strokeWidth, dy: -strokeWidth)
        case let .rectangle(rect), let .filledRectangle(rect), let .ellipse(rect), let .pixelate(rect), let .spotlight(rect):
            rect
        case let .pen(points):
            Self.boundingBox(points).insetBy(dx: -strokeWidth / 2, dy: -strokeWidth / 2)
        case let .highlighter(points):
            Self.boundingBox(points).insetBy(dx: -AnnotationPainter.highlighterWidth(strokeWidth) / 2, dy: -AnnotationPainter.highlighterWidth(strokeWidth) / 2)
        case let .text(string, origin, size):
            TextStyle.frame(of: string, origin: origin, size: size)
        case let .counter(_, center):
            CGRect(origin: center, size: .zero).insetBy(dx: -CounterStyle.radius(strokeWidth), dy: -CounterStyle.radius(strokeWidth))
        }
    }

    /// Outlined shapes only take clicks near their outline, so a mark drawn inside a
    /// rectangle stays reachable.
    func contains(_ point: CGPoint, tolerance: CGFloat) -> Bool {
        let reach = tolerance + strokeWidth / 2
        switch kind {
        case let .arrow(from, to), let .line(from, to):
            return point.distance(toSegment: from, to) <= reach + strokeWidth / 2
        case let .rectangle(rect):
            return rect.insetBy(dx: -reach, dy: -reach).contains(point) && !rect.insetBy(dx: reach, dy: reach).contains(point)
        case let .ellipse(rect):
            guard rect.width > 0, rect.height > 0 else { return false }
            let nx = (point.x - rect.midX) / (rect.width / 2), ny = (point.y - rect.midY) / (rect.height / 2)
            let distance = abs(hypot(nx, ny) - 1) * min(rect.width, rect.height) / 2
            return distance <= reach
        case let .pen(points):
            return Self.polyline(points, isWithin: reach, of: point)
        case let .highlighter(points):
            return Self.polyline(points, isWithin: tolerance + AnnotationPainter.highlighterWidth(strokeWidth) / 2, of: point)
        case .filledRectangle, .pixelate, .spotlight, .text, .counter:
            return bounds.insetBy(dx: -tolerance, dy: -tolerance).contains(point)
        }
    }

    func translated(by delta: CGVector) -> Annotation {
        let moved: Kind = switch kind {
        case let .arrow(from, to): .arrow(from: from.offset(by: delta), to: to.offset(by: delta))
        case let .line(from, to): .line(from: from.offset(by: delta), to: to.offset(by: delta))
        case let .rectangle(rect): .rectangle(rect.offsetBy(dx: delta.dx, dy: delta.dy))
        case let .filledRectangle(rect): .filledRectangle(rect.offsetBy(dx: delta.dx, dy: delta.dy))
        case let .ellipse(rect): .ellipse(rect.offsetBy(dx: delta.dx, dy: delta.dy))
        case let .pen(points): .pen(points.map { $0.offset(by: delta) })
        case let .highlighter(points): .highlighter(points.map { $0.offset(by: delta) })
        case let .text(string, origin, size): .text(string, origin: origin.offset(by: delta), size: size)
        case let .counter(number, center): .counter(number, center: center.offset(by: delta))
        case let .pixelate(rect): .pixelate(rect.offsetBy(dx: delta.dx, dy: delta.dy))
        case let .spotlight(rect): .spotlight(rect.offsetBy(dx: delta.dx, dy: delta.dy))
        }
        return with(kind: moved)
    }

    /// Where the reshaping handles sit. Freehand strokes, text and counters only move.
    var handles: [(AnnotationHandle, CGPoint)] {
        switch kind {
        case let .arrow(from, to), let .line(from, to):
            [(.start, from), (.end, to)]
        case let .rectangle(rect), let .filledRectangle(rect), let .ellipse(rect), let .pixelate(rect), let .spotlight(rect):
            RectHandle.corners.map { (.rect($0), $0.point(on: rect)) }
        case .pen, .highlighter, .text, .counter:
            []
        }
    }

    func dragging(_ handle: AnnotationHandle, to point: CGPoint, constrained: Bool) -> Annotation {
        switch (kind, handle) {
        case let (.arrow(_, to), .start): with(kind: .arrow(from: constrained ? Constrain.angle(from: to, to: point) : point, to: to))
        case let (.arrow(from, _), .end): with(kind: .arrow(from: from, to: constrained ? Constrain.angle(from: from, to: point) : point))
        case let (.line(_, to), .start): with(kind: .line(from: constrained ? Constrain.angle(from: to, to: point) : point, to: to))
        case let (.line(from, _), .end): with(kind: .line(from: from, to: constrained ? Constrain.angle(from: from, to: point) : point))
        case let (.rectangle(rect), .rect(corner)): with(kind: .rectangle(Self.drag(rect, corner, point, constrained)))
        case let (.filledRectangle(rect), .rect(corner)): with(kind: .filledRectangle(Self.drag(rect, corner, point, constrained)))
        case let (.ellipse(rect), .rect(corner)): with(kind: .ellipse(Self.drag(rect, corner, point, constrained)))
        case let (.pixelate(rect), .rect(corner)): with(kind: .pixelate(Self.drag(rect, corner, point, constrained)))
        case let (.spotlight(rect), .rect(corner)): with(kind: .spotlight(Self.drag(rect, corner, point, constrained)))
        default: self
        }
    }

    /// A corner drag pivots on the opposite corner, so Shift squares the shape from there.
    private static func drag(_ rect: CGRect, _ corner: RectHandle, _ point: CGPoint, _ constrained: Bool) -> CGRect {
        guard constrained else { return corner.dragging(rect, to: point) }
        let anchor = RectHandle(x: corner.x == .min ? .max : .min, y: corner.y == .min ? .max : .min).point(on: rect)
        return Constrain.square(from: anchor, to: point)
    }

    private static func boundingBox(_ points: [CGPoint]) -> CGRect {
        guard let first = points.first else { return .null }
        return points.dropFirst().reduce(CGRect(origin: first, size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }
    }

    private static func polyline(_ points: [CGPoint], isWithin reach: CGFloat, of point: CGPoint) -> Bool {
        guard let first = points.first else { return false }
        guard points.count > 1 else { return point.distance(to: first) <= reach }
        return zip(points, points.dropFirst()).contains { point.distance(toSegment: $0, $1) <= reach }
    }
}
