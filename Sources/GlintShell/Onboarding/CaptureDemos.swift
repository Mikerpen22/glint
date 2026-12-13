import GlintCore
import SwiftUI

/// The shortcut step's hero: the binding's keys, and a miniature screen where they are pressed,
/// an area is dragged out, the shutter flashes and the preview card arrives. Once the person
/// captures for real, the loop rests on the card with a checkmark.
struct ShortcutDemo: View {
    let keys: [String]
    let done: Bool

    struct Frame {
        var press = 0.0
        var dim = 0.0
        var pointer = rest
        var pointerOpacity = 1.0
        var selecting = 0.0
        var flash = 0.0
        var card = 0.0
    }

    private static let rest = CGPoint(x: 0.6, y: 0.9)
    private static let anchor = CGPoint(x: 0.385, y: 0.37)
    private static let corner = CGPoint(x: 0.84, y: 0.7)
    private static let area = CGRect(x: anchor.x, y: anchor.y, width: corner.x - anchor.x, height: corner.y - anchor.y)
    private static let screen = CGSize(width: 372, height: 204)
    private static let final = Frame(pointer: corner, pointerOpacity: 0, card: 1)

    private static let timeline = KeyframeTimeline(initialValue: Frame()) {
        KeyframeTrack(\.press) {
            LinearKeyframe(0, duration: 0.5)
            CubicKeyframe(1, duration: 0.1)
            CubicKeyframe(0, duration: 0.2)
            LinearKeyframe(0, duration: 4.8)
        }
        KeyframeTrack(\.dim) {
            LinearKeyframe(0, duration: 0.6)
            CubicKeyframe(1, duration: 0.25)
            LinearKeyframe(1, duration: 1.7)
            CubicKeyframe(0, duration: 0.2)
            LinearKeyframe(0, duration: 2.85)
        }
        KeyframeTrack(\.pointer) {
            LinearKeyframe(rest, duration: 0.8)
            CubicKeyframe(anchor, duration: 0.45)
            LinearKeyframe(anchor, duration: 0.1)
            CubicKeyframe(corner, duration: 1.05)
            LinearKeyframe(corner, duration: 2.5)
            LinearKeyframe(rest, duration: 0.05)
            LinearKeyframe(rest, duration: 0.65)
        }
        KeyframeTrack(\.pointerOpacity) {
            LinearKeyframe(1, duration: 2.8)
            CubicKeyframe(0, duration: 0.25)
            LinearKeyframe(0, duration: 2.15)
            CubicKeyframe(1, duration: 0.3)
            LinearKeyframe(1, duration: 0.1)
        }
        KeyframeTrack(\.selecting) {
            LinearKeyframe(0, duration: 1.35)
            LinearKeyframe(1, duration: 0.01)
            LinearKeyframe(1, duration: 1.19)
            LinearKeyframe(0, duration: 0.01)
            LinearKeyframe(0, duration: 3.04)
        }
        KeyframeTrack(\.flash) {
            LinearKeyframe(0, duration: 2.55)
            LinearKeyframe(1, duration: 0.05)
            CubicKeyframe(0, duration: 0.3)
            LinearKeyframe(0, duration: 2.7)
        }
        KeyframeTrack(\.card) {
            LinearKeyframe(0, duration: 2.75)
            SpringKeyframe(1, duration: 0.5, spring: Spring(response: 0.32, dampingRatio: 0.86))
            LinearKeyframe(1, duration: 1.35)
            CubicKeyframe(0, duration: 0.35)
            LinearKeyframe(0, duration: 0.65)
        }
    }

    var body: some View {
        Storyboard(timeline: Self.timeline, still: Self.final, settled: done ? Self.final : nil) { frame in
            VStack(spacing: 24) {
                HStack(spacing: 10) {
                    ForEach(Array(keys.enumerated()), id: \.offset) { _, key in Keycap(label: key, press: frame.press) }
                }
                .accessibilityElement()
                .accessibilityLabel(keys.joined())
                MiniScreen(size: Self.screen) { size in
                    let dragged = CGRect(
                        x: min(Self.anchor.x, frame.pointer.x), y: min(Self.anchor.y, frame.pointer.y),
                        width: abs(frame.pointer.x - Self.anchor.x), height: abs(frame.pointer.y - Self.anchor.y)
                    )
                    MiniSelection(screen: size, area: dragged, dim: frame.dim, showsArea: frame.selecting > 0.5)
                    Color.white
                        .frame(width: Self.area.width * size.width, height: Self.area.height * size.height)
                        .offset(x: Self.area.minX * size.width, y: Self.area.minY * size.height)
                        .opacity(frame.flash * 0.6)
                    MiniCard(screen: size, area: Self.area, arrival: frame.card, done: done)
                    MiniPointer()
                        .offset(x: frame.pointer.x * size.width, y: frame.pointer.y * size.height)
                        .opacity(frame.pointerOpacity)
                }
            }
        }
    }
}

