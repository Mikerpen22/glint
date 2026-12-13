import AppKit
import GlintCore
import SwiftUI

/// Recording chrome is built from floating panels. The capture filter leaves out Glint's whole
/// app, so none of them ever lands in a recording.
extension FloatingPanel {
    convenience init(content: some View, level: NSWindow.Level, focus: Focus = .never, clickThrough: Bool = false) {
        self.init(level: level, focus: focus)
        ignoresMouseEvents = clickThrough
        contentView = FirstMouseHostingView(rootView: content)
    }

    var fittingSize: CGSize { contentView?.fittingSize ?? .zero }

    func show(at frame: CGRect) {
        setFrame(frame, display: true)
        alphaValue = 1
        canBecomeKey ? makeKeyAndOrderFront(nil) : orderFrontRegardless()
    }

    func fadeOut() {
        NSAnimationContext.animate(Motion.standard) {
            animator().alphaValue = 0
        } completion: { [weak self] in
            self?.orderOut(nil)
        }
    }

    static let chromeLevel = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
}

/// The first click on a panel of an inactive app should press the button under it, not
/// just focus the panel.
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
