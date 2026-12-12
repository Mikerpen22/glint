import AppKit
import GlintCore

/// The magnifier that follows the pointer before a drag: about 15 points of the frozen image,
/// one block per pixel with nearest-neighbor sampling, a hairline pixel grid and the pixel
/// under the pointer outlined. Moving it only swaps a tiny cropped image, never a redraw.
@MainActor
final class Loupe {
    let layer = CALayer()
    let diameter: CGFloat

    private let display: FrozenDisplay
    /// Odd, so one pixel sits exactly in the middle.
    private let pixelsAcross: Int
    private let cell: CGFloat
    private let clip = CALayer()
    private let pixels = CALayer()

    init(display: FrozenDisplay) {
        self.display = display
        let scale = max(display.scale, 1)
        let across = Int((15 * scale).rounded())
        pixelsAcross = across.isMultiple(of: 2) ? across + 1 : across
        cell = (120 / CGFloat(pixelsAcross)).rounded()
        diameter = cell * CGFloat(pixelsAcross)
        build(scale: scale)
    }

    /// Centers the loupe's content on `point`, in AppKit global points.
    func show(at point: CGPoint) {
        let scale = display.scale
        let local = CGPoint(x: point.x - display.frame.minX, y: point.y - display.frame.minY)
        let half = pixelsAcross / 2
        let centerX = min(max(Int((local.x * scale).rounded(.down)), 0), display.image.width - 1)
        let centerY = min(max(Int(((display.frame.height - local.y) * scale).rounded(.down)), 0), display.image.height - 1)
        let full = CGRect(x: centerX - half, y: centerY - half, width: pixelsAcross, height: pixelsAcross)
        let visible = full.intersection(CGRect(x: 0, y: 0, width: display.image.width, height: display.image.height))
        pixels.contents = display.image.cropping(to: visible)
        // Image rows run top-down, the layer's y runs up.
        pixels.frame = CGRect(
            x: (visible.minX - full.minX) * cell, y: (full.maxY - visible.maxY) * cell,
            width: visible.width * cell, height: visible.height * cell
        )
    }

    private func build(scale: CGFloat) {
        let bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        let circle = CGPath(ellipseIn: bounds, transform: nil)
        let hairline = 1 / scale

        layer.bounds = bounds
        layer.anchorPoint = .zero
        layer.shadowPath = circle
        layer.shadowColor = .black
        layer.shadowOpacity = 0.35
        layer.shadowRadius = 10
        layer.shadowOffset = CGSize(width: 0, height: -3)

        clip.frame = bounds
        clip.cornerRadius = diameter / 2
        clip.masksToBounds = true
        clip.backgroundColor = .black
        layer.addSublayer(clip)

        pixels.magnificationFilter = .nearest
        pixels.minificationFilter = .nearest
        pixels.contentsGravity = .resize
        clip.addSublayer(pixels)

        let gridPath = CGMutablePath()
        for index in 1..<pixelsAcross {
            let offset = CGFloat(index) * cell
            gridPath.addLines(between: [CGPoint(x: offset, y: 0), CGPoint(x: offset, y: diameter)])
            gridPath.addLines(between: [CGPoint(x: 0, y: offset), CGPoint(x: diameter, y: offset)])
        }
        clip.addSublayer(stroke(gridPath, color: CGColor(gray: 0.5, alpha: 0.22), width: hairline, scale: scale))

        let middle = CGFloat(pixelsAcross / 2) * cell
        let reticle = CGRect(x: middle, y: middle, width: cell, height: cell)
        clip.addSublayer(stroke(CGPath(rect: reticle.insetBy(dx: -hairline * 1.5, dy: -hairline * 1.5), transform: nil),
                                color: CGColor(gray: 0, alpha: 0.6), width: hairline, scale: scale))
        clip.addSublayer(stroke(CGPath(rect: reticle.insetBy(dx: -hairline / 2, dy: -hairline / 2), transform: nil),
                                color: .white, width: hairline, scale: scale))

        layer.addSublayer(stroke(CGPath(ellipseIn: bounds.insetBy(dx: 0.75, dy: 0.75), transform: nil),
                                 color: CGColor(gray: 1, alpha: 0.9), width: 1.5, scale: scale))
        layer.addSublayer(stroke(CGPath(ellipseIn: bounds.insetBy(dx: -hairline / 2, dy: -hairline / 2), transform: nil),
                                 color: CGColor(gray: 0, alpha: 0.35), width: hairline, scale: scale))
    }

    private func stroke(_ path: CGPath, color: CGColor, width: CGFloat, scale: CGFloat) -> CAShapeLayer {
        let shape = CAShapeLayer()
        shape.path = path
        shape.fillColor = nil
        shape.strokeColor = color
        shape.lineWidth = width
        shape.contentsScale = scale
        return shape
    }
}
