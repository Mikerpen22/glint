import AppKit
import Carbon.HIToolbox
import GlintCore
import SwiftUI

/// A screenshot floating above every window.
public enum Pin {
    public static func show(_ screenshot: Screenshot) {
        present(screenshot, on: ScreenSpace.screen(containing: NSEvent.mouseLocation) ?? NSScreen.main)
    }

    private static var open: [PinController] = []

    @discardableResult
    static func present(_ screenshot: Screenshot, on screen: NSScreen?) -> PinController? {
        guard let screen else { return nil }
        let pin = PinController(screenshot: screenshot, screen: screen, cascade: open.count) { closed in
            open = open.filter { $0 !== closed }
        }
        open = open + [pin]
        pin.appear()
        return pin
    }
}

@Observable
final class PinModel {
    var isHovering = false
}

/// One pinned screenshot: its panel, zoom level and keyboard commands.
final class PinController {
    let model = PinModel()
    private let screenshot: Screenshot
    private let panel = PinPanel()
    private let onClose: (PinController) -> Void
    private var scale: CGFloat

    init(screenshot: Screenshot, screen: NSScreen, cascade: Int, onClose: @escaping (PinController) -> Void) {
        self.screenshot = screenshot
        self.onClose = onClose
        let base = screenshot.pointSize
        scale = PinGeometry.initialScale(for: base, on: screen.visibleFrame.size)
        let size = CGSize(width: base.width * scale, height: base.height * scale)
        let step = CGFloat(cascade % 8) * 24
        panel.setFrame(CGRect(
            x: screen.visibleFrame.midX - size.width / 2 + step, y: screen.visibleFrame.midY - size.height / 2 - step,
            width: size.width, height: size.height
        ), display: false)

        let view = PinView(
            model: model, image: screenshot.image,
            copy: { [weak self] in self?.copy() },
            close: { [weak self] in self?.close() },
            zoom: { [weak self] in self?.zoom(by: $0, around: $1) }
        )
        let host = PanelHostingView(rootView: view)
        host.onHover = { [weak model] hovering in
            withAnimation(Motion.standard) { model?.isHovering = hovering }
        }
        panel.contentView = host
        panel.onCopy = { [weak self] in self?.copy() }
        panel.onClose = { [weak self] in self?.close() }
    }

    /// For demos of the resting pin, wherever the real pointer happens to be.
    func ignorePointer() {
        (panel.contentView as? PanelHostingView<PinView>)?.onHover = nil
    }

    func appear() {
        let target = panel.frame
        if !Motion.reduceMotion {
            panel.setFrame(target.insetBy(dx: target.width * 0.04, dy: target.height * 0.04), display: true)
        }
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.animate(Motion.standard) {
            panel.animator().setFrame(target, display: true)
            panel.animator().alphaValue = 1
        } completion: { [panel] in
            panel.invalidateShadow()
        }
    }

    private func copy() {
        Exporter.copyToPasteboard(screenshot)
        Toast.show("Copied", symbol: "doc.on.doc")
    }

    private func close() {
        NSAnimationContext.animate(Motion.standard) {
            panel.animator().alphaValue = 0
        } completion: { [panel] in
            panel.orderOut(nil)
        }
        onClose(self)
    }

    /// Follows the fingers directly, so it is deliberately not animated.
    private func zoom(by factor: CGFloat, around anchor: CGPoint) {
        let base = screenshot.pointSize
        scale = PinGeometry.scale(scale, zoomedBy: factor, baseWidth: base.width)
        let size = CGSize(width: base.width * scale, height: base.height * scale)
        panel.setFrame(PinGeometry.frame(panel.frame, resizedTo: size, around: anchor), display: true)
        panel.invalidateShadow()
    }
}

/// Takes ⌘C and Escape once the pin has been clicked.
final class PinPanel: FloatingPanel {
    var onCopy: (() -> Void)?
    var onClose: (() -> Void)?

    init() {
        super.init(level: .floating, focus: .onClick, hasShadow: true, stationary: false, constrainsToScreen: false)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command,
              event.charactersIgnoringModifiers == "c"
        else { return super.performKeyEquivalent(with: event) }
        onCopy?()
        return true
    }

    /// A bare window never turns Escape into `cancelOperation`, so catch the key itself.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, Int(event.keyCode) == kVK_Escape {
            onClose?()
        } else {
            super.sendEvent(event)
        }
    }
}
