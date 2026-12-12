import AppKit
import GlintCore
import Observation
import SwiftUI

@Observable
final class SizeReadout {
    var size = CGSize.zero
    var symbol: String?
}

/// "W × H" in points on a glass capsule, next to the selection.
struct SizePill: View {
    let readout: SizeReadout

    var body: some View {
        HStack(spacing: 5) {
            if let symbol = readout.symbol {
                Image(systemName: symbol)
            }
            Text(verbatim: "\(Int(readout.size.width)) × \(Int(readout.size.height))")
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .font(.system(size: 12, weight: .medium))
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .glassEffect(.regular, in: .capsule)
        .animation(Motion.standard, value: readout.size)
        .fixedSize()
    }
}

@Observable
final class WindowName {
    var text = ""
}

/// The app name on a glass capsule, centered on the highlighted window.
struct WindowLabel: View {
    let name: WindowName

    var body: some View {
        Text(name.text)
            .font(.system(size: 13, weight: .medium))
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .glassEffect(.regular, in: .capsule)
            .fixedSize()
    }
}

/// Chrome drawn over the overlay that must never take a click from it.
final class PassthroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// `Motion.standard` for Core Animation: the same spring (response 0.32, damping 0.86 is a
/// 0.32 s perceptual duration with 0.14 bounce), or the same quick ease under Reduce Motion.
enum LayerMotion {
    static func animate(_ layer: CALayer, keyPath: String, from: Any?) {
        let animation: CABasicAnimation
        if Motion.reduceMotion {
            animation = CABasicAnimation(keyPath: keyPath)
            animation.duration = 0.15
            animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        } else {
            let spring = CASpringAnimation(perceptualDuration: 0.32, bounce: 0.14)
            spring.keyPath = keyPath
            spring.duration = spring.settlingDuration
            animation = spring
        }
        animation.fromValue = from
        layer.add(animation, forKey: keyPath)
    }

    /// A short fade for things appearing or leaving, starting from wherever a running fade is.
    static func fade(_ layer: CALayer, to opacity: Float, duration: CFTimeInterval = 0.15) {
        let from = layer.presentation()?.opacity ?? layer.opacity
        layer.opacity = opacity
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = from
        fade.duration = duration
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(fade, forKey: "opacity")
    }
}
