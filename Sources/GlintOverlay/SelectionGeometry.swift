import CoreGraphics

/// One of the eight grips on an adjustable selection. `x` and `y` name the edges it moves:
/// a corner moves two, an edge midpoint one. AppKit space, so `.max` on `y` is the top.
struct Handle: Hashable, Sendable {
    enum Side: Hashable, Sendable {
        case min
        case max
    }

    let x: Side?
    let y: Side?

    static let all: [Handle] = [
        Handle(x: .min, y: .min), Handle(x: nil, y: .min), Handle(x: .max, y: .min), Handle(x: .max, y: nil),
        Handle(x: .max, y: .max), Handle(x: nil, y: .max), Handle(x: .min, y: .max), Handle(x: .min, y: nil),
    ]

    func point(on rect: CGRect) -> CGPoint {
        CGPoint(x: Self.coordinate(x, rect.minX, rect.midX, rect.maxX), y: Self.coordinate(y, rect.minY, rect.midY, rect.maxY))
    }

    private static func coordinate(_ side: Side?, _ min: CGFloat, _ mid: CGFloat, _ max: CGFloat) -> CGFloat {
        switch side {
        case .min: min
        case .max: max
        case nil: mid
        }
    }
}

/// The rect math behind every selection gesture, confined to one display. Points are AppKit
/// global points; results snap to whole points so the size readout and the crop agree.
struct SelectionGeometry: Equatable {
    /// The display a gesture began on. Selections never leave it.
    let bounds: CGRect

    /// A press that travels less than this is a click, not a drag.
    static let clickTolerance: CGFloat = 4
    /// How far from an edge a press still grabs it.
    static let handleTolerance: CGFloat = 8

    func clamp(_ point: CGPoint) -> CGPoint {
        CGPoint(
            x: min(max(point.x.rounded(), bounds.minX), bounds.maxX),
            y: min(max(point.y.rounded(), bounds.minY), bounds.maxY)
        )
    }

    /// The rect a drag from `anchor` to `pointer` selects. `square` locks equal sides (Shift),
    /// `fromCenter` grows it around the anchor (Option). Both shrink rather than leave the display.
    func rect(from anchor: CGPoint, to pointer: CGPoint, square: Bool, fromCenter: Bool) -> CGRect {
        let anchor = clamp(anchor)
        let pointer = clamp(pointer)
        let dx = pointer.x - anchor.x
        let dy = pointer.y - anchor.y
        let roomX = fromCenter ? min(anchor.x - bounds.minX, bounds.maxX - anchor.x) : (dx < 0 ? anchor.x - bounds.minX : bounds.maxX - anchor.x)
        let roomY = fromCenter ? min(anchor.y - bounds.minY, bounds.maxY - anchor.y) : (dy < 0 ? anchor.y - bounds.minY : bounds.maxY - anchor.y)
        let side = min(max(abs(dx), abs(dy)), roomX, roomY)
        let width = square ? side : min(abs(dx), roomX)
        let height = square ? side : min(abs(dy), roomY)
        if fromCenter {
            return CGRect(x: anchor.x - width, y: anchor.y - height, width: width * 2, height: height * 2)
        }
        return CGRect(x: dx < 0 ? anchor.x - width : anchor.x, y: dy < 0 ? anchor.y - height : anchor.y, width: width, height: height)
    }

    /// `rect` shifted by `delta`, stopping at the display's edges.
    func moved(_ rect: CGRect, by delta: CGVector) -> CGRect {
        let x = min(max((rect.minX + delta.dx).rounded(), bounds.minX), bounds.maxX - rect.width)
        let y = min(max((rect.minY + delta.dy).rounded(), bounds.minY), bounds.maxY - rect.height)
        return CGRect(x: x, y: y, width: rect.width, height: rect.height)
    }

    /// `rect` trimmed to the display, or nil when nothing of it is left.
    func confined(_ rect: CGRect) -> CGRect? {
        let rounded = CGRect(
            x: rect.minX.rounded(), y: rect.minY.rounded(), width: rect.width.rounded(), height: rect.height.rounded()
        ).intersection(bounds)
        return rounded.isNull || rounded.width < 1 || rounded.height < 1 ? nil : rounded
    }

    /// The handle a press at `point` grabs. Whole edges count, not just the drawn grips, and
    /// on a rect too small to tell edges apart the nearer one wins.
    func handle(at point: CGPoint, of rect: CGRect) -> Handle? {
        let tolerance = Self.handleTolerance
        guard point.x >= rect.minX - tolerance, point.x <= rect.maxX + tolerance,
              point.y >= rect.minY - tolerance, point.y <= rect.maxY + tolerance
        else { return nil }
        let handle = Handle(
            x: Self.nearSide(point.x, rect.minX, rect.maxX, tolerance),
            y: Self.nearSide(point.y, rect.minY, rect.maxY, tolerance)
        )
        return handle.x == nil && handle.y == nil ? nil : handle
    }

    /// `original` with the edges `handle` names moved to `pointer`. Dragging past the opposite
    /// edge flips the rect instead of collapsing it.
    func resized(_ original: CGRect, handle: Handle, to pointer: CGPoint) -> CGRect {
        let pointer = clamp(pointer)
        let xs = Self.span(handle.x, original.minX, original.maxX, pointer.x)
        let ys = Self.span(handle.y, original.minY, original.maxY, pointer.y)
        return CGRect(x: min(xs.0, xs.1), y: min(ys.0, ys.1), width: abs(xs.1 - xs.0), height: abs(ys.1 - ys.0))
    }

    /// Where the loupe sits: below and right of the pointer, flipping to whichever side has room.
    func loupeFrame(around pointer: CGPoint, diameter: CGFloat, offset: CGFloat = 24) -> CGRect {
        let right = pointer.x + offset
        let below = pointer.y - offset - diameter
        return CGRect(
            x: right + diameter <= bounds.maxX ? right : pointer.x - offset - diameter,
            y: below >= bounds.minY ? below : pointer.y + offset,
            width: diameter, height: diameter
        )
    }

    /// Where the size readout sits: right-aligned just under the selection, or tucked inside
    /// its bottom-right corner when the display ends there.
    func pillOrigin(for selection: CGRect, size: CGSize, gap: CGFloat = 8) -> CGPoint {
        let below = selection.minY - gap - size.height
        let fitsBelow = below >= bounds.minY + gap
        let x = fitsBelow ? selection.maxX - size.width : selection.maxX - gap - size.width
        return CGPoint(
            x: min(max(x, bounds.minX + gap), bounds.maxX - gap - size.width),
            y: fitsBelow ? below : max(selection.minY, bounds.minY) + gap
        )
    }

    private static func nearSide(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat, _ tolerance: CGFloat) -> Handle.Side? {
        let toLow = abs(value - low)
        let toHigh = abs(value - high)
        guard min(toLow, toHigh) <= tolerance else { return nil }
        return toLow <= toHigh ? .min : .max
    }

    private static func span(_ side: Handle.Side?, _ low: CGFloat, _ high: CGFloat, _ pointer: CGFloat) -> (CGFloat, CGFloat) {
        switch side {
        case .min: (pointer, high)
        case .max: (low, pointer)
        case nil: (low, high)
        }
    }
}
