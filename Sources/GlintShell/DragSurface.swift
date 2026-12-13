import AppKit
import SwiftUI

/// The part of a card that is not a button: clicks it, or drags its file out to another app.
/// SwiftUI's `onDrag` never says whether the drop landed, so this is an AppKit drag source.
struct DragSurface: NSViewRepresentable {
    let image: CGImage?
    let file: () -> URL?
    let onClick: () -> Void
    let onDoubleClick: () -> Void
    let onDrop: () -> Void

    func makeNSView(context: Context) -> DragSourceView {
        DragSourceView(surface: self)
    }

    func updateNSView(_ view: DragSourceView, context: Context) {
        view.surface = self
    }
}

final class DragSourceView: NSView, NSDraggingSource {
    var surface: DragSurface
    /// Set between a mouse-down and the click or drag it turns into.
    private var pressedAt: CGPoint?

    init(surface: DragSurface) {
        self.surface = surface
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            pressedAt = nil
            surface.onDoubleClick()
        } else {
            pressedAt = event.locationInWindow
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = pressedAt,
              hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > 4
        else { return }
        // Cleared before writing the file, so a failed write isn't retried on every drag event.
        pressedAt = nil
        guard let url = surface.file() else { return }
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        item.setDraggingFrame(bounds, contents: surface.image.map { NSImage(cgImage: $0, size: bounds.size) })
        beginDraggingSession(with: [item], event: event, source: self)
    }

    override func mouseUp(with event: NSEvent) {
        guard pressedAt != nil else { return }
        pressedAt = nil
        surface.onClick()
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy
    }

    func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) {
        window?.animator().alphaValue = 0.35
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        if operation.isEmpty {
            window?.animator().alphaValue = 1
        } else {
            surface.onDrop()
        }
    }
}
