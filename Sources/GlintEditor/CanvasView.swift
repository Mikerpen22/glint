import AppKit
import GlintCore
import Observation

/// Maps between view points and screenshot points for the current fit.
struct CanvasGeometry {
    let layout: MarkupLayout
    let zoom: CGFloat
    /// Where output point (0, 0) sits in the view.
    let origin: CGPoint

    var outputRect: CGRect {
        CGRect(origin: origin, size: CGSize(width: layout.outputSize.width * zoom, height: layout.outputSize.height * zoom))
    }

    func view(_ point: CGPoint) -> CGPoint {
        CGPoint(x: origin.x + (point.x + layout.imageOffset.dx) * zoom, y: origin.y + (point.y + layout.imageOffset.dy) * zoom)
    }

    func view(_ rect: CGRect) -> CGRect {
        CGRect(corners: view(CGPoint(x: rect.minX, y: rect.minY)), view(CGPoint(x: rect.maxX, y: rect.maxY)))
    }

    func image(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x - origin.x) / zoom - layout.imageOffset.dx, y: (point.y - origin.y) / zoom - layout.imageOffset.dy)
    }
}

/// Draws the markup with `MarkupRenderer` and turns mouse and keyboard input into edits.
/// AppKit rather than SwiftUI here for precise mouse tracking, modifier keys and inline
/// text editing.
final class CanvasView: NSView {
    let model: EditorModel
    /// Room kept clear for the title bar toolbar and the export controls.
    let insets = NSEdgeInsets(top: 64, left: 40, bottom: 76, right: 40)
    var gesture: CanvasGesture?
    lazy var textEditor = makeTextEditor()
    private var cursorTool: Tool?
    private lazy var lastFrame = FrameKey(model: model)

    init(model: EditorModel) {
        self.model = model
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    var geometry: CanvasGeometry {
        let layout = MarkupLayout(markup: model.canvasMarkup, imageSize: model.screenshot.pointSize)
        let available = CGSize(
            width: max(bounds.width - insets.left - insets.right, 1), height: max(bounds.height - insets.top - insets.bottom, 1)
        )
        let zoom = min(1, available.width / layout.outputSize.width, available.height / layout.outputSize.height)
        let size = CGSize(width: layout.outputSize.width * zoom, height: layout.outputSize.height * zoom)
        let origin = CGPoint(
            x: (insets.left + (available.width - size.width) / 2).rounded(),
            y: (insets.bottom + (available.height - size.height) / 2).rounded()
        )
        return CanvasGeometry(layout: layout, zoom: zoom, origin: origin)
    }

    override func draw(_ dirtyRect: NSRect) {
        withObservationTracking {
            drawCanvas()
        } onChange: { [weak self] in
            Task { @MainActor in self?.modelDidChange() }
        }
    }

    /// Cropping and turning the background on or off reframe the whole canvas; a quick
    /// dissolve keeps that from reading as a jump.
    private func modelDidChange() {
        let frame = FrameKey(model: model)
        if frame != lastFrame, !Motion.reduceMotion {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.2
            fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
            layer?.add(fade, forKey: "reframe")
        }
        lastFrame = frame
        needsDisplay = true
        needsLayout = true
    }

    /// SwiftUI adds the canvas to the window after the window opens, so it takes focus
    /// here rather than when the window is shown.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
    }

    override func layout() {
        super.layout()
        syncTextEditor()
    }

    override func resetCursorRects() {
        let cursor: NSCursor = switch model.tool {
        case .select: .arrow
        case .text: .iBeam
        default: .crosshair
        }
        addCursorRect(bounds, cursor: cursor)
    }

    private func drawCanvas() {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let markup = model.canvasMarkup
        let geometry = geometry
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua

        context.setFillColor(dark ? CGColor(gray: 0.11, alpha: 1) : CGColor(gray: 0.92, alpha: 1))
        context.fill(bounds)

        let content = geometry.outputRect
        context.saveGState()
        AnnotationPainter.softShadow(context, offset: 6, blur: 24, alpha: dark ? 0.5 : 0.18)
        context.setFillColor(CGColor(gray: dark ? 0.2 : 1, alpha: 1))
        context.fill(content)
        context.restoreGState()
        if markup.backdrop == nil {
            Checkerboard.fill(content, dark: dark, in: context)
        }

        context.saveGState()
        context.translateBy(x: geometry.origin.x, y: geometry.origin.y)
        context.scaleBy(x: geometry.zoom, y: geometry.zoom)
        MarkupRenderer.draw(markup, base: model.screenshot.image, imageSize: model.screenshot.pointSize, mosaic: model.mosaic, in: context)
        context.restoreGState()
        // A hairline keeps dark screenshot edges from melting into the dark canvas.
        context.setStrokeColor(CGColor(gray: dark ? 1 : 0, alpha: dark ? 0.12 : 0.06))
        context.setLineWidth(1)
        context.stroke(content.insetBy(dx: -0.5, dy: -0.5))

        if let draft = model.cropDraft {
            CanvasOverlay.drawCrop(geometry.view(draft), in: geometry.view(model.imageBounds), active: gesture?.isCropping == true, context: context)
        } else if let selected = model.selectedAnnotation, model.editingTextID == nil {
            CanvasOverlay.drawSelection(selected, geometry: geometry, context: context)
        }

        if cursorTool != model.tool {
            cursorTool = model.tool
            window?.invalidateCursorRects(for: self)
        }
    }
}

/// What decides the canvas framing, apart from continuous changes like padding.
private struct FrameKey: Equatable {
    let crop: CGRect?
    let hasBackdrop: Bool
    let isCropping: Bool

    init(model: EditorModel) {
        crop = model.markup.crop
        hasBackdrop = model.markup.backdrop != nil
        isCropping = model.cropDraft != nil
    }
}

/// The transparent-pixel pattern under window captures.
enum Checkerboard {
    static func fill(_ rect: CGRect, dark: Bool, in context: CGContext) {
        let square: CGFloat = 8
        context.saveGState()
        context.clip(to: rect)
        context.setFillColor(CGColor(gray: dark ? 0.2 : 1, alpha: 1))
        context.fill(rect)
        context.setFillColor(CGColor(gray: dark ? 0.16 : 0.94, alpha: 1))
        let columns = Int((rect.width / square).rounded(.up)), rows = Int((rect.height / square).rounded(.up))
        let squares = (0..<rows).flatMap { row in
            stride(from: row % 2, to: columns, by: 2).map { column in
                CGRect(x: rect.minX + CGFloat(column) * square, y: rect.minY + CGFloat(row) * square, width: square, height: square)
            }
        }
        context.fill(squares)
        context.restoreGState()
    }
}
