import AppKit
import GlintCore

public enum Recorder {
    public private(set) static var isRecording = false

    /// Called with the start date when frames begin and with nil when recording ends.
    public static var onStateChange: ((Date?) -> Void)?

    private static var session: RecordingSession?

    /// Runs one recording of `area`: a start bar, a short countdown, then capture until
    /// `stop()`. Returns nil when the user cancels before it starts.
    public static func record(area: CGRect, on display: FrozenDisplay, preferences: Preferences) async throws -> Recording? {
        guard session == nil else { return nil }
        let current = RecordingSession(area: area, display: display, preferences: preferences)
        session = current
        defer {
            session = nil
            setRecording(since: nil)
        }
        return try await current.run(onStart: { setRecording(since: $0) }, onStop: { setRecording(since: nil) })
    }

    /// Stops a recording in progress, or cancels one that hasn't started yet.
    public static func stop() {
        session?.request(.stop)
    }

    public static func exportGIF(_ recording: Recording) async throws -> URL {
        if recording.fileURL.pathExtension.lowercased() == "gif" { return recording.fileURL }
        return try await GIFExporter.export(recording.fileURL)
    }

    /// Reports each change once, whichever path (stop, failure, cancel) ends the session.
    private static func setRecording(since start: Date?) {
        guard isRecording != (start != nil) else { return }
        isRecording = start != nil
        onStateChange?(start)
    }
}
