import CoreGraphics
import Foundation
import GlintCore
import Testing
@testable import GlintBubble

/// A 1512×949 visible frame on a display that sits to the right of another one.
nonisolated private let visible = CGRect(x: 1000, y: 25, width: 1512, height: 949)

private let front = WindowTarget(id: 1, frame: CGRect(x: 1600, y: 300, width: 500, height: 400), appName: "Front", title: "")
private let back = WindowTarget(id: 2, frame: CGRect(x: 1300, y: 200, width: 1000, height: 700), appName: "Back", title: "")

struct ReleaseTests {
    @Test func insideTheMagnetDismissesEvenOverAWindow() {
        let target = BubbleLayout.dismissCenter(in: visible)
        let full = WindowTarget(id: 3, frame: visible, appName: "Full", title: "")
        let point = CGPoint(x: target.x + 60, y: target.y + 60)
        #expect(BubbleLayout.release(at: point, in: visible, windows: [full]) == .dismiss)
    }

    @Test func overAWindowCapturesTheFrontmostOne() {
        #expect(BubbleLayout.release(at: CGPoint(x: 1800, y: 500), in: visible, windows: [front, back]) == .capture(front))
        #expect(BubbleLayout.release(at: CGPoint(x: 1400, y: 500), in: visible, windows: [front, back]) == .capture(back))
    }

    @Test func theEdgeZoneOnlyDocks() {
        let wide = WindowTarget(id: 4, frame: visible, appName: "Wide", title: "")
        let nearRight = CGPoint(x: visible.maxX - 60, y: 600)
        guard case let .dock(point) = BubbleLayout.release(at: nearRight, in: visible, windows: [wide]) else {
            Issue.record("expected a dock")
            return
        }
        #expect(point == CGPoint(x: visible.maxX - 36, y: 600))
    }

    @Test func overTheDesktopDocksAtTheNearerEdge() {
        let release = BubbleLayout.release(at: CGPoint(x: 1200, y: 700), in: visible, windows: [front])
        #expect(release == .dock(CGPoint(x: visible.minX + 36, y: 700)))
    }

    @Test func momentumCarriesTheDockAcrossTheMiddle() {
        let justLeftOfMiddle = CGPoint(x: visible.midX - 20, y: 500)
        let release = BubbleLayout.release(at: justLeftOfMiddle, velocity: CGVector(dx: 1500, dy: 400), in: visible, windows: [])
        #expect(release == .dock(CGPoint(x: visible.maxX - 36, y: 500 + 400 * BubbleMetrics.momentum)))
    }

    @Test func whileRecordingNothingButDocking() {
        let onWindow = BubbleLayout.release(at: CGPoint(x: 1800, y: 500), in: visible, windows: [front], allowsCapture: false, allowsDismiss: false)
        #expect(onWindow == .dock(CGPoint(x: visible.maxX - 36, y: 500)))
        let onTarget = BubbleLayout.release(at: BubbleLayout.dismissCenter(in: visible), in: visible, windows: [], allowsDismiss: false)
        guard case .dock = onTarget else {
            Issue.record("expected a dock")
            return
        }
    }
}

struct DockingTests {
    @Test func clampsIntoTheVisibleFrame() {
        #expect(BubbleLayout.dockedCenter(near: CGPoint(x: 2400, y: 2000), in: visible) == CGPoint(x: visible.maxX - 36, y: visible.maxY - 36))
        #expect(BubbleLayout.dockedCenter(near: CGPoint(x: 900, y: -300), in: visible) == CGPoint(x: visible.minX + 36, y: visible.minY + 36))
    }

    @Test func firstLaunchIsOnTheRightFortyPercentDown() {
        let center = BubbleLayout.firstLaunchCenter(in: visible)
        #expect(center.x == visible.maxX - 36)
        #expect(abs(center.y - (visible.maxY - visible.height * 0.4)) < 0.001)
    }
}

struct FanTests {
    private let count = HotkeyAction.primaryCaptures.count
    private let margin = BubbleMetrics.fanItemDiameter / 2