/// The bubble step's loop: the bubble leaves the screen's edge, crosses onto a window, the
/// window lights up, the shutter flashes and the card arrives while the bubble springs home.
struct BubbleDemo: View {
    struct Frame {
        var bubble = rest
        var pointer = rest
        var pointerOpacity = 0.0
        var lift = 0.0
        var hover = 0.0
        var flash = 0.0
        var card = 0.0
    }

    private static let rest = CGPoint(x: 0.95, y: 0.42)
    private static let target = CGPoint(x: MiniLayout.frontWindow.midX, y: MiniLayout.frontWindow.midY)
    private static let screen = CGSize(width: 420, height: 236)
    private static let bubbleSize: CGFloat = 28
    private static let final = Frame(card: 1)

    private static let timeline = KeyframeTimeline(initialValue: Frame()) {
        KeyframeTrack(\.bubble) {
            LinearKeyframe(rest, duration: 0.85)
            CubicKeyframe(target, duration: 1.1)
            LinearKeyframe(target, duration: 0.45)
            SpringKeyframe(rest, duration: 0.55, spring: Spring(response: 0.32, dampingRatio: 0.86))
            LinearKeyframe(rest, duration: 2.65)
        }
        KeyframeTrack(\.pointer) {
            LinearKeyframe(rest, duration: 0.85)
            CubicKeyframe(target, duration: 1.1)
            LinearKeyframe(target, duration: 3.0)
            LinearKeyframe(rest, duration: 0.05)
            LinearKeyframe(rest, duration: 0.6)
        }
        KeyframeTrack(\.pointerOpacity) {
            LinearKeyframe(0, duration: 0.3)
            CubicKeyframe(1, duration: 0.25)
            LinearKeyframe(1, duration: 1.85)
            CubicKeyframe(0, duration: 0.25)
            LinearKeyframe(0, duration: 2.95)
        }
        KeyframeTrack(\.lift) {
            LinearKeyframe(0, duration: 0.7)
            CubicKeyframe(1, duration: 0.15)
            LinearKeyframe(1, duration: 1.4)
            CubicKeyframe(0, duration: 0.15)
            LinearKeyframe(0, duration: 3.2)
        }
        KeyframeTrack(\.hover) {
            LinearKeyframe(0, duration: 1.6)
            CubicKeyframe(1, duration: 0.2)
            LinearKeyframe(1, duration: 0.6)
            CubicKeyframe(0, duration: 0.2)
            LinearKeyframe(0, duration: 3.0)
        }
        KeyframeTrack(\.flash) {
            LinearKeyframe(0, duration: 2.4)
            LinearKeyframe(1, duration: 0.05)
            CubicKeyframe(0, duration: 0.3)
            LinearKeyframe(0, duration: 2.85)
        }
        KeyframeTrack(\.card) {
            LinearKeyframe(0, duration: 2.7)
            SpringKeyframe(1, duration: 0.5, spring: Spring(response: 0.32, dampingRatio: 0.86))
            LinearKeyframe(1, duration: 1.4)
            CubicKeyframe(0, duration: 0.35)
            LinearKeyframe(0, duration: 0.65)
        }
    }

    var body: some View {
        Storyboard(timeline: Self.timeline, still: Self.final) { frame in
            MiniScreen(size: Self.screen) { size in
                let window = MiniLayout.frontWindow
                let windowRect = CGRect(x: window.minX * size.width, y: window.minY * size.height, width: window.width * size.width, height: window.height * size.height)
                let outline = RoundedRectangle(cornerRadius: windowRect.height * 0.05, style: .continuous)
                outline
                    .fill(.tint.opacity(0.16))
                    .overlay { outline.strokeBorder(.tint, lineWidth: 2) }
                    .frame(width: windowRect.width, height: windowRect.height)
                    .offset(x: windowRect.minX, y: windowRect.minY)
                    .opacity(frame.hover)
                Color.white
                    .clipShape(outline)
                    .frame(width: windowRect.width, height: windowRect.height)
                    .offset(x: windowRect.minX, y: windowRect.minY)
                    .opacity(frame.flash * 0.6)
                MiniCard(screen: size, area: window, arrival: frame.card)
                MiniBubble(lift: frame.lift)
                    .frame(width: Self.bubbleSize, height: Self.bubbleSize)
                    .offset(x: frame.bubble.x * size.width - Self.bubbleSize / 2, y: frame.bubble.y * size.height - Self.bubbleSize / 2)
                MiniPointer(pressed: frame.lift > 0.5)
                    .offset(x: frame.pointer.x * size.width + 2, y: frame.pointer.y * size.height + 2)
                    .opacity(frame.pointerOpacity)
            }
        }
    }
}

