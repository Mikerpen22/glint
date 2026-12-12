import AppKit
import GlintCore
import SwiftUI

/// 3, 2, 1 in a glass circle centered on the area. Clicking it skips ahead.
final class Countdown {
    @Observable final class Model {
        var value = 3
    }

    static let diameter: CGFloat = 116
    private static let padding: CGFloat = 24

    private let model = Model()
    private let panel: FloatingPanel

    init(onSkip: @escaping () -> Void) {
        panel = FloatingPanel(content: CountdownView(model: model, onSkip: onSkip), level: FloatingPanel.chromeLevel, acceptsKey: true)
    }

    func show(_ value: Int, centeredOn area: CGRect) {
        model.value = value
        let side = Self.diameter + Self.padding * 2
        panel.show(at: CGRect(x: area.midX - side / 2, y: area.midY - side / 2, width: side, height: side))
    }

    func set(_ value: Int) {
        withAnimation(Motion.standard) { model.value = value }
    }

    func hide() {
        panel.fadeOut()
    }

    private struct CountdownView: View {
        let model: Model
        let onSkip: () -> Void
        @State private var appeared = false

        var body: some View {
            Text(model.value, format: .number)
                .font(.system(size: 56, weight: .semibold))
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
                .frame(width: Countdown.diameter, height: Countdown.diameter)
                .glassEffect(.regular.interactive(), in: .circle)
                .contentShape(.circle)
                .onTapGesture(perform: onSkip)
                .help("Start Now")
                .padding(Countdown.padding)
                .scaleEffect(appeared ? 1 : 0.8)
                .opacity(appeared ? 1 : 0)
                .onAppear {
                    withAnimation(Motion.standard) { appeared = true }
                }
        }
    }
}
