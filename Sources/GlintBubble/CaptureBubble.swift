import AppKit
import GlintCore
import SwiftUI

extension NSUserInterfaceItemIdentifier {
    /// Tells the bubble apart from Glint's other floating panels, which share its class.
    public static let captureBubble = NSUserInterfaceItemIdentifier("captureBubble")
}

public struct BubbleActions {
    public var perform: (HotkeyAction) -> Void
    public var captureWindow: (WindowTarget) -> Void
    public var stopRecording: () -> Void
    public var dismiss: () -> Void

    public init(
        perform: @escaping (HotkeyAction) -> Void,
        captureWindow: @escaping (WindowTarget) -> Void,
        stopRecording: @escaping () -> Void,
        dismiss: @escaping () -> Void
    ) {
        self.perform = perform
        self.captureWindow = captureWindow
        self.stopRecording = stopRecording
        self.dismiss = dismiss
    }
}

/// A floating chat-head style button: click for capture actions, drag onto a window to
/// capture it.
public final class CaptureBubble {
    private enum Interaction {
        case idle
        case pressed(Press)
        case pressedAction(HotkeyAction)
        case dragging(Drag)
    }

    private struct Press {
        let pointer: CGPoint
        let center: CGPoint
        let tracker: VelocityTracker
    }

    private struct Drag {
        /// From the pointer to the bubble's center, so the bubble never jumps under the cursor.
        let grabOffset: CGVector
        /// Front to back, read once when the drag began.
        let windows: [WindowTarget]
        /// Where the bubble goes back to after a window capture.
        let returnCenter: CGPoint
        let screen: NSScreen
        let tracker: VelocityTracker
    }

    private enum Hit: Equatable {
        case bubble
        case action(HotkeyAction)
    }