    private func centers(around center: CGPoint) -> [CGPoint] {
        BubbleLayout.fanOffsets(count: count, around: center, in: visible).map { center.offset(by: $0) }
    }

    @Test(arguments: [
        CGPoint(x: visible.maxX - 36, y: visible.midY),
        CGPoint(x: visible.minX + 36, y: visible.midY),
        CGPoint(x: visible.maxX - 36, y: visible.minY + 36),
        CGPoint(x: visible.maxX - 36, y: visible.maxY - 36),
        CGPoint(x: visible.minX + 36, y: visible.minY + 36),
        CGPoint(x: visible.minX + 36, y: visible.maxY - 36),
    ])
    func opensInwardAndStaysOnScreen(center: CGPoint) {
        let items = centers(around: center)
        #expect(items.count == count)
        for item in items {
            #expect(visible.insetBy(dx: margin, dy: margin).contains(item))
        }
        let meanX = items.map(\.x).reduce(0, +) / CGFloat(items.count)
        let inwardIsLeft = center.x > visible.midX
        #expect(inwardIsLeft ? meanX < center.x : meanX > center.x)
    }

    @Test(arguments: [visible.midY, visible.minY + 36, visible.maxY - 36])
    func itemsNeverOverlapAndRunTopToBottom(y: CGFloat) {
        let items = centers(around: CGPoint(x: visible.maxX - 36, y: y))
        for (upper, lower) in zip(items, items.dropFirst()) {
            #expect(upper.distance(to: lower) >= BubbleMetrics.fanItemDiameter + 8)
            #expect(upper.y > lower.y)
        }
    }

    @Test func midEdgeArcIsSymmetricAroundTheBubble() {
        let center = CGPoint(x: visible.minX + 36, y: visible.midY)
        let items = centers(around: center)
        #expect(abs(items[2].y - center.y) < 0.001)
        #expect(abs((items[0].y - center.y) + (items[4].y - center.y)) < 0.001)
    }
}

struct ElapsedTests {
    @Test(arguments: [
        (0.0, "00:00"), (0.9, "00:00"), (83, "01:23"), (599.99, "09:59"), (3599, "59:59"),
        (3600, "1:00:00"), (3723, "1:02:03"), (-5, "00:00"),
    ])
    func formats(seconds: TimeInterval, expected: String) {
        #expect(BubbleLayout.elapsed(seconds) == expected)
    }
}

struct VelocityTests {
    @Test func measuresTheLastTenthOfASecond() {
        let tracker = VelocityTracker()
            .adding(CGPoint(x: 0, y: 0), at: 0)
            .adding(CGPoint(x: 500, y: 0), at: 1)
            .adding(CGPoint(x: 520, y: 10), at: 1.05)
            .adding(CGPoint(x: 540, y: 20), at: 1.1)
        #expect(abs(tracker.velocity.dx - 400) < 0.001)
        #expect(abs(tracker.velocity.dy - 200) < 0.001)
    }

    @Test func aPauseBeforeReleaseMeansNoMomentum() {
        let tracker = VelocityTracker()
            .adding(CGPoint(x: 0, y: 0), at: 0)
            .adding(CGPoint(x: 300, y: 0), at: 0.05)
            .adding(CGPoint(x: 300, y: 0), at: 0.6)
        #expect(tracker.velocity == .zero)
    }

    @Test func capsAWildFlick() {
        let tracker = VelocityTracker().adding(.zero, at: 0).adding(CGPoint(x: 1000, y: 0), at: 0.05)
        #expect(abs(hypot(tracker.velocity.dx, tracker.velocity.dy) - BubbleMetrics.maxReleaseSpeed) < 0.001)
    }
}

struct SpringTests {
    @Test func settlesOnTheTargetFromAFlick() {
        var state = SpringState(position: .zero, velocity: CGVector(dx: -2000, dy: 800))
        let target = CGPoint(x: 300, y: 100)
        for _ in 0 ..< 120 { state = state.stepped(toward: target, by: 1.0 / 120) }
        #expect(state.isSettled(at: target))
    }
}
