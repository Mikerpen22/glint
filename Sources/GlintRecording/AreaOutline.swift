import AppKit
import GlintCore
import SwiftUI

/// A hairline drawn just outside the recorded area, so the user sees exactly what is
/// captured. White while setting up, red once frames are being recorded.
final class AreaOutline {
    @Observable final class Model {
        var isRecording = false
    }

    static let outset: CGFloat = 3

    private let model = Model()
    private lazy var panel = FloatingPanel(content: OutlineView(model: model), level: .statusBar, clickThrough: true)

    func show(around area: CGRect, recording: Bool = false) {
        model.isRecording = recording
        panel.show(at: area.insetBy(dx: -Self.outset, dy: -Self.outset))
    }

    func setRecording(_ recording: Bool) {
        withAnimation(Motion.standard) { model.isRecording = recording }
    }

    func hide() {
        panel.orderOut(nil)
    }
}

private struct OutlineView: View {
    let model: AreaOutline.Model

    var body: some View {
        // A dark halo under a light line keeps the edge readable on any wallpaper.
        let edge = Rectangle().inset(by: AreaOutline.outset / 2)
        ZStack {
            edge.stroke(.black.opacity(0.3), lineWidth: AreaOutline.outset)
            edge.stroke(model.isRecording ? Color.red : .white, lineWidth: 1.5)
        }
    }
}
