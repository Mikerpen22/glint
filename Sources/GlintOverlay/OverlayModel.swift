import CoreGraphics
import GlintCore

/// Everything the overlay knows about one selection session, as a value. Views render it,
/// events go through its methods, and a method that ends the session returns an `Outcome`.
/// Nothing here touches AppKit, so the whole interaction is testable.
struct OverlayModel {
    enum Outcome: Equatable {
        case area(CGRect, display: Int)
        case window(WindowTarget)
        case cancel
    }

    /// A selected rect and the index of the display it lives on.
    struct Area: Equatable {
        let rect: CGRect
        let display: Int
    }

    enum Gesture: Equatable {
        /// `corner` is the rect's moving corner. It equals the pointer except while Space
        /// moves the whole selection.
        case drawing(anchor: CGPoint, corner: CGPoint, display: Int, dragged: Bool)
        case moving(original: Area, grab: CGPoint)
        case resizing(original: Area, handle: Handle)
    }

    enum Cursor: Equatable {
        case crosshair
        case arrow
        case openHand
        case closedHand
        case resize(Handle)
    }

    let mode: SelectionMode
    let displays: [CGRect]
    let windows: [WindowTarget]
    /// Opened with an existing selection: it keeps handles and waits for Return.
    let adjustable: Bool

    private(set) var picksWindows: Bool
    private(set) var pointer: CGPoint
    private(set) var gesture: Gesture?
    /// The selection an adjustable session holds between gestures.
    private(set) var area: Area?
    private(set) var spaceHeld = false
    private(set) var square = false
    private(set) var fromCenter = false

    init(mode: SelectionMode, displays: [CGRect], windows: [WindowTarget], initialArea: CGRect? = nil, pointer: CGPoint) {
        self.mode = mode
        self.displays = displays
        self.windows = windows
        self.pointer = pointer
        picksWindows = mode == .window
        let initial = initialArea.flatMap { rect in
            Self.displayIndex(at: CGPoint(x: rect.midX, y: rect.midY), in: displays).flatMap { index in
                SelectionGeometry(bounds: displays[index]).confined(rect).map { Area(rect: $0, display: index) }
            }
        }
        area = initial
        adjustable = initial != nil
    }

    // MARK: Events

    mutating func move(to point: CGPoint) {
        pointer = point
    }

    mutating func press(at point: CGPoint, clickCount: Int) -> Outcome? {
        pointer = point
        guard let display = Self.displayIndex(at: point, in: displays) else { return nil }
        if let area, !picksWindows {
            if clickCount >= 2, area.rect.contains(point) {
                return .area(area.rect, display: area.display)
            }
            if let handle = geometry(area.display).handle(at: point, of: area.rect) {
                gesture = .resizing(original: area, handle: handle)
                return nil
            }
            if area.rect.contains(point) {
                gesture = .moving(original: area, grab: point)
                return nil
            }
        }
        gesture = .drawing(anchor: point, corner: point, display: display, dragged: false)
        return nil
    }

    mutating func drag(to point: CGPoint) {
        let previous = pointer
        pointer = point
        switch gesture {
        case let .drawing(anchor, corner, display, dragged) where !picksWindows:
            if spaceHeld {
                let bounds = geometry(display)
                let rect = bounds.rect(from: anchor, to: corner, square: square, fromCenter: fromCenter)
                let shifted = bounds.moved(rect, by: CGVector(dx: point.x - previous.x, dy: point.y - previous.y))
                let delta = CGVector(dx: shifted.minX - rect.minX, dy: shifted.minY - rect.minY)
                gesture = .drawing(anchor: anchor.offset(by: delta), corner: corner.offset(by: delta), display: display, dragged: dragged)
            } else {
                let travelled = hypot(point.x - anchor.x, point.y - anchor.y) >= SelectionGeometry.clickTolerance
                gesture = .drawing(anchor: anchor, corner: point, display: display, dragged: dragged || travelled)
            }
        case let .moving(original, grab):
            let rect = geometry(original.display).moved(original.rect, by: CGVector(dx: point.x - grab.x, dy: point.y - grab.y))
            area = Area(rect: rect, display: original.display)
        case let .resizing(original, handle):
            let rect = geometry(original.display).resized(original.rect, handle: handle, to: point)
            area = Area(rect: rect, display: original.display)
        default:
            break
        }
    }

