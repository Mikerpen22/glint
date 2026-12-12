import CoreGraphics

/// Sizing and zoom math for pinned screenshots.
enum PinGeometry {
    static let screenFraction: CGFloat = 0.8
    static let minimumWidth: CGFloat = 80
    static let maximumScale: CGFloat = 5

    /// The capture at its point size, shrunk to fit the screen when it is bigger.
    static func initialScale(for size: CGSize, on screen: CGSize) -> CGFloat {
        min(1, screen.width * screenFraction / size.width, screen.height * screenFraction / size.height)
    }

    /// Zoom is a multiple of the point size. A capture narrower than the minimum never shrinks.
    static func scale(_ scale: CGFloat, zoomedBy factor: CGFloat, baseWidth: CGFloat) -> CGFloat {
        let lowest = min(1, minimumWidth / baseWidth)
        return min(max(scale * factor, lowest), maximumScale)
    }

    /// Resizes `frame` while the content under `anchor` stays under it.
    static func frame(_ frame: CGRect, resizedTo size: CGSize, around anchor: CGPoint) -> CGRect {
        let x = (anchor.x - frame.minX) / frame.width
        let y = (anchor.y - frame.minY) / frame.height
        return CGRect(x: anchor.x - x * size.width, y: anchor.y - y * size.height, width: size.width, height: size.height)
    }
}
