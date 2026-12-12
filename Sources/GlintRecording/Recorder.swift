import AppKit
import GlintCore

public enum Recorder {
    public private(set) static var isRecording = false

    /// Called with the start date when frames begin and with nil when recording ends.
    public static var onStateChange: ((Date?) -> Void)?

    /// Runs one recording of `area`: a start bar, a short countdown, then capture until
    /// `stop()`. Returns nil when the user cancels before it starts.
    public static func record(area: CGRect, on display: FrozenDisplay, preferences: Preferences) async throws -> Recording? {
        nil
    }

    public static func stop() {}

    public static func exportGIF(_ recording: Recording) async throws -> URL {
        throw CocoaError(.featureUnsupported)
    }
}
