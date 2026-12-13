import CoreGraphics
import Foundation
import GlintCore

enum BubbleMetrics {
    static let diameter: CGFloat = 52
    static let radius: CGFloat = diameter / 2
    static let edgeInset: CGFloat = 10
    /// Pointer travel that turns a press into a drag.
    static let dragThreshold: CGFloat = 4
    /// Dropping this close to the left or right edge only docks, never captures.
    static let edgeZone: CGFloat = 90
    static let magnetRadius: CGFloat = 90
    static let dismissDiameter: CGFloat = 56
    /// Height of the dismiss target's center above the bottom of the visible frame.
    static let dismissLift: CGFloat = 84
    static let fanItemDiameter: CGFloat = 40
    static let fanRadius: CGFloat = 88
    /// Closest two fan items may sit, center to center, when a tight corner compresses the arc.
    static let fanMinSpacing: CGFloat = 50
    /// First launch: right edge, this fraction of the visible height down from the top.
    static let firstLaunchDepth: CGFloat = 0.4
    /// How far a release carries along its velocity before docking, in seconds of travel.
    static let momentum: CGFloat = 0.12
    static let maxReleaseSpeed: CGFloat = 2600
    /// The panel is centered on the bubble and big enough for the widest fan plus its labels.
    static let panelSize = CGSize(width: 680, height: 360)
}

enum Side: Equatable {
    case left
    case right

    var opposite: Side { self == .left ? .right : .left }
}

/// What letting go of the bubble at a point means.
enum BubbleRelease: Equatable {
    case dismiss
    case capture(WindowTarget)
    case dock(CGPoint)
}

/// The bubble's decisions as pure functions of points and frames (AppKit global space).
enum BubbleLayout {
    static func side(of point: CGPoint, in frame: CGRect) -> Side {
        point.x < frame.midX ? .left : .right
    }

    /// The resting center against the nearer left or right edge, at `point`'s height.
    static func dockedCenter(near point: CGPoint, in visibleFrame: CGRect) -> CGPoint {
        let margin = BubbleMetrics.edgeInset + BubbleMetrics.radius
        let x = side(of: point, in: visibleFrame) == .left ? visibleFrame.minX + margin : visibleFrame.maxX - margin
        let y = min(max(point.y, visibleFrame.minY + margin), visibleFrame.maxY - margin)
        return CGPoint(x: x, y: y)
    }

    static func firstLaunchCenter(in visibleFrame: CGRect) -> CGPoint {
        dockedCenter(
            near: CGPoint(x: visibleFrame.maxX, y: visibleFrame.maxY - visibleFrame.height * BubbleMetrics.firstLaunchDepth),
            in: visibleFrame
        )
    }

    static func dismissCenter(in visibleFrame: CGRect) -> CGPoint {
        CGPoint(x: visibleFrame.midX, y: visibleFrame.minY + BubbleMetrics.dismissLift)
    }

    static func isInEdgeZone(_ point: CGPoint, of visibleFrame: CGRect) -> Bool {
        point.x < visibleFrame.minX + BubbleMetrics.edgeZone || point.x > visibleFrame.maxX - BubbleMetrics.edgeZone
    }

    /// Dismiss wins inside the magnet, then the frontmost window outside the edge zones,
    /// otherwise the bubble docks where the release velocity carries it.
    static func release(
        at point: CGPoint,
        velocity: CGVector = .zero,
        in visibleFrame: CGRect,
        windows: [WindowTarget],
        allowsCapture: Bool = true,
        allowsDismiss: Bool = true
    ) -> BubbleRelease {
        if allowsDismiss, point.distance(to: dismissCenter(in: visibleFrame)) <= BubbleMetrics.magnetRadius {
            return .dismiss
        }
        if allowsCapture, !isInEdgeZone(point, of: visibleFrame), let window = windows.topmost(at: point) {
            return .capture(window)
        }
        let carried = CGPoint(x: point.x + velocity.dx * BubbleMetrics.momentum, y: point.y + velocity.dy * BubbleMetrics.momentum)
        return .dock(dockedCenter(near: carried, in: visibleFrame))
    }

