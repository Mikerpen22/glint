import AppKit
import CoreGraphics
import Foundation
import ImageIO
import GlintCore
import Testing
@testable import GlintEditor

@MainActor
private func makeModel(
    saveFolder: URL? = nil,
    pasteboard: NSPasteboard = .withUniqueName(),
    onUpdate: @escaping (Screenshot) -> Void = { _ in }
) -> EditorModel {
    let context = CGContext(
        data: nil, width: 200, height: 100, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    // A fixed suite, cleared per model: a fresh name per run leaves an empty plist behind.
    let defaults = UserDefaults(suiteName: "GlintEditorTests")!
    defaults.removePersistentDomain(forName: "GlintEditorTests")
    let preferences = Preferences(defaults: defaults)
    if let saveFolder { preferences.saveFolder = saveFolder }
    return EditorModel(
        screenshot: Screenshot(image: context.makeImage()!, scale: 2),
        preferences: preferences,
        pasteboard: pasteboard,
        onUpdate: onUpdate
    )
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

    @Test func savingTwiceWritesOneFileWithTheMarkup() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "GlintEditorTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        var updates: [Screenshot] = []
        let model = makeModel(saveFolder: folder) { updates.append($0) }
        model.commit(Markup(crop: CGRect(x: 0, y: 0, width: 40, height: 30)))
        await model.save()
        await model.save()

        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))
        #expect(files.count == 1)
        #expect(updates.count == 2)
        #expect(updates.allSatisfy { $0.id == model.screenshot.id && $0.fileURL == updates[0].fileURL })
        #expect((updates[1].image.width, updates[1].image.height) == (80, 60))
        #expect(model.feedback == .saved)
    }

    @Test func copyingASavedCaptureRewritesItsFile() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "GlintEditorTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        var updates: [Screenshot] = []
        let model = makeModel(saveFolder: folder, pasteboard: pasteboard) { updates.append($0) }
        await model.save()
        model.commit(Markup(crop: CGRect(x: 0, y: 0, width: 40, height: 30)))
        await model.copy()

        let url = try #require(updates.last?.fileURL)
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let onDisk = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect((onDisk.width, onDisk.height) == (80, 60))
        #expect(pasteboard.canReadObject(forClasses: [NSImage.self]))
        #expect(model.feedback == .copied)
    }

    @Test func backdropChangesKeepTextBeingTyped() {
        let model = makeModel()
        model.setBackdrop(Backdrop())
        model.beginText(at: CGPoint(x: 10, y: 40))
        model.updateText("Hi")
        model.previewBackdrop(Backdrop(padding: 100))
        model.commitPreview()
        #expect(model.editingTextID == nil)
        #expect(model.markup.annotations.count == 1)
        #expect(model.markup.backdrop?.padding == 100)
    }

    @Test func undoWhileCroppingDoesNotReapplyTheUndoneCrop() {
        let model = makeModel()
        model.selectTool(.crop)
        model.updateCropDraft(CGRect(x: 0, y: 0, width: 40, height: 30))
        model.applyCrop()
        model.selectTool(.crop)
        model.undo()
        model.applyCrop()
        #expect(model.markup.crop == nil)
        #expect(model.history.canRedo)
    }
}
