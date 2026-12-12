import CoreGraphics

/// Shift-drag constraints.
nonisolated enum Constrain {
    /// Snaps `end` to the nearest 45° ray from `start`, keeping the drag's length.
    static func angle(from start: CGPoint, to end: CGPoint) -> CGPoint {
        let dx = end.x - start.x, dy = end.y - start.y
        let length = hypot(dx, dy)
        guard length > 0 else { return end }
        let step = CGFloat.pi / 4
        let angle = (atan2(dy, dx) / step).rounded() * step
        return CGPoint(x: start.x + cos(angle) * length, y: start.y + sin(angle) * length)
    }

    /// The square from `start` toward `end`, its side the longer of the two drag distances.
    static func square(from start: CGPoint, to end: CGPoint) -> CGRect {
        let dx = end.x - start.x, dy = end.y - start.y
        let side = max(abs(dx), abs(dy))
        let corner = CGPoint(x: start.x + (dx < 0 ? -side : side), y: start.y + (dy < 0 ? -side : side))
        return CGRect(corners: start, corner)
    }
}

/// A grab point on a rectangle: a corner when both sides are set, an edge when one is.
nonisolated struct RectHandle: Hashable, Sendable {
    nonisolated enum Side: Sendable { case min, max }

    let x: Side?
    let y: Side?

    static let corners = [RectHandle(x: .min, y: .min), RectHandle(x: .max, y: .min), RectHandle(x: .min, y: .max), RectHandle(x: .max, y: .max)]
    static let edges = [RectHandle(x: .min, y: nil), RectHandle(x: .max, y: nil), RectHandle(x: nil, y: .min), RectHandle(x: nil, y: .max)]

    func point(on rect: CGRect) -> CGPoint {
        CGPoint(x: Self.value(x, rect.minX, rect.midX, rect.maxX), y: Self.value(y, rect.minY, rect.midY, rect.maxY))
    }

    /// `rect` with this handle dragged to `point`. Dragging past the opposite side flips it.
    func dragging(_ rect: CGRect, to point: CGPoint) -> CGRect {
        let minX = x == .min ? point.x : rect.minX
        let maxX = x == .max ? point.x : rect.maxX
        let minY = y == .min ? point.y : rect.minY
        let maxY = y == .max ? point.y : rect.maxY
        return CGRect(corners: CGPoint(x: minX, y: minY), CGPoint(x: maxX, y: maxY))
    }

    private static func value(_ side: Side?, _ min: CGFloat, _ mid: CGFloat, _ max: CGFloat) -> CGFloat {
        switch side {
        case .min: min
        case .max: max
        case nil: mid
        }
    }
}

nonisolated extension CGRect {
    init(corners a: CGPoint, _ b: CGPoint) {
        self.init(x: Swift.min(a.x, b.x), y: Swift.min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    /// Edges rounded to whole pixels at `scale`.
    func pixelAligned(scale: CGFloat) -> CGRect {
        let minX = (minX * scale).rounded() / scale, minY = (minY * scale).rounded() / scale
        let maxX = (maxX * scale).rounded() / scale, maxY = (maxY * scale).rounded() / scale
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}

nonisolated extension CGPoint {
    func offset(by delta: CGVector) -> CGPoint {
        CGPoint(x: x + delta.dx, y: y + delta.dy)
    }

    func distance(to other: CGPoint) -> CGFloat {
        hypot(x - other.x, y - other.y)
    }

    func distance(toSegment a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y
        let lengthSquared = dx * dx + dy * dy
        guard lengthSquared > 0 else { return distance(to: a) }
        let t = max(0, min(1, ((x - a.x) * dx + (y - a.y) * dy) / lengthSquared))
        return distance(to: CGPoint(x: a.x + t * dx, y: a.y + t * dy))
    }
}
