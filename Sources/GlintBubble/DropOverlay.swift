import AppKit
import GlintCore
import Observation
import SwiftUI

@Observable
final class DropOverlayModel {
    /// Panel-local, y down.
    var highlightFrame = CGRect.zero
    var highlightVisible = false
    var appName = ""
    var flash = 0.0
    var dismissCenter = CGPoint.zero
    var dismissVisible = false
    var dismissActive = false
}

/// The window highlight and the dismiss target, drawn in one click-through panel over the
/// screen under the bubble. Drawing both in one SwiftUI tree lets the highlight glide
/// between windows with a real spring instead of resizing a window frame by frame.
final class DropOverlay {
    let model = DropOverlayModel()
    private let panel: FloatingPanel
    private var screenFrame = CGRect.zero
    private var generation = 0

    init(level: NSWindow.Level) {
        panel = FloatingPanel(level: level, focus: .never)
        panel.ignoresMouseEvents = true
        panel.isMovable = false
        let hosting = NSHostingView(rootView: DropOverlayView(model: model))
        hosting.sizingOptions = []
        panel.contentView = hosting
    }

    func begin(on screen: NSScreen, allowsDismiss: Bool) {
        generation += 1
        move(to: screen)
        panel.orderFrontRegardless()
        withAnimation(Motion.standard) { model.dismissVisible = allowsDismiss }
    }

    /// Follows the bubble onto another display. The highlight restarts there instead of
    /// gliding across the gap.
    func move(to screen: NSScreen) {
        guard screen.frame != screenFrame else { return }
        screenFrame = screen.frame
        panel.setFrame(screen.frame, display: true)
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            model.highlightVisible = false
            model.dismissCenter = local(BubbleLayout.dismissCenter(in: screen.visibleFrame))
        }
    }

    func update(highlight target: WindowTarget?, dismissActive: Bool) {
        if model.dismissActive != dismissActive {
            withAnimation(Motion.standard) { model.dismissActive = dismissActive }
        }
        guard let target else {
            if model.highlightVisible { withAnimation(Motion.standard) { model.highlightVisible = false } }
            return
        }
        let frame = local(target.frame)
        if model.highlightVisible {
            guard frame != model.highlightFrame else { return }
            withAnimation(Motion.standard) {
                model.highlightFrame = frame
                model.appName = target.appName
            }
        } else {
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                model.highlightFrame = frame
                model.appName = target.appName
            }
            withAnimation(Motion.standard) { model.highlightVisible = true }
        }
    }

    /// A shutter: the highlight flashes white, then everything fades.
    func flashAndEnd(then action: @escaping () -> Void) {
        withAnimation(.easeOut(duration: 0.06)) { model.flash = 0.75 } completion: { [weak self] in
            withAnimation(.easeOut(duration: 0.28)) { self?.model.flash = 0 }
            self?.end()
            action()
        }
    }

    func end() {
        generation += 1
        let ending = generation
        withAnimation(Motion.standard) {
            model.dismissVisible = false
            model.dismissActive = false
            model.highlightVisible = false
        } completion: { [weak self] in
            guard let self, generation == ending else { return }
            panel.orderOut(nil)
            screenFrame = .zero
        }
    }

    private func local(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x - screenFrame.minX, y: screenFrame.maxY - point.y)
    }

    private func local(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX - screenFrame.minX, y: screenFrame.maxY - rect.maxY, width: rect.width, height: rect.height)
    }
}

private struct DropOverlayView: View {
    let model: DropOverlayModel

    var body: some View {
        ZStack(alignment: .topLeading) {
            highlight
            dismissTarget
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var highlight: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let frame = model.highlightFrame
        return shape
            .fill(Accent.color.opacity(0.18))
            .overlay { shape.fill(.white.opacity(model.flash)) }
            .overlay { shape.strokeBorder(Accent.color, lineWidth: 3) }
            .overlay(alignment: .top) {
                Text(model.appName)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .glassEffect(.regular, in: .capsule)
                    .contentTransition(.opacity)
                    .padding(.top, 12)
                    .opacity(model.appName.isEmpty ? 0 : 1)
            }
            .frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY)
            .opacity(model.highlightVisible ? 1 : 0)
    }

    private var dismissTarget: some View {
        Image(systemName: "xmark")
            .font(.system(size: 20, weight: .semibold))
            .foregroundStyle(.primary)
            .frame(width: BubbleMetrics.dismissDiameter, height: BubbleMetrics.dismissDiameter)
            .glassEffect(.regular, in: .circle)
            .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
            .scaleEffect(model.dismissActive ? 1.22 : 1)
            .offset(y: model.dismissVisible ? 0 : 48)
            .opacity(model.dismissVisible ? 1 : 0)
            .position(model.dismissCenter)
    }
}
