import AppKit
import GlintCore

/// One run of the overlay: a panel per display, one shared `OverlayModel`, and the
/// continuation that hands back the result. The first result or cancel ends it, exactly once.
final class OverlaySession: OverlayInput {
    /// Keeps the running session alive while its panels are up.
    private static var active: OverlaySession?

    private var model: OverlayModel
    private let displays: [FrozenDisplay]
    private var continuation: CheckedContinuation<Selection?, Never>?
    private var panels: [OverlayPanel] = []
    private var views: [OverlayView] = []
    private let previousApp = NSWorkspace.shared.frontmostApplication
    /// False only for demos that pin the pointer so their screenshots are repeatable.
    private let followsPointer: Bool

    static func run(
        mode: SelectionMode, displays: [FrozenDisplay], windows: [WindowTarget], initialArea: CGRect?, pointer: CGPoint,
        followsPointer: Bool = true
    ) async -> Selection? {
        guard !displays.isEmpty else { return nil }
        active?.finish(.cancel)
        let model = OverlayModel(
            mode: mode, displays: displays.map(\.frame), windows: windows, initialArea: initialArea, pointer: pointer
        )
        return await withCheckedContinuation { continuation in
            let session = OverlaySession(
                model: model, displays: displays, followsPointer: followsPointer, continuation: continuation
            )
            active = session
            session.open()
        }
    }

    private init(
        model: OverlayModel, displays: [FrozenDisplay], followsPointer: Bool, continuation: CheckedContinuation<Selection?, Never>
    ) {
        self.model = model
        self.displays = displays
        self.followsPointer = followsPointer
        self.continuation = continuation
    }

    private func open() {
        for (index, display) in displays.enumerated() {
            let panel = OverlayPanel(frame: display.frame)
            let view = OverlayView(display: display, index: index, input: self)
            panel.contentView = view
            panel.initialFirstResponder = view
            panel.makeFirstResponder(view)
            view.render(model, animated: false)
            view.fadeIn()
            panel.orderFrontRegardless()
            panels.append(panel)
            views.append(view)
        }
        NSApp.activate()
        let keyIndex = OverlayModel.displayIndex(at: model.pointer, in: model.displays) ?? 0
        panels[keyIndex].makeKey()
        updateCursor()
    }

    // MARK: OverlayInput

    func pointerMoved(to point: CGPoint) {
        guard followsPointer else { return }
        let hovered = model.hoveredWindow
        model.move(to: point)
        render(animated: model.hoveredWindow != hovered)
    }

    func pressed(at point: CGPoint, clickCount: Int) {
        if let outcome = model.press(at: point, clickCount: clickCount) { return finish(outcome) }
        render(animated: false)
    }

    func dragged(to point: CGPoint) {
        model.drag(to: point)
        render(animated: false)
    }

    func released(at point: CGPoint) {
        if let outcome = model.release(at: point) { return finish(outcome) }
        render(animated: false)
    }

    func modifiersChanged(_ flags: NSEvent.ModifierFlags) {
        model.setModifiers(square: flags.contains(.shift), fromCenter: flags.contains(.option))
        render(animated: false)
    }

    func spaceChanged(down: Bool) {
        let picked = model.picksWindows
        model.space(down: down)
        render(animated: model.picksWindows != picked)
    }

    func confirm() {
        if let outcome = model.confirm() { finish(outcome) }
    }

    func cancel() {
        finish(.cancel)
    }

    func updateCursor() {
        switch model.cursor {
        case .crosshair: NSCursor.crosshair.set()
        case .arrow: NSCursor.arrow.set()
        case .openHand: NSCursor.openHand.set()
        case .closedHand: NSCursor.closedHand.set()
        case let .resize(handle): NSCursor.frameResize(position: Self.position(of: handle), directions: .all).set()
        }
    }

    // MARK: Ending

    private func render(animated: Bool) {
        for view in views {
            view.render(model, animated: animated)
        }
        updateCursor()
    }

    /// Hands back the result first, then fades the panels out. The caller never waits on
    /// the animation.
    private func finish(_ outcome: OverlayModel.Outcome) {
        guard let continuation else { return }
        self.continuation = nil
        let selection: Selection? = switch outcome {
        case let .area(rect, index): .area(rect, display: displays[index])
        case let .window(target): .window(target)
        case .cancel: nil
        }
        continuation.resume(returning: selection)
        if let previousApp, previousApp != NSRunningApplication.current {
            previousApp.activate()
        }
        let panels = panels
        for panel in panels {
            panel.ignoresMouseEvents = true
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.1
            for panel in panels {
                panel.animator().alphaValue = 0
            }
        } completionHandler: {
            MainActor.assumeIsolated {
                for panel in panels {
                    panel.orderOut(nil)
                }
                if Self.active === self { Self.active = nil }
            }
        }
    }

    private static func position(of handle: Handle) -> NSCursor.FrameResizePosition {
        switch (handle.x, handle.y) {
        case (.min, .max): .topLeft
        case (nil, .max): .top
        case (.max, .max): .topRight
        case (.max, nil): .right
        case (.max, .min): .bottomRight
        case (nil, .min): .bottom
        case (.min, .min): .bottomLeft
        default: .left
        }
    }
}
