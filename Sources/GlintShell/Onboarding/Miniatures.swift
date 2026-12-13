import GlintCore
import SwiftUI

/// The synthetic desktop the demos play on. Positions are fractions of the screen, so the same
/// scene draws at any size and a crop of it can fill the preview card.
enum MiniLayout {
    static let backWindow = CGRect(x: 0.07, y: 0.17, width: 0.42, height: 0.66)
    static let frontWindow = CGRect(x: 0.36, y: 0.28, width: 0.5, height: 0.6)
    static let menuBarHeight = 0.06
    static let cardWidth = 0.26
    static let cardInset = 0.035
    /// The size in points the miniature stands for, so the readout shows believable numbers.
    static let pointSize = CGSize(width: 1512, height: 982)
}

struct MiniPalette {
    let wallpaper: [Color]
    let window: Color
    let titleBar: Color
    let ink: Color
    let menuBar: Color

    init(_ scheme: ColorScheme) {
        if scheme == .dark {
            wallpaper = [Color(hex: 0x3C4250), Color(hex: 0x22262E)]
            window = Color(hex: 0x2B2B2E)
            titleBar = Color(hex: 0x353539)
            ink = Color(hex: 0x4E4E54)
            menuBar = .black.opacity(0.3)
        } else {
            wallpaper = [Color(hex: 0xDDE2EA), Color(hex: 0xBAC3D0)]
            window = .white
            titleBar = Color(hex: 0xF3F3F5)
            ink = Color(hex: 0xDCDCE1)
            menuBar = .white.opacity(0.55)
        }
    }
}

/// Wallpaper, menu bar and two windows: one of notes, one with a picture in it.
struct DesktopScene: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let palette = MiniPalette(scheme)
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: palette.wallpaper, startPoint: .topLeading, endPoint: .bottomTrailing)
                palette.menuBar.frame(height: size.height * MiniLayout.menuBarHeight)
                MiniWindow(palette: palette, picture: false)
                    .frame(width: size.width * MiniLayout.backWindow.width, height: size.height * MiniLayout.backWindow.height)
                    .offset(x: size.width * MiniLayout.backWindow.minX, y: size.height * MiniLayout.backWindow.minY)
                MiniWindow(palette: palette, picture: true)
                    .frame(width: size.width * MiniLayout.frontWindow.width, height: size.height * MiniLayout.frontWindow.height)
                    .offset(x: size.width * MiniLayout.frontWindow.minX, y: size.height * MiniLayout.frontWindow.minY)
            }
        }
    }
}

struct MiniWindow: View {
    let palette: MiniPalette
    let picture: Bool

    var body: some View {
        GeometryReader { geometry in
            let height = geometry.size.height
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: height * 0.025) {
                    ForEach(0..<3, id: \.self) { _ in Circle().fill(palette.ink).frame(width: height * 0.04) }
                }
                .padding(.leading, height * 0.05)
                .frame(maxWidth: .infinity, maxHeight: height * 0.12, alignment: .leading)
                .background(palette.titleBar)
                VStack(alignment: .leading, spacing: height * 0.06) {
                    if picture {
                        Picture().frame(maxWidth: .infinity).frame(height: height * 0.46)
                    }
                    ForEach([0.9, 0.75, 0.82, 0.5].prefix(picture ? 2 : 4), id: \.self) { width in
                        Capsule().fill(palette.ink).frame(width: geometry.size.width * 0.86 * width, height: height * 0.045)
                    }
                }
                .padding(height * 0.07)
                Spacer(minLength: 0)
            }
            .background(palette.window)
            .clipShape(RoundedRectangle(cornerRadius: height * 0.05, style: .continuous))
            .shadow(color: .black.opacity(0.18), radius: height * 0.04, y: height * 0.015)
        }
    }
}

/// A quiet landscape: something worth capturing, without a second accent color.
private struct Picture: View {
    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .bottomLeading) {
                LinearGradient(colors: [Color(hex: 0x9FB4C8), Color(hex: 0xD8D2C4)], startPoint: .top, endPoint: .bottom)
                Circle().fill(Color(hex: 0xF4EFE4)).frame(width: size.height * 0.28).offset(x: size.width * 0.68, y: -size.height * 0.52)
                Path { path in
                    path.move(to: CGPoint(x: 0, y: size.height))
                    path.addLine(to: CGPoint(x: size.width * 0.3, y: size.height * 0.42))
                    path.addLine(to: CGPoint(x: size.width * 0.52, y: size.height * 0.7))
                    path.addLine(to: CGPoint(x: size.width * 0.72, y: size.height * 0.5))
                    path.addLine(to: CGPoint(x: size.width, y: size.height))
                    path.closeSubpath()
                }
                .fill(Color(hex: 0x5E6E7E))
            }
            .clipShape(RoundedRectangle(cornerRadius: size.height * 0.06, style: .continuous))
        }
    }
}