    private static let level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 2)

    let model = BubbleModel()
    private let actions: BubbleActions
    private let preferences: Preferences
    private let windowSource: () -> [WindowTarget]
    /// Unconstrained: AppKit would push the panel down from the top of the screen, drawing the
    /// bubble away from the point that takes its clicks.
    private let panel = FloatingPanel(level: CaptureBubble.level, focus: .never, constrainsToScreen: false)
    private let input = BubbleInputView()
    private let overlay = DropOverlay(level: NSWindow.Level(rawValue: CaptureBubble.level.rawValue - 1))
    private let escapeKey = EscapeKey()
    private lazy var mover: SpringMover = {
        let mover = SpringMover(at: center) { [weak self] in self?.place($0) }
        mover.onSettle = { [weak self] in self?.refreshPointer() }
        return mover
    }()

    private var center = CGPoint.zero
    /// Where the bubble rests between interactions, once it has been placed this session.
    private var restCenter: CGPoint?
    private var interaction = Interaction.idle
    private var monitors: [Any] = []
    private var outsideClickMonitors: [Any] = []
    private var screenObserver: NSObjectProtocol?
    /// Bumped by every show, hide and dismiss, so a stale completion never orders out a
    /// bubble that has since been shown again.
    private var visibility = 0

    public convenience init(actions: BubbleActions, preferences: Preferences) {
        self.init(actions: actions, preferences: preferences, windowSource: ScreenCapturer.windowTargets)
    }

    init(actions: BubbleActions, preferences: Preferences, windowSource: @escaping () -> [WindowTarget]) {
        self.actions = actions
        self.preferences = preferences
        self.windowSource = windowSource
        let size = BubbleMetrics.panelSize
        let hosting = NSHostingView(rootView: BubbleView(model: model))
        hosting.sizingOptions = []
        hosting.frame = CGRect(origin: .zero, size: size)
        hosting.autoresizingMask = [.width, .height]
        input.frame = hosting.frame
        input.addSubview(hosting)
        panel.contentView = input
        panel.setContentSize(size)
        panel.ignoresMouseEvents = true
        panel.isMovable = false
        panel.identifier = .captureBubble
        input.onMouse = { [weak self] phase, point, time in self?.handle(phase, at: point, time: time) }
    }

    public func show() {
        guard !model.isVisible else { return }
        visibility += 1
        let remembered = restCenter ?? preferences.bubbleCenter
        let screen = remembered.flatMap(ScreenSpace.screen(containing:)) ?? Self.primaryScreen
        let rest = BubbleLayout.dockedCenter(
            near: remembered ?? BubbleLayout.firstLaunchCenter(in: screen.visibleFrame),
            in: screen.visibleFrame
        )
        restCenter = rest
        mover.jump(to: rest)
        model.isDismissing = false
        panel.orderFrontRegardless()
        withAnimation(Motion.standard) { model.isVisible = true }
        startMonitoring()
    }

    public func hide() {
        guard model.isVisible else { return }
        cancelInteraction()
        stopMonitoring()
        visibility += 1
        let hiding = visibility
        withAnimation(Motion.standard) {
            model.isVisible = false
            model.isHovered = false
        } completion: { [weak self] in
            guard let self, visibility == hiding else { return }
            mover.stop()
            panel.orderOut(nil)
        }
    }

    /// Opens the fan of capture actions, as a click on the bubble does.
    public func expand() {
        guard model.isVisible, !model.isDismissing, model.recordingStart == nil, !model.isExpanded,
              case .idle = interaction
        else { return }
        if mover.isAnimating { mover.jump(to: mover.target) }
        model.fanOffsets = BubbleLayout.fanOffsets(
            count: HotkeyAction.primaryCaptures.count, around: center, in: Self.screen(for: center).visibleFrame
        )
        withAnimation(Motion.standard) { model.isExpanded = true }
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        let elsewhere = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
            MainActor.assumeIsolated { self?.collapse() }
        }
        // Clicks on Glint's other windows, such as a preview card, never reach the global monitor.
        let ownWindows = NSEvent.addLocalMonitorForEvents(matching: clicks) { [weak self] event in
            MainActor.assumeIsolated {
                if let self, event.window !== self.panel { self.collapse() }
            }
            return event
        }
        outsideClickMonitors = [elsewhere, ownWindows].compactMap { $0 }
        escapeKey.register { [weak self] in
            // Leave the Carbon handler before it is removed.
            Task { @MainActor in self?.collapse() }
        }
        refreshPointer()
    }

    /// The recording start date while recording, nil otherwise.
    public func setRecording(since start: Date?) {
        if start != nil { collapse() }
        withAnimation(Motion.standard) { model.recordingStart = start }
    }

    // MARK: - Pointer

    private func handle(_ phase: MousePhase, at point: CGPoint, time: TimeInterval) {
        switch (phase, interaction) {
        case (.down, .idle):
            switch hit(at: point) {
            case .bubble:
                // Grabbing the bubble mid-flight catches it where it is.
                mover.stop()
                interaction = .pressed(Press(pointer: point, center: center, tracker: VelocityTracker().adding(point, at: time)))
                withAnimation(Motion.standard) { model.isPressed = true }
            case let .action(action):
                interaction = .pressedAction(action)
            case nil:
                collapse()
            }
        case let (.dragged, .pressed(press)):
            let tracker = press.tracker.adding(point, at: time)
            if point.distance(to: press.pointer) >= BubbleMetrics.dragThreshold {
                beginDrag(from: press, tracker: tracker)
            } else {
                interaction = .pressed(Press(pointer: press.pointer, center: press.center, tracker: tracker))
            }
        case let (.dragged, .dragging(drag)):
            dragMoved(drag, to: point, at: time)
        case (.up, .pressed):
            interaction = .idle
            withAnimation(Motion.standard) { model.isPressed = false }
            click()
        case let (.up, .dragging(drag)):
            endDrag(drag, at: point, time: time)
        case let (.up, .pressedAction(action)):
            interaction = .idle
            guard hit(at: point) == .action(action) else { return }
            collapse()
            actions.perform(action)
        default:
            break
        }
    }

    private func click() {
        if model.recordingStart != nil {
            actions.stopRecording()
        } else if model.isExpanded {
            collapse()
        } else {
            expand()
        }
    }

    private func hit(at point: CGPoint) -> Hit? {
        if point.distance(to: center) <= BubbleMetrics.radius + 4 { return .bubble }
        guard model.isExpanded else { return nil }
        let reach = BubbleMetrics.fanItemDiameter / 2 + 4
        let action = zip(HotkeyAction.primaryCaptures, model.fanOffsets).first { _, offset in
            point.distance(to: center.offset(by: offset)) <= reach
        }
        return action.map { .action($0.0) }
    }

    /// Hover state, and click-through everywhere except the bubble and its fan, so the big
    /// transparent panel never steals a click from the window underneath.
    private func refreshPointer() {
        guard model.isVisible, !model.isDismissing, case .idle = interaction else { return }
        let hit = hit(at: NSEvent.mouseLocation)
        panel.ignoresMouseEvents = hit == nil
        let hovered = hit == .bubble
        let action: HotkeyAction? = if case let .action(action) = hit { action } else { nil }
        guard hovered != model.isHovered || action != model.hoveredAction else { return }
        withAnimation(Motion.standard) {
            model.isHovered = hovered
            model.hoveredAction = action
        }
    }

    private func collapse() {
        guard model.isExpanded else { return }
        outsideClickMonitors.forEach(NSEvent.removeMonitor)
        outsideClickMonitors = []
        escapeKey.unregister()
        if case .pressedAction = interaction { interaction = .idle }
        withAnimation(Motion.standard) {
            model.isExpanded = false
            model.hoveredAction = nil
        }
        refreshPointer()
    }

    // MARK: - Dragging

    private func beginDrag(from press: Press, tracker: VelocityTracker) {
        collapse()
        let recording = model.recordingStart != nil
        let screen = Self.screen(for: press.center)
        let drag = Drag(
            grabOffset: press.pointer.vector(to: press.center),
            windows: recording ? [] : windowSource(),
            returnCenter: restCenter ?? press.center,
            screen: screen,
            tracker: tracker
        )
        withAnimation(Motion.standard) {
            model.isPressed = false
            model.isHovered = false
            model.isDragging = true
        }
        overlay.begin(on: screen, allowsDismiss: !recording)
        dragMoved(drag, to: tracker.lastPoint ?? press.pointer, at: tracker.lastTime ?? 0)
    }

    private func dragMoved(_ drag: Drag, to point: CGPoint, at time: TimeInterval) {
        let target = point.offset(by: drag.grabOffset)
        let screen = ScreenSpace.screen(containing: target) ?? drag.screen
        overlay.move(to: screen)
        switch intent(at: target, on: screen, windows: drag.windows) {
        case .dismiss:
            mover.animate(to: BubbleLayout.dismissCenter(in: screen.visibleFrame), in: input)
            overlay.update(highlight: nil, dismissActive: true)
        case let .capture(window):
            follow(target)
            overlay.update(highlight: window, dismissActive: false)
        case .dock:
            follow(target)
            overlay.update(highlight: nil, dismissActive: false)
        }
        interaction = .dragging(Drag(
            grabOffset: drag.grabOffset, windows: drag.windows, returnCenter: drag.returnCenter,
            screen: screen, tracker: drag.tracker.adding(point, at: time)
        ))
    }

    /// Tracks the pointer exactly, unless the bubble is still springing back from the
    /// dismiss target, in which case it chases tightly until it has caught up.
    private func follow(_ target: CGPoint) {
        if mover.isAnimating, mover.state.position.distance(to: target) > 10 {
            mover.animate(to: target, response: 0.16, in: input)
        } else {
            mover.jump(to: target)
        }
    }

    private func endDrag(_ drag: Drag, at point: CGPoint, time: TimeInterval) {
        interaction = .idle
        let tracker = drag.tracker.adding(point, at: time)
        let target = point.offset(by: drag.grabOffset)
        let screen = ScreenSpace.screen(containing: target) ?? drag.screen
        let velocity = tracker.velocity
        withAnimation(Motion.standard) { model.isDragging = false }
        switch intent(at: target, on: screen, windows: drag.windows, velocity: velocity) {
        case .dismiss:
            overlay.end()
            dismiss()
        case let .capture(window):
            mover.animate(to: drag.returnCenter, velocity: velocity, in: input)
            overlay.flashAndEnd { [actions] in actions.captureWindow(window) }
        case let .dock(rest):
            restCenter = rest
            preferences.bubbleCenter = rest
            mover.animate(to: rest, velocity: velocity, in: input)
            overlay.end()
        }
    }

    private func intent(at point: CGPoint, on screen: NSScreen, windows: [WindowTarget], velocity: CGVector = .zero) -> BubbleRelease {
        let recording = model.recordingStart != nil
        return BubbleLayout.release(
            at: point, velocity: velocity, in: screen.visibleFrame, windows: windows,
            allowsCapture: !recording, allowsDismiss: !recording
        )
    }

    private func dismiss() {
        stopMonitoring()
        visibility += 1
        let dismissing = visibility
        withAnimation(Motion.standard) { model.isDismissing = true } completion: { [weak self] in
            guard let self, visibility == dismissing else { return }
            model.isVisible = false
            mover.stop()
            panel.orderOut(nil)
            actions.dismiss()
        }
    }

    private func cancelInteraction() {
        collapse()
        if case .dragging = interaction { overlay.end() }
        interaction = .idle
        model.isPressed = false
        model.isDragging = false
        if let restCenter { mover.jump(to: restCenter) }
    }

    // MARK: - Placement

    private func place(_ point: CGPoint) {
        center = point
        let screen = Self.screen(for: point)
        let scale = screen.backingScaleFactor
        let size = BubbleMetrics.panelSize
        panel.setFrameOrigin(CGPoint(
            x: ((point.x - size.width / 2) * scale).rounded() / scale,
            y: ((point.y - size.height / 2) * scale).rounded() / scale
        ))
        let inward = BubbleLayout.side(of: point, in: screen.visibleFrame).opposite
        if inward != model.inward {
            withAnimation(Motion.standard) { model.inward = inward }
        }
    }

    private func startMonitoring() {
        guard monitors.isEmpty else { return }
        let global = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshPointer() }
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { [weak self] event in
            MainActor.assumeIsolated { self?.refreshPointer() }
            return event
        }
        monitors = [global, local].compactMap { $0 }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.screensChanged() }
        }
        refreshPointer()
    }

    private func stopMonitoring() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        screenObserver.map(NotificationCenter.default.removeObserver)
        screenObserver = nil
        panel.ignoresMouseEvents = true
    }

    /// A display was added, removed or rearranged: dock again on whatever screen is left.
    private func screensChanged() {
        guard model.isVisible, case .idle = interaction, let remembered = restCenter else { return }
        collapse()
        let screen = ScreenSpace.screen(containing: remembered) ?? Self.primaryScreen
        let rest = BubbleLayout.dockedCenter(near: remembered, in: screen.visibleFrame)
        restCenter = rest
        mover.animate(to: rest, in: input)
    }

    /// The display with the menu bar.
    private static var primaryScreen: NSScreen { NSScreen.screens.first ?? NSScreen.main ?? NSScreen() }

    private static func screen(for point: CGPoint) -> NSScreen {
        ScreenSpace.screen(containing: point) ?? primaryScreen
    }

    // MARK: - Demo hooks

    /// Puts the bubble mid-drag at `point` without any real mouse events.
    func simulateDrag(to point: CGPoint) {
        guard model.isVisible, case .idle = interaction else { return }
        let press = Press(pointer: center, center: center, tracker: VelocityTracker())
        beginDrag(from: press, tracker: VelocityTracker().adding(point, at: 0))
    }

    func simulateHover(_ action: HotkeyAction) {
        withAnimation(Motion.standard) { model.hoveredAction = action }
    }

    /// Feeds the pointer handling a scripted press, drag or release. Posted events can't stand
    /// in, because the bubble follows the real cursor's location.
    func simulatePointer(_ phase: MousePhase, at point: CGPoint) {
        handle(phase, at: point, time: ProcessInfo.processInfo.systemUptime)
    }

    /// Where the bubble sits, and each action of its fan once it is open.
    var demoTargets: (bubble: CGPoint, actions: [(HotkeyAction, CGPoint)]) {
        (center, zip(HotkeyAction.primaryCaptures, model.fanOffsets).map { ($0, center.offset(by: $1)) })
    }
}
