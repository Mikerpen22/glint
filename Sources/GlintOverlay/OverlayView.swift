import AppKit
import Carbon.HIToolbox
import GlintCore
import SwiftUI

/// What an overlay view reports. The session turns these into model changes.
@MainActor
protocol OverlayInput: AnyObject {
    func pointerMoved(to point: CGPoint)
    func pressed(at point: CGPoint, clickCount: Int)
    func dragged(to point: CGPoint)
    func released(at point: CGPoint)
    func modifiersChanged(_ flags: NSEvent.ModifierFlags)
    func spaceChanged(down: Bool)
    func confirm()
    func cancel()
    func updateCursor()
}

/// One display's overlay: the frozen image, the dim with its cut-out, the selection outline,
/// handles, loupe, window highlight and the glass readouts. Everything is a Core Animation
/// layer or a small hosting view, so following the pointer only moves layers.
final class OverlayView: NSView {
    let display: FrozenDisplay
    private let index: Int
    private weak var input: OverlayInput?

    private let canvas = NSView()
    private let dimLayer = CAShapeLayer()
    private let highlight = CALayer()
    private let spotlight = CALayer()
    private let spotlightMask = CAShapeLayer()
    private let tint = CALayer()
    private let highlightBorder = CAShapeLayer()
    /// The windows in front of the highlighted one, dimmed again on top of it, so the
    /// highlight shows only what is visible and slides behind them.
    private let occluders = CALayer()
    private let occludersMask = CAShapeLayer()
    private let outerStroke = CAShapeLayer()
    private let border = CAShapeLayer()
    private let handles = CAShapeLayer()
    private let loupe: Loupe

    private let readout = SizeReadout()
    private let pill: PassthroughHostingView<AnyView>
    private var pillSize = CGSize.zero
    private var pillMeasureKey = ""
    private let windowName = WindowName()
    private let label: PassthroughHostingView<AnyView>
    private var shownWindow: WindowTarget?
    /// What the full-screen shape layers last drew, so pointer moves that change nothing
    /// don't re-rasterize them.
    private var drawnSelection: (rect: CGRect?, handles: Bool)?

    private var trackingArea: NSTrackingArea?

    private static let pillHostSize = CGSize(width: 240, height: 48)
    private static let labelHostSize = CGSize(width: 480, height: 64)
    private static let windowCornerRadius: CGFloat = 12
    private static let handleRadius: CGFloat = 4.5

