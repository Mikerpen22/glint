import CoreGraphics
import Testing
@testable import GlintOverlay

struct SelectionGeometryTests {
    private let geometry = SelectionGeometry(bounds: CGRect(x: 0, y: 0, width: 1000, height: 600))

    @Test func dragNormalizesInEveryDirection() {
        let expected = CGRect(x: 100, y: 100, width: 200, height: 50)
        #expect(geometry.rect(from: CGPoint(x: 100, y: 100), to: CGPoint(x: 300, y: 150), square: false, fromCenter: false) == expected)
        #expect(geometry.rect(from: CGPoint(x: 300, y: 150), to: CGPoint(x: 100, y: 100), square: false, fromCenter: false) == expected)
        #expect(geometry.rect(from: CGPoint(x: 300, y: 100), to: CGPoint(x: 100, y: 150), square: false, fromCenter: false) == expected)
    }

    @Test func dragSnapsToWholePoints() {
        let rect = geometry.rect(from: CGPoint(x: 10.4, y: 10.6), to: CGPoint(x: 50.5, y: 30.2), square: false, fromCenter: false)
        #expect(rect == CGRect(x: 10, y: 11, width: 41, height: 19))
    }

    @Test func shiftLocksASquareTowardThePointer() {
        let rect = geometry.rect(from: CGPoint(x: 500, y: 300), to: CGPoint(x: 400, y: 280), square: true, fromCenter: false)
        #expect(rect == CGRect(x: 400, y: 200, width: 100, height: 100))
    }

    @Test func optionGrowsAroundTheAnchor() {
        let rect = geometry.rect(from: CGPoint(x: 500, y: 300), to: CGPoint(x: 560, y: 340), square: false, fromCenter: true)
        #expect(rect == CGRect(x: 440, y: 260, width: 120, height: 80))
    }

    @Test func dragStopsAtTheDisplayEdge() {
        let rect = geometry.rect(from: CGPoint(x: 900, y: 500), to: CGPoint(x: 1400, y: 900), square: false, fromCenter: false)
        #expect(rect == CGRect(x: 900, y: 500, width: 100, height: 100))
    }

    @Test func squareAndCenterShrinkInsteadOfLeavingTheDisplay() {
        let square = geometry.rect(from: CGPoint(x: 950, y: 100), to: CGPoint(x: 1200, y: 400), square: true, fromCenter: false)
        #expect(square == CGRect(x: 950, y: 100, width: 50, height: 50))
        let centered = geometry.rect(from: CGPoint(x: 30, y: 300), to: CGPoint(x: 130, y: 350), square: false, fromCenter: true)
        #expect(centered == CGRect(x: 0, y: 250, width: 60, height: 100))
    }

    @Test func moveStopsAtTheDisplayEdge() {
        let rect = CGRect(x: 100, y: 100, width: 200, height: 100)
        #expect(geometry.moved(rect, by: CGVector(dx: 50, dy: -20)) == CGRect(x: 150, y: 80, width: 200, height: 100))
        #expect(geometry.moved(rect, by: CGVector(dx: 2000, dy: -500)) == CGRect(x: 800, y: 0, width: 200, height: 100))
    }

    @Test func handleHitTestingFindsCornersEdgesAndNothingInside() {
        let rect = CGRect(x: 100, y: 100, width: 200, height: 100)
        #expect(geometry.handle(at: CGPoint(x: 103, y: 197), of: rect) == Handle(x: .min, y: .max))
        #expect(geometry.handle(at: CGPoint(x: 160, y: 95), of: rect) == Handle(x: nil, y: .min))
        #expect(geometry.handle(at: CGPoint(x: 305, y: 150), of: rect) == Handle(x: .max, y: nil))
        #expect(geometry.handle(at: CGPoint(x: 200, y: 150), of: rect) == nil)
        #expect(geometry.handle(at: CGPoint(x: 80, y: 150), of: rect) == nil)
    }

    @Test func tinySelectionsGrabTheNearerEdge() {
        let rect = CGRect(x: 100, y: 100, width: 6, height: 6)
        #expect(geometry.handle(at: CGPoint(x: 105, y: 101), of: rect) == Handle(x: .max, y: .min))
    }

    @Test func resizeMovesOnlyTheGrabbedEdgesAndFlipsPastTheOpposite() {
        let rect = CGRect(x: 100, y: 100, width: 200, height: 100)
        #expect(geometry.resized(rect, handle: Handle(x: .max, y: nil), to: CGPoint(x: 400, y: 0)) == CGRect(x: 100, y: 100, width: 300, height: 100))
        #expect(geometry.resized(rect, handle: Handle(x: .min, y: .max), to: CGPoint(x: 50, y: 250)) == CGRect(x: 50, y: 100, width: 250, height: 150))
        #expect(geometry.resized(rect, handle: Handle(x: nil, y: .max), to: CGPoint(x: 0, y: 40)) == CGRect(x: 100, y: 40, width: 200, height: 60))
    }

    @Test func confinedTrimsToTheDisplay() {
        #expect(geometry.confined(CGRect(x: 900, y: -50, width: 300, height: 200)) == CGRect(x: 900, y: 0, width: 100, height: 150))
        #expect(geometry.confined(CGRect(x: 1200, y: 0, width: 50, height: 50)) == nil)
    }

    @Test func loupeFlipsToStayOnScreen() {
        let middle = geometry.loupeFrame(around: CGPoint(x: 500, y: 300), diameter: 120)
        #expect(middle.minX > 500 && middle.maxY < 300)
        let corner = geometry.loupeFrame(around: CGPoint(x: 990, y: 10), diameter: 120)
        #expect(corner.maxX < 990 && corner.minY > 10)
        #expect(geometry.bounds.contains(corner))
    }

    @Test func sizePillSitsBelowOrTucksInside() {
        let size = CGSize(width: 90, height: 26)
        let below = geometry.pillOrigin(for: CGRect(x: 100, y: 200, width: 300, height: 100), size: size)
        #expect(below == CGPoint(x: 310, y: 166))
        let inside = geometry.pillOrigin(for: CGRect(x: 100, y: 10, width: 300, height: 100), size: size)
        #expect(inside == CGPoint(x: 302, y: 18))
        let clamped = geometry.pillOrigin(for: CGRect(x: 0, y: 200, width: 20, height: 20), size: size)
        #expect(clamped.x == 8)
    }
}