    /// Offsets from the bubble's center (y up) for `count` fan items on an arc that opens
    /// toward the screen's interior. Near a top or bottom corner the arc turns away from the
    /// edge, and if it still doesn't fit it narrows and moves out so items never overlap.
    static func fanOffsets(count: Int, around center: CGPoint, in visibleFrame: CGRect) -> [CGVector] {
        guard count > 0 else { return [] }
        let inward: Double = side(of: center, in: visibleFrame) == .right ? .pi : 0
        // Item 0 sits at the top whichever way the arc opens.
        let direction: Double = inward == 0 ? 1 : -1
        let itemRadius = BubbleMetrics.fanItemDiameter / 2
        let bounds = visibleFrame.insetBy(dx: itemRadius + 4, dy: itemRadius + 4)
        let spans: [Double] = [150, 130, 110, 95].map { $0 * .pi / 180 }
        let rotations: [Double] = [0] + stride(from: 5.0, through: 90, by: 5).flatMap { [$0, -$0] }.map { $0 * .pi / 180 }

        func layout(span: Double, rotation: Double) -> [CGVector] {
            let step = count > 1 ? span / Double(count - 1) : 0
            let radius = count > 1 ? max(BubbleMetrics.fanRadius, BubbleMetrics.fanMinSpacing / 2 / sin(step / 2)) : BubbleMetrics.fanRadius
            return (0 ..< count).map { index in
                let angle = inward + rotation + direction * (span / 2 - Double(index) * step)
                return CGVector(dx: radius * cos(angle), dy: radius * sin(angle))
            }
        }

        for span in spans {
            for rotation in rotations {
                let offsets = layout(span: span, rotation: rotation)
                if offsets.allSatisfy({ bounds.contains(center.offset(by: $0)) }) { return offsets }
            }
        }
        return layout(span: spans[0], rotation: 0)
    }

    /// "01:23", or "1:02:03" past an hour.
    static func elapsed(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        let hours = total / 3600, minutes = total / 60 % 60, seconds = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, seconds)
            : String(format: "%02d:%02d", minutes, seconds)
    }
}

/// Pointer velocity from the last tenth of a second of samples.
struct VelocityTracker {
    private struct Sample {
        let point: CGPoint
        let time: TimeInterval
    }

    private let samples: [Sample]

    init() { samples = [] }

    private init(samples: [Sample]) { self.samples = samples }

    func adding(_ point: CGPoint, at time: TimeInterval) -> VelocityTracker {
        VelocityTracker(samples: (samples + [Sample(point: point, time: time)]).filter { time - $0.time <= 0.1 })
    }

    var lastPoint: CGPoint? { samples.last?.point }
    var lastTime: TimeInterval? { samples.last?.time }

    /// Points per second, capped so a wild flick still lands gracefully.
    var velocity: CGVector {
        guard let first = samples.first, let last = samples.last, last.time - first.time > 0.008 else { return .zero }
        let duration = last.time - first.time
        let raw = CGVector(dx: (last.point.x - first.point.x) / duration, dy: (last.point.y - first.point.y) / duration)
        let speed = hypot(raw.dx, raw.dy)
        guard speed > BubbleMetrics.maxReleaseSpeed else { return raw }
        let scale = BubbleMetrics.maxReleaseSpeed / speed
        return CGVector(dx: raw.dx * scale, dy: raw.dy * scale)
    }
}

extension CGPoint {
    func distance(to other: CGPoint) -> CGFloat { hypot(x - other.x, y - other.y) }

    func offset(by vector: CGVector) -> CGPoint { CGPoint(x: x + vector.dx, y: y + vector.dy) }

    func vector(to other: CGPoint) -> CGVector { CGVector(dx: other.x - x, dy: other.y - y) }
}
