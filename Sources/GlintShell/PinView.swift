import SwiftUI

struct PinView: View {
    let model: PinModel
    let image: CGImage
    let copy: () -> Void
    let close: () -> Void
    let zoom: (_ factor: CGFloat, _ anchor: CGPoint) -> Void

    private static let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)

    var body: some View {
        ZStack(alignment: .topLeading) {
            Image(decorative: image, scale: 1)
                .resizable()
                .interpolation(.high)
            PinSurface(close: close, zoom: zoom)
            if model.isHovering {
                toolbar.transition(.opacity)
            }
        }
        .clipShape(Self.shape)
        .overlay(Self.shape.strokeBorder(.primary.opacity(0.12), lineWidth: 0.5).allowsHitTesting(false))
        .environment(\.appearsActive, true)
    }

    private var toolbar: some View {
        GlassEffectContainer(spacing: 6) {
            HStack(spacing: 6) {
                button("Close", "xmark", close)
                button("Copy", "doc.on.doc", copy)
            }
        }
        .padding(8)
        .environment(\.colorScheme, .dark)
    }

    private func button(_ title: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        CircleButton(title, symbol: symbol, action: action)
            // Glass alone disappears into a white capture.
            .background(.black.opacity(0.35), in: .circle)
    }
}
