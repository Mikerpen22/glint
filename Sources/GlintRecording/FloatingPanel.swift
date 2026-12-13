import AppKit
import GlintCore
import SwiftUI

/// A borderless, transparent panel that floats above every app on every Space without
/// activating Glint. Recording chrome is built from these; the capture filter leaves out
/// Glint's whole app, so none of them ever lands in a recording.
final class FloatingPanel: NSPanel {
    private let acceptsKey: Bool

    init(content: some View, level: NSWindow.Level, acceptsKey: Bool = false, clickThrough: Bool = false) {
        self.acceptsKey = acceptsKey
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        self.level = level
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = clickThrough
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        // The controls float over another app while recording, so tooltips need this.
        allowsToolTipsWhenApplicationIsInactive = true
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        contentView = FirstMouseHostingView(rootView: content)
    }

    override var canBecomeKey: Bool { acceptsKey }

    var fittingSize: CGSize { contentView?.fittingSize ?? .zero }

    func show(at frame: CGRect) {
        setFrame(frame, display: true)
        alphaValue = 1
        acceptsKey ? makeKeyAndOrderFront(nil) : orderFrontRegardless()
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