    mutating func release(at point: CGPoint) -> Outcome? {
        drag(to: point)
        let ended = gesture
        gesture = nil
        spaceHeld = false
        guard case let .drawing(_, _, display, dragged) = ended else {
            if let area, area.rect.width < 1 || area.rect.height < 1 { self.area = nil }
            return nil
        }
        if picksWindows {
            return windows.topmost(at: point).map(Outcome.window)
        }
        guard dragged else {
            return mode == .recording && !adjustable ? .area(displays[display], display: display) : nil
        }
        guard let drawn = drawnArea(ended), drawn.rect.width >= 1, drawn.rect.height >= 1 else { return nil }
        if adjustable {
            area = drawn
            return nil
        }
        return .area(drawn.rect, display: drawn.display)
    }

    mutating func setModifiers(square: Bool, fromCenter: Bool) {
        self.square = square
        self.fromCenter = fromCenter
    }

    /// Space moves the selection while drawing. Otherwise, in area and window mode, it
    /// switches between dragging a rect and picking a window.
    mutating func space(down: Bool) {
        if case .drawing = gesture, !picksWindows {
            spaceHeld = down
            return
        }
        spaceHeld = false
        guard down, gesture == nil, !adjustable, mode == .area || mode == .window else { return }
        picksWindows.toggle()
    }

    func confirm() -> Outcome? {
        area.map { .area($0.rect, display: $0.display) }
    }

    // MARK: What to draw

    /// The rect to show undimmed: the one being drawn, the held selection, or in recording
    /// mode the whole display under the pointer.
    var displayed: Area? {
        if let drawn = drawnArea(gesture), drawn.rect.width >= 1, drawn.rect.height >= 1 { return drawn }
        if let area { return area }
        guard mode == .recording, !adjustable, !isDrawing, let index = Self.displayIndex(at: pointer, in: displays) else { return nil }
        return Area(rect: displays[index], display: index)
    }

    var hoveredWindow: WindowTarget? {
        picksWindows ? windows.topmost(at: pointer) : nil
    }

    var showsLoupe: Bool {
        !picksWindows && area == nil && !isDrawing
    }

    var showsHandles: Bool {
        adjustable && area != nil && !isDrawing
    }

    var showsSize: Bool {
        !picksWindows && displayed != nil
    }

    var pillSymbol: String? {
        mode == .text ? "text.viewfinder" : nil
    }

    var cursor: Cursor {
        if picksWindows { return .arrow }
        switch gesture {
        case .moving: return .closedHand
        case let .resizing(_, handle): return .resize(handle)
        case .drawing: return .crosshair
        case nil: break
        }
        guard showsHandles, let area else { return .crosshair }
        if let handle = geometry(area.display).handle(at: pointer, of: area.rect) { return .resize(handle) }
        return area.rect.contains(pointer) ? .openHand : .crosshair
    }

    // MARK: Helpers

    private var isDrawing: Bool {
        if case .drawing(_, _, _, true) = gesture, !picksWindows { return true }
        return false
    }

    private func drawnArea(_ gesture: Gesture?) -> Area? {
        guard case let .drawing(anchor, corner, display, true) = gesture, !picksWindows else { return nil }
        let rect = geometry(display).rect(from: anchor, to: corner, square: square, fromCenter: fromCenter)
        return Area(rect: rect, display: display)
    }

    private func geometry(_ display: Int) -> SelectionGeometry {
        SelectionGeometry(bounds: displays[display])
    }

    /// Edges count as inside: the pointer can rest on a display's top and right edge.
    static func displayIndex(at point: CGPoint, in displays: [CGRect]) -> Int? {
        displays.firstIndex { point.x >= $0.minX && point.x <= $0.maxX && point.y >= $0.minY && point.y <= $0.maxY }
    }
}

private extension CGPoint {
    func offset(by delta: CGVector) -> CGPoint {
        CGPoint(x: x + delta.dx, y: y + delta.dy)
    }
}
