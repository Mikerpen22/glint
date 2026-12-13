import GlintCore
import SwiftUI

/// The top of a miniature screen with Glint's mark among the status items, and Glint's menu
/// below it with the person's own shortcuts. On the last step the mark pulses once and then
/// its menu opens. With a `chosen` row the menu is open from the start, for a person whose
/// Capture Area has no shortcut.
struct MenuBarDemo: View {
    let bindings: [HotkeyAction: KeyCombo]
    var chosen: HotkeyAction?

    @Environment(\.colorScheme) private var scheme
    @State private var opened: Bool
    @State private var pulses = 0

    init(bindings: [HotkeyAction: KeyCombo], chosen: HotkeyAction? = nil) {
        self.bindings = bindings
        self.chosen = chosen
        _opened = State(initialValue: chosen != nil || Motion.reduceMotion)
    }

    private static let mark = BrandGlyph.image(size: 17)
    private static let size = CGSize(width: 440, height: 30)

    var body: some View {
        let palette = MiniPalette(scheme)
        VStack(alignment: .trailing, spacing: 5) {
            HStack(spacing: 16) {
                Image(systemName: "applelogo")
                Spacer()
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(.primary.opacity(opened ? 0.16 : 0))
                        .frame(width: 30, height: 22)
                    Circle()
                        .strokeBorder(.tint, lineWidth: 1.5)
                        .frame(width: 24, height: 24)
                        .keyframeAnimator(initialValue: Ring(), trigger: pulses) { circle, ring in
                            circle.scaleEffect(ring.scale).opacity(ring.opacity)
                        } keyframes: { _ in
                            KeyframeTrack(\.scale) { CubicKeyframe(2.8, duration: 1.1) }
                            KeyframeTrack(\.opacity) {
                                LinearKeyframe(0.9, duration: 0.01)
                                CubicKeyframe(0, duration: 1.09)
                            }
                        }
                    Image(nsImage: Self.mark).renderingMode(.template)
                }
                .frame(width: 22)
                Image(systemName: "switch.2")
                Image(systemName: "wifi")
                Image(systemName: "battery.75percent")
                Text(verbatim: "Mon 9:41").monospacedDigit()
            }
            .font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 14)
            .frame(width: Self.size.width, height: Self.size.height)
            .background {
                ZStack {
                    LinearGradient(colors: palette.wallpaper, startPoint: .topLeading, endPoint: .bottomTrailing)
                    palette.menuBar
                }
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
            // Laid out even while closed, so opening it doesn't move the menu bar.
            menu
                .padding(.trailing, 6)
                .opacity(opened ? 1 : 0)
                .scaleEffect(opened ? 1 : 0.96, anchor: .top)
        }
        .accessibilityHidden(true)
        .task {
            guard !opened else { return }
            try? await Task.sleep(for: .milliseconds(450))
            pulses += 1
            try? await Task.sleep(for: .milliseconds(450))
            withAnimation(Motion.standard) { opened = true }
        }
    }

    private struct Ring {
        var scale = 1.0
        var opacity = 0.0
    }

    private var menu: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(HotkeyAction.primaryCaptures, id: \.self) { action in
                let isChosen = action == chosen
                HStack(spacing: 8) {
                    Image(systemName: action.symbolName).frame(width: 18)
                    Text(action.title)
                    Spacer(minLength: 12)
                    Text(bindings[action]?.displayString ?? "")
                        .foregroundStyle(isChosen ? AnyShapeStyle(Accent.onFill.opacity(0.8)) : AnyShapeStyle(.secondary))
                }
                .font(.system(size: 13))
                .foregroundStyle(isChosen ? AnyShapeStyle(Accent.onFill) : AnyShapeStyle(.primary))
                .padding(.horizontal, 8)
                .frame(height: 24)
                .background(isChosen ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
        }
        .padding(5)
        .frame(width: 248)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
    }
}