    init(display: FrozenDisplay, index: Int, input: OverlayInput) {
        self.display = display
        self.index = index
        self.input = input
        loupe = Loupe(display: display)
        let readout = readout
        pill = PassthroughHostingView(rootView: AnyView(
            SizePill(readout: readout).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        ))
        let windowName = windowName
        label = PassthroughHostingView(rootView: AnyView(
            WindowLabel(name: windowName).animation(Motion.standard, value: windowName.text)
        ))
        super.init(frame: CGRect(origin: .zero, size: display.frame.size))
        wantsLayer = true
        buildLayers()
        pill.frame = CGRect(origin: .zero, size: Self.pillHostSize)
        pill.isHidden = true
        label.frame = CGRect(origin: .zero, size: Self.labelHostSize)
        label.alphaValue = 0
        addSubview(pill)
        addSubview(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // MARK: Rendering

    /// Draws `model`'s state for this display. `animated` glides the window highlight; pointer
    /// tracking always lands immediately.
    func render(_ model: OverlayModel, animated: Bool) {
        let selection = model.displayed.flatMap { $0.display == index ? local($0.rect) : nil }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if drawnSelection == nil || drawnSelection?.rect != selection || drawnSelection?.handles != model.showsHandles {
            drawnSelection = (selection, model.showsHandles)
            dimLayer.path = dimPath(cutout: selection)
            drawOutline(selection)
            handles.path = model.showsHandles ? selection.map(handlesPath) : nil
        }
        let pointerHere = OverlayModel.displayIndex(at: model.pointer, in: model.displays) == index
        loupe.layer.isHidden = !(model.showsLoupe && pointerHere)
        if !loupe.layer.isHidden {
            let geometry = SelectionGeometry(bounds: display.frame)
            loupe.layer.position = local(geometry.loupeFrame(around: model.pointer, diameter: loupe.diameter)).origin
            loupe.show(at: model.pointer)
        }
        CATransaction.commit()

        renderPill(model, selection: model.showsSize ? selection : nil)
        showWindow(model.hoveredWindow, in: model.windows, animated: animated)
    }

    func fadeIn() {
        dimLayer.opacity = 0
        LayerMotion.fade(dimLayer, to: 1, duration: 0.12)
    }

    private func renderPill(_ model: OverlayModel, selection: CGRect?) {
        guard let selection else {
            pill.isHidden = true
            return
        }
        readout.size = selection.size
        readout.symbol = model.pillSymbol
        // The pill only changes width when a digit count or the symbol changes.
        let key = "\(String(Int(selection.width)).count)x\(String(Int(selection.height)).count)\(model.pillSymbol ?? "")"
        if key != pillMeasureKey {
            pillMeasureKey = key
            pillSize = NSHostingView(rootView: SizePill(readout: readout)).fittingSize
        }
        let geometry = SelectionGeometry(bounds: bounds)
        let origin = geometry.pillOrigin(for: selection, size: pillSize)
        // The host is larger than the pill and pins it to its bottom-right corner, so the
        // pill's corner lands exactly even while SwiftUI is still settling a new width.
        pill.setFrameOrigin(CGPoint(x: origin.x + pillSize.width - Self.pillHostSize.width, y: origin.y))
        pill.isHidden = false
    }

    private func showWindow(_ target: WindowTarget?, in windows: [WindowTarget], animated: Bool) {
        let visible = target.flatMap { $0.frame.intersects(display.frame) ? $0 : nil }
        guard visible != shownWindow else { return }
        let previous = shownWindow
        shownWindow = visible

        guard let visible else {
            LayerMotion.fade(highlight, to: 0)
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.15
                label.animator().alphaValue = 0
            }
            return
        }
        let frame = local(visible.frame)
        let mask = CGPath(roundedRect: frame, cornerWidth: Self.windowCornerRadius, cornerHeight: Self.windowCornerRadius, transform: nil)
        let outline = CGPath(
            roundedRect: frame.insetBy(dx: 1, dy: 1),
            cornerWidth: Self.windowCornerRadius - 1, cornerHeight: Self.windowCornerRadius - 1, transform: nil
        )
        let glide = animated && previous != nil
        let maskFrom = spotlightMask.presentation()?.path ?? spotlightMask.path
        let outlineFrom = highlightBorder.presentation()?.path ?? highlightBorder.path
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        spotlightMask.path = mask
        highlightBorder.path = outline
        occludersMask.path = occludingPath(in: windows, over: visible)
        CATransaction.commit()
        if glide {
            LayerMotion.animate(spotlightMask, keyPath: "path", from: maskFrom)
            LayerMotion.animate(highlightBorder, keyPath: "path", from: outlineFrom)
        }
        if previous == nil {
            LayerMotion.fade(highlight, to: 1)
        }

        windowName.text = visible.appName.isEmpty ? visible.title : visible.appName
        let visibleFrame = frame.intersection(bounds)
        let labelFrame = CGRect(
            x: (visibleFrame.midX - Self.labelHostSize.width / 2).rounded(),
            y: (visibleFrame.midY - Self.labelHostSize.height / 2).rounded(),
            width: Self.labelHostSize.width, height: Self.labelHostSize.height
        )
        if glide {
            NSAnimationContext.animate(Motion.standard) {
                label.animator().frame = labelFrame
            }
        } else {
            label.frame = labelFrame
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            label.animator().alphaValue = windowName.text.isEmpty ? 0 : 1
        }
    }

    private func occludingPath(in windows: [WindowTarget], over target: WindowTarget) -> CGPath {
        let path = CGMutablePath()
        let radius = Self.windowCornerRadius
        for window in windows.prefix(while: { $0 != target }) where window.frame.intersects(target.frame) {
            path.addPath(CGPath(roundedRect: local(window.frame), cornerWidth: radius, cornerHeight: radius, transform: nil))
        }
        return path
    }

    private func drawOutline(_ selection: CGRect?) {
        guard let selection else {
            border.path = nil
            outerStroke.path = nil
            return
        }
        // A 1 px white line just outside the selection, and a faint dark line outside that,
        // so the edge reads on any background. Edges on the display's own edge move inward.
        let pixel = 1 / max(display.scale, 1)
        let white = selection.insetBy(dx: -pixel / 2, dy: -pixel / 2).intersection(bounds.insetBy(dx: pixel / 2, dy: pixel / 2))
        let dark = selection.insetBy(dx: -pixel * 1.5, dy: -pixel * 1.5).intersection(bounds.insetBy(dx: pixel * 1.5, dy: pixel * 1.5))
        border.path = CGPath(rect: white, transform: nil)
        outerStroke.path = CGPath(rect: dark, transform: nil)
    }

    private func dimPath(cutout: CGRect?) -> CGPath {
        let path = CGMutablePath()
        path.addRect(bounds)
        if let cutout { path.addRect(cutout) }
        return path
    }

    private func handlesPath(_ rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let radius = Self.handleRadius
        for handle in Handle.all {
            let center = handle.point(on: rect)
            path.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        }
        return path
    }

    private func local(_ rect: CGRect) -> CGRect {
        rect.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
    }

    // MARK: Layers

    private func buildLayers() {
        let scale = max(display.scale, 1)
        let root = CALayer()
        root.frame = bounds
        root.contentsScale = scale
        canvas.frame = bounds
        canvas.layer = root
        canvas.wantsLayer = true
        addSubview(canvas)

        let image = CALayer()
        image.frame = bounds
        image.contents = display.image
        image.contentsGravity = .resize
        image.magnificationFilter = .nearest
        image.minificationFilter = .nearest
        root.addSublayer(image)

        dimLayer.frame = bounds
        dimLayer.fillRule = .evenOdd
        dimLayer.fillColor = CGColor(gray: 0, alpha: 0.35)
        root.addSublayer(dimLayer)

        highlight.frame = bounds
        highlight.opacity = 0
        spotlight.frame = bounds
        spotlight.contents = display.image
        spotlight.contentsGravity = .resize
        spotlight.magnificationFilter = .nearest
        spotlight.mask = spotlightMask
        spotlightMask.frame = bounds
        tint.frame = bounds
        spotlight.addSublayer(tint)
        highlight.addSublayer(spotlight)
        highlightBorder.frame = bounds
        highlightBorder.fillColor = nil
        highlightBorder.lineWidth = 2
        highlightBorder.contentsScale = scale
        highlight.addSublayer(highlightBorder)
        occluders.frame = bounds
        occluders.contents = display.image
        occluders.contentsGravity = .resize
        occluders.magnificationFilter = .nearest
        occluders.mask = occludersMask
        occludersMask.frame = bounds
        let occludersDim = CALayer()
        occludersDim.frame = bounds
        occludersDim.backgroundColor = dimLayer.fillColor
        occluders.addSublayer(occludersDim)
        highlight.addSublayer(occluders)
        root.addSublayer(highlight)

        for (stroke, color) in [(outerStroke, CGColor(gray: 0, alpha: 0.4)), (border, CGColor.white)] {
            stroke.frame = bounds
            stroke.fillColor = nil
            stroke.strokeColor = color
            stroke.lineWidth = 1 / scale
            stroke.contentsScale = scale
            root.addSublayer(stroke)
        }

        handles.frame = bounds
        handles.fillColor = .white
        handles.strokeColor = CGColor(gray: 0, alpha: 0.25)
        handles.lineWidth = 0.5
        handles.contentsScale = scale
        handles.shadowColor = .black
        handles.shadowOpacity = 0.3
        handles.shadowRadius = 2
        handles.shadowOffset = CGSize(width: 0, height: -1)
        root.addSublayer(handles)

        loupe.layer.isHidden = true
        root.addSublayer(loupe.layer)
        applyAccentColors()
    }

    private func applyAccentColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let blue = NSColor.systemBlue
            tint.backgroundColor = blue.withAlphaComponent(0.18).cgColor
            highlightBorder.strokeColor = blue.cgColor
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyAccentColors()
    }