/// A rounded miniature display with the desktop on it and the demo drawn over it.
struct MiniScreen<Overlay: View>: View {
    let size: CGSize
    @ViewBuilder let overlay: (CGSize) -> Overlay

    var body: some View {
        ZStack(alignment: .topLeading) {
            DesktopScene()
            overlay(size)
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.16), radius: 14, y: 6)
        .accessibilityHidden(true)
    }
}

/// The preview card in the screen's bottom-left corner, showing `area` of the desktop.
/// `arrival` slides it in from the left edge, the way the real card arrives.
struct MiniCard: View {
    let screen: CGSize
    let area: CGRect
    var arrival: Double
    var done = false

    var body: some View {
        let width = screen.width * MiniLayout.cardWidth
        let height = width * area.height * screen.height / (area.width * screen.width)
        let inset = screen.width * MiniLayout.cardInset
        DesktopScene()
            .frame(width: screen.width, height: screen.height)
            .offset(x: -area.minX * screen.width, y: -area.minY * screen.height)
            .frame(width: area.width * screen.width, height: area.height * screen.height, alignment: .topLeading)
            .clipped()
            .scaleEffect(width / (area.width * screen.width), anchor: .topLeading)
            .frame(width: width, height: height, alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if done {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(Accent.onFill, .tint)
                        .offset(x: 7, y: -7)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
            .shadow(color: .black.opacity(0.28), radius: 6, y: 3)
            .offset(x: inset - (width + inset * 2) * (1 - arrival), y: screen.height - height - inset)
    }
}

/// The selection overlay's dim, with the selected area left clear and outlined.
struct MiniSelection: View {
    let screen: CGSize
    let area: CGRect
    var dim: Double
    var showsArea: Bool

    var body: some View {
        let rect = CGRect(x: area.minX * screen.width, y: area.minY * screen.height, width: area.width * screen.width, height: area.height * screen.height)
        ZStack(alignment: .topLeading) {
            Path { path in
                path.addRect(CGRect(origin: .zero, size: screen))
                if showsArea { path.addRect(rect) }
            }
            .fill(.black.opacity(0.38), style: FillStyle(eoFill: true))
            if showsArea {
                Rectangle()
                    .strokeBorder(.white.opacity(0.9), lineWidth: 1)
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
                Text("\(Int(area.width * MiniLayout.pointSize.width)) × \(Int(area.height * MiniLayout.pointSize.height))")
                    .font(.system(size: 9, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(.black.opacity(0.7), in: .capsule)
                    .fixedSize()
                    // Right-aligned under the selection, where the real overlay puts its pill.
                    .frame(width: rect.width, alignment: .trailing)
                    .offset(x: rect.minX, y: rect.maxY + 5)
            }
        }
        .opacity(dim)
    }
}

/// The macOS arrow pointer, black with a white outline, tip at the frame's top-left.
struct MiniPointer: View {
    var pressed = false

    var body: some View {
        ZStack {
            Arrow().fill(.black)
            Arrow().stroke(.white, style: StrokeStyle(lineWidth: 1.2, lineJoin: .round))
        }
        .frame(width: 12, height: 18)
        .scaleEffect(pressed ? 0.88 : 1, anchor: .topLeading)
        .shadow(color: .black.opacity(0.3), radius: 1.5, y: 1)
    }

    nonisolated private struct Arrow: Shape {
        func path(in rect: CGRect) -> Path {
            let points: [CGPoint] = [(0, 0), (0, 15.5), (3.8, 12), (6.6, 18), (9, 17), (6.3, 11.2), (11.5, 11.2)]
                .map { CGPoint(x: rect.minX + $0.0 * rect.width / 12, y: rect.minY + $0.1 * rect.height / 18) }
            return Path { path in path.addLines(points); path.closeSubpath() }
        }
    }
}

/// One key of the shortcut, drawn large. `press` sinks it.
struct Keycap: View {
    let label: String
    var press: Double = 0

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let face = scheme == .dark ? Color(hex: 0x3A3A3D) : .white
        let edge = scheme == .dark ? Color(hex: 0x1C1C1E) : Color(hex: 0xC9C9CE)
        Text(label)
            .font(.system(size: label.count > 1 ? 18 : 26, weight: .medium))
            .foregroundStyle(.primary)
            .frame(minWidth: 58, minHeight: 58)
            .padding(.horizontal, label.count > 1 ? 10 : 0)
            .background(face, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .background(edge, in: RoundedRectangle(cornerRadius: 12, style: .continuous).offset(y: 3 * (1 - press)))
            .offset(y: 2.5 * press)
            .shadow(color: .black.opacity(0.12), radius: 6, y: 4)
    }
}
