import AppKit
import GlintCore

public enum Recorder {
    private static var session: RecordingSession?

    /// Runs one recording of `area`: a start bar, a short countdown, then capture until
    /// `stop()`. Returns nil when the user cancels before it starts. `onStateChange` gets the
    /// start date when frames begin and nil when recording ends, once each, whichever path
    /// (stop, failure, cancel) ends the session.
    public static func record(
        area: CGRect, on display: FrozenDisplay, preferences: Preferences, onStateChange: (Date?) -> Void
    ) async throws -> Recording? {
        guard session == nil else { return nil }
        let current = RecordingSession(area: area, display: display, preferences: preferences)
        session = current
        var recording = false
        func report(_ start: Date?) {
            guard recording != (start != nil) else { return }
            recording = start != nil
            onStateChange(start)
        }
        defer {
            session = nil
            report(nil)
        }
        return try await current.run(onStart: { report($0) }, onStop: { report(nil) })
    }

    /// Stops a recording in progress, or cancels one that hasn't started yet.
    public static func stop() {
        session?.request(.stop)
    }

    public static func exportGIF(_ recording: Recording) async throws -> URL {
        if recording.fileURL.pathExtension.lowercased() == "gif" { return recording.fileURL }
        return try await GIFExporter.export(recording.fileURL)
    }
}
