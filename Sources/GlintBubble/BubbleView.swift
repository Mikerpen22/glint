import GlintCore
import Observation
import SwiftUI

@Observable
final class BubbleModel {
    var isVisible = false
    var isHovered = false
    var isPressed = false
    var isDragging = false
    var isExpanded = false
    var isDismissing = false
    /// The side facing the screen's interior: where the timer and the fan's labels go.
    var inward = Side.left
    /// Fan item offsets from the bubble's center, AppKit orientation (y up).
    var fanOffsets: [CGVector] = []
    var hoveredAction: HotkeyAction?
    var recordingStart: Date?
}

/// The bubble, its fan of actions and the recording timer, drawn in a panel centered on
/// the bubble. Input is handled in AppKit by `CaptureBubble`; this view only draws state.
struct BubbleView: View {
    let model: BubbleModel

    var body: some View {
        ZStack {
            ForEach(Array(HotkeyAction.primaryCaptures.enumerated()), id: \.element) { index, action in
                FanItem(action: action, index: index, model: model)
            }
            bubble
        }
        .frame(width: BubbleMetrics.panelSize.width, height: BubbleMetrics.panelSize.height)
    }

    private static let mark = BrandGlyph.image(size: 24)

    private var isRecording: Bool { model.recordingStart != nil }

    /// nil while resting, when the bubble shows Glint's own mark.
    private var symbol: String? {
        if isRecording { return "stop.fill" }
        return model.isExpanded ? "xmark" : nil
    }

    private var scale: CGFloat {
        if model.isDismissing { return 0.2 }
        if !model.isVisible { return 0.5 }
        if model.isDragging { return 1.1 }
        if model.isPressed { return 0.94 }
        return model.isHovered || model.isExpanded ? 1.06 : 1
    }

    private var opacity: Double {
        if model.isDismissing || !model.isVisible { return 0 }
        return model.isHovered || model.isDragging || model.isExpanded || isRecording ? 1 : 0.9
    }

    private var bubble: some View {
        ZStack {
            // A solid core rather than a glass tint: glass in a panel that never becomes key
            // renders inactive and drops its tint.
            if isRecording {
                Circle()
                    .fill(Color(nsColor: .systemRed))
                    .padding(6)
                    .transition(.scale(scale: 0.3).combined(with: .opacity))
            }
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: isRecording ? 16 : 22, weight: .semibold))
                    .foregroundStyle(isRecording ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                    .contentTransition(.symbolEffect(.replace))
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            } else {
                Image(nsImage: BubbleView.mark)
                    .renderingMode(.template)
                    .foregroundStyle(.primary)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .frame(width: BubbleMetrics.diameter, height: BubbleMetrics.diameter)
        .glassEffect(.regular, in: .circle)
        .shadow(
            color: .black.opacity(model.isDragging ? 0.3 : 0.16),
            radius: model.isDragging ? 18 : 7,
            y: model.isDragging ? 10 : 3
        )
        .scaleEffect(scale)
        .overlay(alignment: model.inward == .left ? .leading : .trailing) {
            if let start = model.recordingStart {
                TimerCapsule(start: start)
                    .beside(model.inward)
                    .transition(.scale(scale: 0.6, anchor: model.inward == .left ? .trailing : .leading).combined(with: .opacity))
            }
        }
        .opacity(opacity)
    }
}

private struct FanItem: View {
    let action: HotkeyAction
    let index: Int
    let model: BubbleModel

    private var offset: CGSize {
        guard model.isExpanded, model.fanOffsets.indices.contains(index) else { return .zero }
        let vector = model.fanOffsets[index]
        return CGSize(width: vector.dx, height: -vector.dy)
    }

    private var isHovered: Bool { model.hoveredAction == action }

    /// Opening staggers outward from the top item; closing gathers back in reverse.
    private var stagger: Animation {
        let count = HotkeyAction.primaryCaptures.count
        let delay = model.isExpanded ? Double(index) * 0.028 : Double(count - 1 - index) * 0.014
        return Motion.standard.delay(delay)
    }

    var body: some View {
        Image(systemName: action.symbolName)
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(.primary)
            .frame(width: BubbleMetrics.fanItemDiameter, height: BubbleMetrics.fanItemDiameter)
            .glassEffect(.regular, in: .circle)
        .shadow(color: .black.opacity(0.14), radius: 6, y: 2)
            .scaleEffect(model.isExpanded ? (isHovered ? 1.12 : 1) : 0.4)
            .overlay(alignment: model.inward == .left ? .leading : .trailing) {
                if isHovered {
                    Text(action.title)
                        .font(.system(size: 13, weight: .medium))
                        .fixedSize()
                        .padding(.horizontal, 11)
                        .frame(height: 28)
                        .glassEffect(.regular, in: .capsule)
                        .beside(model.inward)
                        .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: model.inward == .left ? .trailing : .leading)))
                }
            }
            .opacity(model.isExpanded ? 1 : 0)
            .offset(offset)
            .animation(stagger, value: model.isExpanded)
            .animation(Motion.standard, value: isHovered)
            .allowsHitTesting(false)
    }
}

private struct TimerCapsule: View {
    let start: Date

    var body: some View {
        TimelineView(.periodic(from: start, by: 1)) { context in
            let text = BubbleLayout.elapsed(context.date.timeIntervalSince(start))
            Text(text)
                .font(.system(size: 13, weight: .semibold).monospacedDigit())
                .contentTransition(.numericText())
                .animation(Motion.standard, value: text)
        }
        .fixedSize()
        .padding(.horizontal, 11)
        .frame(height: 28)
        .glassEffect(.regular, in: .capsule)
    }
}

private extension View {
    /// Hangs this view off the `side` edge of the view it overlays, 10 pt out. Use inside
    /// `.overlay(alignment: side == .left ? .leading : .trailing)`.
    func beside(_ side: Side) -> some View {
        fixedSize()
            .frame(width: 0, alignment: side == .left ? .trailing : .leading)
            .offset(x: side == .left ? -10 : 10)
    }
}
