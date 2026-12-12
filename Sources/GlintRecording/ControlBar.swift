import AppKit
import GlintCore
import SwiftUI

/// The pre-roll bar under the area: cancel, audio sources, and Record.
final class ControlBar {
    /// Clear space around the glass inside the panel, so its shadow isn't clipped.
    static let padding: CGFloat = 14
    /// Visual distance between the area's edge and the glass.
    static let gap: CGFloat = 14

    private let panel: FloatingPanel

    init(preferences: Preferences, onRecord: @escaping () -> Void, onCancel: @escaping () -> Void) {
        panel = FloatingPanel(
            content: ControlBarView(preferences: preferences, onRecord: onRecord, onCancel: onCancel),
            level: FloatingPanel.chromeLevel,
            acceptsKey: true
        )
    }

    func show(below area: CGRect) {
        let bounds = ScreenSpace.screen(containing: CGPoint(x: area.midX, y: area.midY))?.visibleFrame ?? area
        panel.show(at: Self.frame(size: panel.fittingSize, below: area, within: bounds, gap: Self.gap - Self.padding))
    }

    func hide() {
        panel.fadeOut()
    }

    /// Centered under `area`; tucked inside its bottom edge when there's no room below,
    /// and always kept on screen.
    static func frame(size: CGSize, below area: CGRect, within bounds: CGRect, gap: CGFloat) -> CGRect {
        let below = area.minY - gap - size.height
        let y = below >= bounds.minY ? below : max(area.minY, bounds.minY) + gap
        let x = min(max(area.midX - size.width / 2, bounds.minX), bounds.maxX - size.width)
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }
}

private struct ControlBarView: View {
    @Bindable var preferences: Preferences
    let onRecord: () -> Void
    let onCancel: () -> Void
    @State private var appeared = false

    static let height: CGFloat = 40

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button(action: onCancel) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .frame(width: Self.height, height: Self.height)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .help("Cancel")

                HStack(spacing: 0) {
                    SourceToggle(symbol: "mic", label: "Microphone", isOn: microphone)
                    SourceToggle(symbol: "speaker.wave.2", label: "System Audio", isOn: $preferences.recordSystemAudio)
                }
                .padding(.horizontal, 4)
                .glassEffect(.regular.interactive(), in: .capsule)

                Button(action: onRecord) {
                    Label("Record", systemImage: "record.circle")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .frame(height: Self.height)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.tint(.red).interactive(), in: .capsule)
                .help("Start Recording")
            }
        }
        .padding(ControlBar.padding)
        .scaleEffect(appeared ? 1 : 0.94)
        .opacity(appeared ? 1 : 0)
        .onAppear {
            withAnimation(Motion.standard) { appeared = true }
        }
    }

    /// Turning the microphone on asks for access right away, so the system prompt never
    /// interrupts the countdown. Denied snaps the toggle back off.
    private var microphone: Binding<Bool> {
        Binding {
            preferences.recordMicrophone
        } set: { isOn in
            preferences.recordMicrophone = isOn
            guard isOn else { return }
            Task {
                if !(await RecordingFile.microphoneAllowed()) { preferences.recordMicrophone = false }
            }
        }
    }
}

private struct SourceToggle: View {
    let symbol: String
    let label: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            withAnimation(Motion.standard) { isOn.toggle() }
        } label: {
            Image(systemName: isOn ? "\(symbol).fill" : symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(isOn ? .primary : .secondary)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 36, height: ControlBarView.height)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}