/// The capture bubble in miniature: Glint's mark on a light disc that lifts when grabbed.
private struct MiniBubble: View {
    var lift: Double

    private static let mark = BrandGlyph.image(size: 17)

    var body: some View {
        Image(nsImage: Self.mark)
            .renderingMode(.template)
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .windowBackgroundColor), in: .circle)
            .shadow(color: .black.opacity(0.22 + 0.12 * lift), radius: 3 + 5 * lift, y: 1 + 3 * lift)
            .scaleEffect(1 + 0.12 * lift)
    }
}

/// The permission step's hint: Glint's row in System Settings, and a pointer turning it on.
/// It repeats until macOS reports the grant, then rests on.
struct PermissionDemo: View {
    let granted: Bool

    struct Frame {
        var on = 0.0
        var pointer = rest
        var pointerOpacity = 0.0
        var press = 0.0
        var row = 1.0
    }

    private static let pane = CGSize(width: 420, height: 138)
    private static let toggle = CGPoint(x: 372, y: 92)
    private static let rest = CGPoint(x: 320, y: 160)
    private static let final = Frame(on: 1, pointer: toggle, pointerOpacity: 0)

    private static let timeline = KeyframeTimeline(initialValue: Frame()) {
        KeyframeTrack(\.pointerOpacity) {
            LinearKeyframe(0, duration: 0.4)
            CubicKeyframe(1, duration: 0.25)
            LinearKeyframe(1, duration: 1.15)
            CubicKeyframe(0, duration: 0.3)
            LinearKeyframe(0, duration: 2.7)
        }
        KeyframeTrack(\.pointer) {
            LinearKeyframe(rest, duration: 0.7)
            CubicKeyframe(toggle, duration: 0.6)
            LinearKeyframe(toggle, duration: 3.5)
        }
        KeyframeTrack(\.press) {
            LinearKeyframe(0, duration: 1.35)
            LinearKeyframe(1, duration: 0.08)
            CubicKeyframe(0, duration: 0.15)
            LinearKeyframe(0, duration: 3.22)
        }
        KeyframeTrack(\.on) {
            LinearKeyframe(0, duration: 1.42)
            SpringKeyframe(1, duration: 0.35, spring: Spring(response: 0.32, dampingRatio: 0.86))
            LinearKeyframe(1, duration: 2.18)
            LinearKeyframe(0, duration: 0.01)
            LinearKeyframe(0, duration: 0.84)
        }
        KeyframeTrack(\.row) {
            LinearKeyframe(1, duration: 3.7)
            CubicKeyframe(0.3, duration: 0.25)
            LinearKeyframe(0.3, duration: 0.02)
            CubicKeyframe(1, duration: 0.3)
            LinearKeyframe(1, duration: 0.53)
        }
    }

    var body: some View {
        Storyboard(timeline: Self.timeline, still: Self.final, settled: granted ? Self.final : nil) { frame in
            ZStack(alignment: .topLeading) {
                SettingsPane {
                    HStack(spacing: 12) {
                        IrisMark(progress: 1)
                            .padding(4)
                            .frame(width: 36, height: 36)
                            .background(.black, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        Text(verbatim: "Glint")
                            .font(.system(size: 15, weight: .medium))
                        Spacer()
                        MiniSwitch(on: frame.on)
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 64)
                    .background(.quinary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .opacity(frame.row)
                }
                .frame(width: Self.pane.width, height: Self.pane.height)
                MiniPointer(pressed: frame.press > 0.5)
                    .offset(x: frame.pointer.x, y: frame.pointer.y)
                    .opacity(frame.pointerOpacity)
            }
            .frame(width: Self.pane.width, height: Self.pane.height, alignment: .topLeading)
            .accessibilityElement()
            .accessibilityLabel("Glint, Screen Recording switch")
        }
    }
}

/// System Settings in miniature, opened on the pane the person will look for.
private struct SettingsPane<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = MiniPalette(scheme)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { _ in Circle().fill(palette.ink).frame(width: 9) }
                Text(verbatim: "Screen & System Audio Recording")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.leading, 10)
            }
            .padding(.horizontal, 14)
            .frame(height: 44)
            content
                .padding(.horizontal, 16)
                .padding(.top, 14)
            Spacer(minLength: 0)
        }
        .background(palette.window, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: .black.opacity(0.16), radius: 14, y: 6)
    }
}

private struct MiniSwitch: View {
    var on: Double

    var body: some View {
        ZStack {
            Capsule().fill(.quaternary)
            Capsule().fill(.tint).opacity(on)
            Circle()
                .fill(.white)
                .shadow(color: .black.opacity(0.25), radius: 1, y: 0.5)
                .padding(2)
                .offset(x: -9 + 18 * on)
        }
        .frame(width: 44, height: 26)
    }
}
