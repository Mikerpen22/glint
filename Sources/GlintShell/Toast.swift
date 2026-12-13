import AppKit
import GlintCore
import SwiftUI

/// A short confirmation near the bottom of the screen. It never takes clicks or focus.
public enum Toast {
    public static func show(_ message: String, symbol: String) {
        present(message, symbol: symbol, on: ScreenSpace.screen(containing: NSEvent.mouseLocation) ?? NSScreen.main)
    }

    private static let duration = Duration.milliseconds(1600)
    private static let bottomInset: CGFloat = 72
    private static var current: (panel: FloatingPanel, expiry: Task<Void, Never>)?

    static func present(_ message: String, symbol: String, on screen: NSScreen?) {
        guard let screen else { return }
        current?.expiry.cancel()
        current?.panel.orderOut(nil)

        // The glass capsule casts its own shadow.
        let panel = FloatingPanel(level: .statusBar, focus: .never, stationary: false, constrainsToScreen: false)
        panel.ignoresMouseEvents = true
        let host = NSHostingView(rootView: ToastView(message: message, symbol: symbol))
        let size = host.fittingSize
        panel.contentView = host

        let target = CGRect(
            x: (screen.visibleFrame.midX - size.width / 2).rounded(), y: screen.visibleFrame.minY + bottomInset,
            width: size.width, height: size.height
        )
        panel.setFrame(Motion.reduceMotion ? target : target.offsetBy(dx: 0, dy: -16), display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.animate(Motion.standard) {
            panel.animator().setFrame(target, display: true)
            panel.animator().alphaValue = 1
        }

        current = (panel, Task {
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            NSAnimationContext.animate(Motion.standard) {
                panel.animator().alphaValue = 0
            } completion: {
                panel.orderOut(nil)
            }
        })
    }
}

private struct ToastView: View {
    let message: String
    let symbol: String

    var body: some View {
        Label(message, systemImage: symbol)
            .font(.system(size: 13, weight: .medium))
            .lineLimit(1)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .capsule)
            .environment(\.appearsActive, true)
            // Room for the glass shadow inside the window.
            .padding(24)
            .fixedSize()
    }
}
