import GlintCore
import SwiftUI

/// The app icon's aperture, drawn live so its blades can open. Sizes are in the icon's own
/// units (`App/AppIcon.icon`, 1024 across), scaled so the bezel's outer hairline fills the frame.
struct IrisMark: View {
    /// 0 is shut, 1 is the icon's opening. A spring may overshoot it a little.
    var progress: Double

    var body: some View {
        GeometryReader { geometry in
            let unit = geometry.size.width / (IrisBlade.extent * 2)
            ZStack {
                Circle()
                    .fill(Self.backing)
                    .frame(width: 680 * unit, height: 680 * unit)
                Circle()
                    .fill(RadialGradient(stops: Self.light, center: .center, startRadius: 0, endRadius: 262 * unit))
                    .frame(width: 524 * unit, height: 524 * unit)
                    .scaleEffect(0.7 + 0.3 * progress)
                    .opacity(0.2 + 0.8 * progress)
                ZStack {
                    ForEach(0..<6, id: \.self) { index in
                        IrisBlade(index: index, progress: progress)
                            .fill(LinearGradient(colors: Self.bladeTones[index % 2], startPoint: Self.rims[index], endPoint: Self.tips[index]))
                    }
                }
                .compositingGroup()
                .shadow(color: .black.opacity(0.55), radius: 8 * unit)
                Circle()
                    .strokeBorder(Self.bezel, lineWidth: 30 * unit)
                    .frame(width: 692 * unit, height: 692 * unit)
                    .shadow(color: .black.opacity(0.45), radius: 6 * unit)
                Circle()
                    .strokeBorder(Color(red: 0.95, green: 0.95, blue: 0.957).opacity(0.35), lineWidth: 2 * unit)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private static let backing = Color(red: 0.03, green: 0.03, blue: 0.035)
    private static let light: [Gradient.Stop] = [
        .init(color: Color(hex: 0xFFC15C), location: 0),
        .init(color: Color(hex: 0xFF9F0A), location: 0.3),
        .init(color: Color(hex: 0xF26A00), location: 0.55),
        .init(color: Color(hex: 0x5C1F00), location: 0.8),
        .init(color: .black, location: 1),
    ]
    private static let bladeTones = [[Color(hex: 0x3C3C41), Color(hex: 0x111113)], [Color(hex: 0x46464B), Color(hex: 0x18181A)]]
    private static let bezel = LinearGradient(
        stops: [.init(color: Color(hex: 0x77777D), location: 0), .init(color: Color(hex: 0x2E2E32), location: 0.5), .init(color: Color(hex: 0x141416), location: 1)],
        startPoint: UnitPoint(x: 0.15, y: 0), endPoint: UnitPoint(x: 0.85, y: 1)
    )

    /// Each blade is shaded from the middle of its rim to its tip, like the icon. The axis is
    /// taken from the open iris and stays put while the blade turns, as if lit from one place.
    private static let openBlades = BrandGlyph.irisBlades(radius: IrisBlade.bladeRadius, gap: IrisBlade.gap)
    private static let rims = openBlades.map { unitPoint($0[19]) }
    private static let tips = openBlades.map { unitPoint($0[0]) }

    private static func unitPoint(_ point: SIMD2<Double>) -> UnitPoint {
        UnitPoint(x: 0.5 + point.x / (IrisBlade.extent * 2), y: 0.5 + point.y / (IrisBlade.extent * 2))
    }
}

/// One blade of the iris. Opening and turning both follow `progress`, so SwiftUI animates
/// the whole mechanism by interpolating a single number.
nonisolated struct IrisBlade: Shape {
    let index: Int
    var progress: Double

    /// Icon units from the center to the bezel's outer hairline.
    static let extent: Double = 346
    /// Blade length in icon units, tucked just under the bezel.
    static let bladeRadius: Double = 318
    static let gap: Double = 5

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    /// Nearly shut, the blades still leave a pinhole, the way a real iris stops down.
    private static let shutOpening = 0.08
    private static let openOpening = 0.472
    /// The blades swing this far as they open, which is what reads as an iris and not a zoom.
    private static let swing = Angle.degrees(-48)

    func path(in rect: CGRect) -> Path {
        let unit = rect.width / (Self.extent * 2)
        let opening = Self.shutOpening + (Self.openOpening - Self.shutOpening) * progress
        let blades = BrandGlyph.irisBlades(radius: Self.bladeRadius * unit, gap: Self.gap * unit, opening: opening)
        let turn = Self.swing.radians * (1 - progress)
        let (sine, cosine) = (sin(turn), cos(turn))
        let points = blades[index].map { point in
            CGPoint(x: rect.midX + point.x * cosine - point.y * sine, y: rect.midY + point.x * sine + point.y * cosine)
        }
        return Path { path in path.addLines(points); path.closeSubpath() }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// The welcome stage: the iris opens once, and the light blooms through it.
struct IrisAperture: View {
    @State private var progress: Double = Motion.reduceMotion ? 1 : 0

    var body: some View {
        IrisMark(progress: progress)
            .frame(width: 212, height: 212)
            .shadow(color: .black.opacity(0.22), radius: 18, y: 10)
            .onAppear {
                guard progress < 1 else { return }
                withAnimation(.spring(duration: 1.5, bounce: 0.16).delay(0.35)) { progress = 1 }
            }
    }
}
