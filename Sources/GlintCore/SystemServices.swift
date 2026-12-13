import AppKit
import Vision

public enum ScreenRecordingPermission {
    public static var isGranted: Bool { CGPreflightScreenCaptureAccess() }

    /// Shows the system prompt the first time; afterwards macOS only answers from its records.
    @discardableResult
    public static func request() -> Bool { CGRequestScreenCaptureAccess() }

    public static func openSystemSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") else { return }
        NSWorkspace.shared.open(url)
    }
}

public enum Sound {
    case shutter
    case recordingStarted
    case recordingStopped

    public func play() {
        Self.cache[self]?.stop()
        Self.cache[self]?.play()
    }

    private static let folder = "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/"
    private static let cache: [Sound: NSSound] = [
        .shutter: "Screen Capture.aif",
        .recordingStarted: "begin_record.caf",
        .recordingStopped: "end_record.caf",
    ].compactMapValues { NSSound(contentsOfFile: folder + $0, byReference: true) }
}

public enum TextRecognizer {
    /// Recognized lines in reading order, joined with newlines.
    public static func text(in image: CGImage) async throws -> String {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        // The default recognizes only en-US, so Chinese or Japanese text comes back empty.
        request.automaticallyDetectsLanguage = true
        let observations = try await request.perform(on: image)
        return observations.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}