    // MARK: Events

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .cursorUpdate, .activeAlways, .inVisibleRect],
            owner: self, userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    private func globalPoint(_ event: NSEvent) -> CGPoint {
        window?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation
    }

    override func mouseEntered(with event: NSEvent) {
        window?.makeKey()
        input?.pointerMoved(to: globalPoint(event))
    }

    override func mouseMoved(with event: NSEvent) {
        if window?.isKeyWindow == false { window?.makeKey() }
        input?.pointerMoved(to: globalPoint(event))
    }

    override func cursorUpdate(with event: NSEvent) { input?.updateCursor() }
    override func mouseDown(with event: NSEvent) { input?.pressed(at: globalPoint(event), clickCount: event.clickCount) }
    override func mouseDragged(with event: NSEvent) { input?.dragged(to: globalPoint(event)) }
    override func mouseUp(with event: NSEvent) { input?.released(at: globalPoint(event)) }
    override func rightMouseDown(with event: NSEvent) { input?.cancel() }
    override func flagsChanged(with event: NSEvent) { input?.modifiersChanged(event.modifierFlags) }

    override func keyDown(with event: NSEvent) {
        switch Int(event.keyCode) {
        case kVK_Escape: input?.cancel()
        case kVK_Return, kVK_ANSI_KeypadEnter: input?.confirm()
        case kVK_Space: if !event.isARepeat { input?.spaceChanged(down: true) }
        default: break
        }
    }

    override func keyUp(with event: NSEvent) {
        if Int(event.keyCode) == kVK_Space { input?.spaceChanged(down: false) }
    }
}
