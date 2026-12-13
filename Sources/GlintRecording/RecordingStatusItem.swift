import AppKit
import GlintCore
import SwiftUI

/// A red dot and the elapsed time in the menu bar while recording. Clicking it stops.
final class RecordingStatusItem: NSObject {
    @Observable final class Model {
        var seconds = 0
    }

    private let model = Model()
    private let onStop: () -> Void
    private var item: NSStatusItem?
    private var ticker: Task<Void, Never>?

    init(onStop: @escaping () -> Void) {
        self.onStop = onStop
    }

    func show(since start: Date) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.item = item
        guard let button = item.button else { return }
        let content = PassthroughHostingView(rootView: ElapsedView(model: model))
        content.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(content)
        NSLayoutConstraint.activate([
            content.centerXAnchor.constraint(equalTo: button.centerXAnchor),
            content.centerYAnchor.constraint(equalTo: button.centerYAnchor),
        ])
        button.target = self
        button.action = #selector(stop)
        button.toolTip = "Stop Recording"
        button.setAccessibilityLabel("Stop Recording")

        ticker = Task { [weak self, model] in
            while !Task.isCancelled {
                let elapsed = Date.now.timeIntervalSince(start)
                model.seconds = Int(max(0, elapsed))
                self?.fit(content)
                // Wake just after each whole second so the display never lags the clock.
                try? await Task.sleep(for: .seconds(1 - elapsed.truncatingRemainder(dividingBy: 1) + 0.02))
            }
        }
    }

    func hide() {
        ticker?.cancel()
        ticker = nil
        if let item { NSStatusBar.system.removeStatusItem(item) }
        item = nil
    }

    private func fit(_ content: NSView) {
        let width = content.fittingSize.width + 12
        if item?.length != width { item?.length = width }
    }

    @objc private func stop() {
        onStop()
    }

    /// "00:42", or "1:02:03" past an hour.
    static func elapsedText(_ seconds: Int) -> String {
        let (hours, minutes, secs) = (seconds / 3600, seconds / 60 % 60, seconds % 60)
        let tail = String(format: "%02d:%02d", minutes, secs)
        return hours > 0 ? "\(hours):\(tail)" : tail
    }

    private struct ElapsedView: View {
        let model: Model

        var body: some View {
            HStack(spacing: 5) {
                Circle()
                    .fill(.red)
                    .frame(width: 8, height: 8)
                Text(RecordingStatusItem.elapsedText(model.seconds))
                    .font(.system(size: 13, weight: .medium))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(Motion.standard, value: model.seconds)
            }
            .fixedSize()
        }
    }
}

/// Lets clicks fall through to the status bar button underneath.
private final class PassthroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
