import AppKit
import GlintCore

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
    public init(actions: BubbleActions) {}

    public func show() {}

    public func hide() {}

    /// The recording start date while recording, nil otherwise.
    public func setRecording(since start: Date?) {}
}
