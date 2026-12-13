import CoreGraphics
import Foundation
import Testing
@testable import GlintEditor

private func box(_ x: CGFloat) -> Annotation {
    Annotation(kind: .rectangle(CGRect(x: x, y: 0, width: 10, height: 10)), color: .red, strokeWidth: 3)
}

private func counter(_ number: Int) -> Annotation {
    Annotation(kind: .counter(number, center: .zero), color: .red, strokeWidth: 3)
}

struct HistoryTests {
    @Test func undoAndRedoStepThroughSnapshots() {
        let one = Markup.empty.adding(box(1))
        let two = one.adding(box(2))
        let history = History().pushing(one).pushing(two)

        #expect(history.undone().present == one)
        #expect(history.undone().undone().present == .empty)
        #expect(history.undone().undone().undone().present == .empty)
        #expect(history.undone().undone().redone().redone().present == two)
        #expect(!History().canUndo)
        #expect(history.canUndo && !history.canRedo)
    }

    @Test func aNewEditDropsTheRedoBranch() {
        let one = Markup.empty.adding(box(1))
        let other = Markup.empty.adding(box(3))
        let history = History().pushing(one).undone().pushing(other)
        #expect(history.present == other)
        #expect(!history.canRedo)
        #expect(history.undone().present == .empty)
    }

    @Test func pushingTheSameMarkupLeavesNoUndoStep() {
        let one = Markup.empty.adding(box(1))
        let history = History().pushing(one).pushing(one)
        #expect(history.past.count == 1)
    }
}

struct CounterTests {
    @Test func numbersContinueFromTheHighest() {
        #expect(Markup.empty.nextCounterNumber == 1)
        #expect(Markup(annotations: [counter(1), counter(2)]).nextCounterNumber == 3)
        #expect(Markup(annotations: [counter(1), counter(5), box(0)]).nextCounterNumber == 6)
        let afterDeletingTheMiddle = Markup(annotations: [counter(1), counter(2), counter(3)]).removing(Markup(annotations: [counter(1), counter(2), counter(3)]).annotations[1].id)
        #expect(afterDeletingTheMiddle.nextCounterNumber == 4)
    }
}

struct ConstraintTests {
    @Test func anglesSnapTo45Degrees() {
        let start = CGPoint(x: 10, y: 10)
        let nearlyFlat = Constrain.angle(from: start, to: CGPoint(x: 110, y: 18))
        #expect(abs(nearlyFlat.y - 10) < 0.001)
        #expect(abs(nearlyFlat.distance(to: start) - hypot(100, 8)) < 0.001)

        let nearlyDiagonal = Constrain.angle(from: start, to: CGPoint(x: -40, y: 65))
        #expect(abs((nearlyDiagonal.x - start.x) + (nearlyDiagonal.y - start.y)) < 0.001)
        #expect(nearlyDiagonal.x < start.x)
    }

    @Test func squaresFollowTheDragDirection() {
        let start = CGPoint(x: 50, y: 50)
        #expect(Constrain.square(from: start, to: CGPoint(x: 80, y: 60)) == CGRect(x: 50, y: 50, width: 30, height: 30))
        #expect(Constrain.square(from: start, to: CGPoint(x: 40, y: 10)) == CGRect(x: 10, y: 10, width: 40, height: 40))
    }

    @Test func shiftResizingPivotsOnTheOppositeCorner() {
        let ellipse = Annotation(kind: .ellipse(CGRect(x: 0, y: 0, width: 20, height: 10)), color: .blue, strokeWidth: 3)
        let resized = ellipse.dragging(.rect(RectHandle(x: .max, y: .max)), to: CGPoint(x: 30, y: 12), constrained: true)
        #expect(resized.kind == .ellipse(CGRect(x: 0, y: 0, width: 30, height: 30)))
    }
}
