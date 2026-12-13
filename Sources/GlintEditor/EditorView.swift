import AppKit
import GlintCore
import SwiftUI

/// The window's content: the canvas with the export controls floating bottom-right.
struct EditorView: View {
    let model: EditorModel
    let canvas: CanvasView

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            CanvasHost(canvas: canvas)
                .ignoresSafeArea()
            ExportBar(model: model)
                .padding(16)
        }
        .task { await model.loadMosaic() }
    }
}

private struct CanvasHost: NSViewRepresentable {
    let canvas: CanvasView

    func makeNSView(context: Context) -> CanvasView { canvas }
    func updateNSView(_ nsView: CanvasView, context: Context) {}
}

/// Drag out, Copy, Save.
private struct ExportBar: View {
    let model: EditorModel

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: "photo")
                .font(.system(size: 14, weight: .medium))
                .frame(width: 34, height: 30)
                .contentShape(Capsule())
                .onDrag {
                    model.dragFile().flatMap { NSItemProvider(contentsOf: $0) } ?? NSItemProvider()
                }
                .help("Drag to Share")
            IconButton(symbol: symbol(success: .copied, failure: .copyFailed, idle: "doc.on.doc"), isAlert: model.feedback == .copyFailed, help: "Copy  ⌘C") {
                Task { await model.copy() }
            }
            IconButton(symbol: symbol(success: .saved, failure: .saveFailed, idle: "square.and.arrow.down"), isAlert: model.feedback == .saveFailed, help: "Save  ⌘S") {
                Task { await model.save() }
            }
        }
        .contentTransition(.symbolEffect(.replace))
        .padding(4)
        .glassEffect(.regular, in: .capsule)
        .animation(Motion.standard, value: model.feedback)
    }

    private func symbol(success: EditorModel.Feedback, failure: EditorModel.Feedback, idle: String) -> String {
        switch model.feedback {
        case success: "checkmark"
        case failure: "exclamationmark.triangle"
        default: idle
        }
    }
}
