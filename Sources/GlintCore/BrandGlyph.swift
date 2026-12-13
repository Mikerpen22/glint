import AppKit

/// The app icon's mark (a six-blade iris inside a ring) as a template image, so the menu bar and
/// the capture bubble carry the same mark as the app icon.
public enum BrandGlyph {
    public static func image(size: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            let outer = rect.width * 0.46
            let ring = max(1.2, rect.width * 0.075)
            let gap = max(1, rect.width * 0.05)
            NSColor.black.set()
            let inset = rect.width / 2 - outer + ring / 2
            let rim = NSBezierPath(ovalIn: rect.insetBy(dx: inset, dy: inset))
            rim.lineWidth = ring
            rim.stroke()
            for blade in irisBlades(radius: Double(outer - ring - gap), gap: Double(gap)) {
                let path = NSBezierPath()
                path.move(to: CGPoint(x: rect.midX + blade[0].x, y: rect.midY - blade[0].y))
                blade.dropFirst().forEach { path.line(to: CGPoint(x: rect.midX + $0.x, y: rect.midY - $0.y)) }
                path.close()
                path.fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    /// The icon's blades, in a y-down frame around the origin like the icon's SVG. Each blade
    /// edge is a circular arc that continues one side of the hexagonal opening out past the rim.
    /// Blade k sits outside opening corner k + 1, between edge k and edge k + 1, each pulled back
    /// by half the gap. Proportions match `App/AppIcon.icon`. `opening` is the opening's corner
    /// radius as a fraction of `radius`: near 0 the iris is shut, and the default is the icon's.
    nonisolated public static func irisBlades(radius: Double, gap: Double, opening: Double = 0.472) -> [[SIMD2<Double>]] {
        typealias V = SIMD2<Double>
        func length(_ v: V) -> Double { (v * v).sum().squareRoot() }
        func unit(_ v: V) -> V { v / length(v) }
        func nearer(_ p: V, _ q: V, to target: V) -> V { length(p - target) < length(q - target) ? p : q }
        func circle(through a: V, _ b: V, _ c: V) -> (center: V, radius: Double) {
            let d = 2 * (a.x * (b.y - c.y) + b.x * (c.y - a.y) + c.x * (a.y - b.y))
            let (sa, sb, sc) = ((a * a).sum(), (b * b).sum(), (c * c).sum())
            let center = V(sa * (b.y - c.y) + sb * (c.y - a.y) + sc * (a.y - b.y), sa * (c.x - b.x) + sb * (a.x - c.x) + sc * (b.x - a.x)) / d
            return (center, length(a - center))
        }
        func meet(_ c0: V, _ r0: Double, _ c1: V, _ r1: Double, near target: V) -> V {
            let d = length(c1 - c0), along = (r0 * r0 - r1 * r1 + d * d) / (2 * d)
            let h = max(r0 * r0 - along * along, 0).squareRoot()
            let axis = unit(c1 - c0), mid = c0 + axis * along, normal = V(-axis.y, axis.x)
            return nearer(mid + normal * h, mid - normal * h, to: target)
        }
        func arc(_ c: V, _ r: Double, from start: V, to end: V) -> [V] {
            let first = atan2(start.y - c.y, start.x - c.x)
            let sweep = remainder(atan2(end.y - c.y, end.x - c.x) - first, 2 * .pi)
            return (0...12).map { c + V(cos(first + sweep * Double($0) / 12), sin(first + sweep * Double($0) / 12)) * r }
        }

        let cornerRadius = radius * opening, bulge = -radius * 0.145
        let corners = (0..<6).map { k in V(cos(Double(k - 1) * .pi / 3), sin(Double(k - 1) * .pi / 3)) * cornerRadius }
        let edges = (0..<6).map { k -> (center: V, radius: Double, far: V) in
            let start = corners[k], direction = unit(corners[(k + 1) % 6] - start)
            let b = 2 * (start * direction).sum(), c = (start * start).sum() - pow(radius * 1.2, 2)
            let far = start + direction * ((-b + (b * b - 4 * c).squareRoot()) / 2)
            let circle = circle(through: start, (start + far) / 2 + V(-direction.y, direction.x) * bulge, far)
            return (circle.center, circle.radius, far)
        }
        return (0..<6).map { k in
            let corner = corners[(k + 1) % 6], a = edges[k], b = edges[(k + 1) % 6]
            let inside = corner + (unit(corner - corners[k]) + unit(corners[(k + 2) % 6] - corner)) * (radius * 0.1)
            let ra = a.radius + (length(inside - a.center) > a.radius ? gap : -gap) / 2
            let rb = b.radius + (length(inside - b.center) > b.radius ? gap : -gap) / 2
            let apex = meet(a.center, ra, b.center, rb, near: corner)
            let outA = meet(a.center, ra, .zero, radius, near: a.far)
            let outB = meet(b.center, rb, .zero, radius, near: b.far)
            return arc(a.center, ra, from: apex, to: outA) + arc(.zero, radius, from: outA, to: outB) + arc(b.center, rb, from: outB, to: apex)
        }
    }
}
