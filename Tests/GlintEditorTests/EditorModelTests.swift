import CoreGraphics
import Foundation
import GlintCore
import Testing
@testable import GlintEditor

@MainActor
private func makeModel() -> EditorModel {
    let context = CGContext(
        data: nil, width: 200, height: 100, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    let defaults = UserDefaults(suiteName: "GlintEditorTests-\(UUID().uuidString)")!
    return EditorModel(screenshot: Screenshot(image: context.makeImage()!, scale: 2), preferences: Preferences(defaults: defaults)) { _ in }
}

struct EditorModelTests {
    @Test func typedTextCommitsAsOneUndoStep() {
        let model = makeModel()
        model.beginText(at: CGPoint(x: 10, y: 40))
        model.updateText("H")
        model.updateText("Hi")
        #expect(!model.history.canUndo)
        model.endTextEditing()
        #expect(model.markup.annotations.count == 1)
        model.undo()
        #expect(model.markup.annotations.isEmpty)
    }

    @Test func emptyTextLeavesNothingBehind() {
        let model = makeModel()
        model.beginText(at: CGPoint(x: 10, y: 40))
        model.endTextEditing()
        #expect(model.markup.annotations.isEmpty)
        #expect(!model.history.canUndo)
        #expect(model.selection == nil)
    }

    @Test func restylingTheSelectionIsUndoable() {
        let model = makeModel()
        let arrow = Annotation(kind: .arrow(from: .zero, to: CGPoint(x: 20, y: 20)), color: .red, strokeWidth: 5)
        model.add(arrow)
        model.setColor(.blue)
        #expect(model.selectedAnnotation?.color == .blue)
        model.undo()
        #expect(model.markup.annotation(arrow.id)?.color == .red)
    }

    @Test func cropAppliesOnReturnAndRestoresTheTool() {
        let model = makeModel()
        model.selectTool(.pen)
        model.selectTool(.crop)
        #expect(model.cropDraft == model.imageBounds)
        model.updateCropDraft(CGRect(x: 10.2, y: 5, width: 40, height: 30))
        model.applyCrop()
        #expect(model.tool == .pen)
        #expect(model.markup.crop == CGRect(x: 10, y: 5, width: 40, height: 30))
    }

    @Test func cancellingCropKeepsTheOldCrop() {
        let model = makeModel()
        model.selectTool(.crop)
        model.updateCropDraft(CGRect(x: 0, y: 0, width: 20, height: 20))
        model.cancelCrop()
        #expect(model.markup.crop == nil)
        #expect(model.tool == .arrow)
        #expect(!model.history.canUndo)
    }

    @Test func undoDropsASelectionThatNoLongerExists() {
        let model = makeModel()
        let counter = Annotation(kind: .counter(1, center: CGPoint(x: 20, y: 20)), color: .red, strokeWidth: 3)
        model.add(counter)
        #expect(model.selection == counter.id)
        model.undo()
        #expect(model.selection == nil)
    }
}
