import AppKit
import AVFoundation
import ScreenCaptureKit

nonisolated enum RecordingEvent: Sendable {
    /// The first frame reached the file.
    case started
    /// The file is complete and safe to read.
    case finished
    case failed(any Error)
}

enum RecordingError: LocalizedError {
    case displayUnavailable
    case interrupted
    case empty

    var errorDescription: String? {
        switch self {
        case .displayUnavailable: "That display is no longer available to record."
        case .interrupted: "The recording stopped unexpectedly and couldn't be saved."
        case .empty: "The recording came out empty."
        }
    }
}

/// Records one area of one display straight to an H.264 MP4 with `SCRecordingOutput`. It
/// knows nothing about UI: progress arrives through `onEvent`, from any thread.
final class RecordingEngine {
    let fileURL: URL
    private let stream: SCStream
    private let output: SCRecordingOutput
    private let observer: Observer

    init(settings: RecordingSettings, fileURL: URL, onEvent: @escaping @Sendable (RecordingEvent) -> Void) async throws {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == settings.displayID }) else {
            throw RecordingError.displayUnavailable
        }
        let ownApp = content.applications.first { $0.processID == ProcessInfo.processInfo.processIdentifier }
        let filter = ownApp.map { SCContentFilter(display: display, excludingApplications: [$0], exceptingWindows: []) }
            ?? SCContentFilter(display: display, excludingWindows: [])

        let config = SCStreamConfiguration()
        config.sourceRect = settings.sourceRect
        config.width = settings.pixelWidth
        config.height = settings.pixelHeight
        config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(settings.frameRate))
        config.captureResolution = .best
        config.showsCursor = settings.showsCursor
        config.showMouseClicks = settings.showsClicks
        config.capturesAudio = settings.capturesSystemAudio
        config.excludesCurrentProcessAudio = true
        config.captureMicrophone = settings.capturesMicrophone

        let recordingConfig = SCRecordingOutputConfiguration()
        recordingConfig.outputURL = fileURL
        recordingConfig.videoCodecType = .h264
        recordingConfig.outputFileType = .mp4

        self.fileURL = fileURL
        observer = Observer(onEvent: onEvent)
        stream = SCStream(filter: filter, configuration: config, delegate: observer)
        output = SCRecordingOutput(configuration: recordingConfig, delegate: observer)
        try stream.addRecordingOutput(output)
    }

    func start() async throws {
        try await stream.startCapture()
    }

    /// Ends capture. The file is complete once `.finished` arrives.
    func stop() async throws {
        try await stream.stopCapture()
    }

    private nonisolated final class Observer: NSObject, SCStreamDelegate, SCRecordingOutputDelegate, Sendable {
        let onEvent: @Sendable (RecordingEvent) -> Void

        init(onEvent: @escaping @Sendable (RecordingEvent) -> Void) {
            self.onEvent = onEvent
        }

        func stream(_ stream: SCStream, didStopWithError error: any Error) {
            onEvent(.failed(error))
        }

        func recordingOutputDidStartRecording(_ recordingOutput: SCRecordingOutput) {
            onEvent(.started)
        }

        func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: any Error) {
            onEvent(.failed(error))
        }

        func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
            onEvent(.finished)
        }
    }
}
