import AppKit
import SwiftUI

/// SwiftUI content for a floating panel. Reacts to the first click and reports hover even
/// though Glint is not the active app, which SwiftUI's own `onHover` does not promise.
final class PanelHostingView<Content: View>: NSHostingView<Content> {
    var onHover: ((Bool) -> Void)?

    required init(rootView: Content) {
        super.init(rootView: rootView)
        sizingOptions = []
        // AppKit never calls updateTrackingAreas on a panel that hasn't been hovered yet, so the
        // area is added up front.
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        onHover?(true)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onHover?(false)
    }
}
