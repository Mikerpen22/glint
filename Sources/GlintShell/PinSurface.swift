import AppKit
import SwiftUI

/// The pin's image area: drag to move, double-click to close, scroll or pinch to zoom.
struct PinSurface: NSViewRepresentable {
    let close: () -> Void
    let zoom: (_ factor: CGFloat, _ anchor: CGPoint) -> Void

    func makeNSView(context: Context) -> PinSurfaceView {
        PinSurfaceView(surface: self)
    }

    func updateNSView(_ view: PinSurfaceView, context: Context) {
        view.surface = self
    }
}

final class PinSurfaceView: NSView {
    var surface: PinSurface

    init(surface: PinSurface) {
        self.surface = surface
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            surface.close()
        } else {
            window?.makeKey()
            window?.performDrag(with: event)
        }
    }

    override func scrollWheel(with event: NSEvent) {
        // Trackpads report points, wheels report notches.
        let sensitivity = event.hasPreciseScrollingDeltas ? 0.005 : 0.08
        surface.zoom(exp(event.scrollingDeltaY * sensitivity), NSEvent.mouseLocation)
    }

    override func magnify(with event: NSEvent) {
        surface.zoom(1 + event.magnification, NSEvent.mouseLocation)
    }
}
