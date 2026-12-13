import AppKit

/// A drawn pointer for recorded demos. Demo recordings leave the real cursor out, and scripted
/// demos never move it, so this window shows where their input lands instead.
public final class GhostCursor {
    public enum Shape {
        case arrow
        case crosshair

        var cursor: NSCursor {
            switch self {
            case .arrow: .arrow
            case .crosshair: .crosshair
            }
        }
    }

    private var location: CGPoint
    private var shape = Shape.arrow
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)

    public init(at location: CGPoint) {
        self.location = location
        // Above the selection overlay, the highest window Glint shows.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isReleasedWhenClosed = false
        set(.arrow)
        panel.orderFrontRegardless()
    }

    public func set(_ shape: Shape) {
        self.shape = shape
        let image = shape.cursor.image
        panel.contentView = NSImageView(image: image)
        panel.setContentSize(image.size)
        place()
    }

    /// Moves along an eased path at display rate. `step` runs at every point, so a demo can post
    /// the mouse event that belongs there.
    public func glide(to target: CGPoint, duration: TimeInterval, step: (CGPoint) -> Void = { _ in }) async {
        let start = location
        let frames = max(1, Int(duration * 60))
        for frame in 1...frames {
            let t = CGFloat(frame) / CGFloat(frames)
            let eased = t < 0.5 ? 4 * t * t * t : 1 - pow(2 - 2 * t, 3) / 2
            location = CGPoint(x: start.x + (target.x - start.x) * eased, y: start.y + (target.y - start.y) * eased)
            place()
            step(location)
            try? await Task.sleep(for: .seconds(1.0 / 60))
        }
    }

    /// The hot spot is measured from the image's top-left corner.
    private func place() {
        let cursor = shape.cursor
        panel.setFrameOrigin(CGPoint(x: location.x - cursor.hotSpot.x, y: location.y - cursor.image.size.height + cursor.hotSpot.y))
    }
}
