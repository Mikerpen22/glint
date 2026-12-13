#if DEBUG
import AppKit
import GlintCore
import ScreenCaptureKit

/// `--demo <surface> --record <movie> <seconds>` films a scripted demo for the README until it
/// calls `DemoTake.finish()`, and fails if that takes longer than `<seconds>`. The filter takes
/// only Glint's own windows on the main display, without the real cursor, so the movie holds
/// only what the demo draws. The scripted tours draw only `DemoScene`.
struct DemoRecording {
    let movie: URL
    let timeout: Double

    static func requested(in arguments: [String]) -> DemoRecording? {
        guard let flag = arguments.firstIndex(of: "--record"), arguments.indices.contains(flag + 2),
              let seconds = Double(arguments[flag + 2]) else { return nil }
        return DemoRecording(movie: URL(filePath: arguments[flag + 1]), timeout: seconds)
    }

    /// Records, then quits: exit status 0 once the movie is complete, 1 if it couldn't be made.
    func start() {
        Task {
            do {
                try await record()
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("recording failed: \(error)\n".utf8))
                exit(1)
            }
        }
    }

    private func record() async throws {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let pid = ProcessInfo.processInfo.processIdentifier
        guard let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() }),
              let glint = content.applications.first(where: { $0.processID == pid })
        else { throw Failed(reason: "Glint has no window on the main display to record") }
        let filter = SCContentFilter(display: display, including: [glint], exceptingWindows: [])

        let config = SCStreamConfiguration()
        config.width = Int(filter.contentRect.width * CGFloat(filter.pointPixelScale))
        config.height = Int(filter.contentRect.height * CGFloat(filter.pointPixelScale))
        config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        config.captureResolution = .best
        config.showsCursor = false

        let output = SCRecordingOutputConfiguration()
        output.outputURL = movie
        output.videoCodecType = .h264
        output.outputFileType = .mp4
        try? FileManager.default.removeItem(at: movie)

        let (events, observer) = Observer.make()
        defer { withExtendedLifetime(observer) {} }
        let stream = SCStream(filter: filter, configuration: config, delegate: observer)
        try stream.addRecordingOutput(SCRecordingOutput(configuration: output, delegate: observer))
        try await stream.startCapture()
        let deadline = ContinuousClock.now + .seconds(timeout)
        while !DemoTake.isFinished {
            guard ContinuousClock.now < deadline else { throw Failed(reason: "the demo didn't finish within \(timeout) s") }
            try await Task.sleep(for: .milliseconds(100))
        }
        // Holds the result on screen before the GIF loops back to the start.
        try await Task.sleep(for: .seconds(1.2))
        try await stream.stopCapture()
        for await event in events {
            if case let .failure(error) = event { throw error }
            return
        }
    }

    /// Delegate callbacks arrive on ScreenCaptureKit's queues. The first finish or failure ends the stream.
    private nonisolated final class Observer: NSObject, SCStreamDelegate, SCRecordingOutputDelegate, Sendable {
        let finished: AsyncStream<Result<Void, any Error>>.Continuation

        private init(finished: AsyncStream<Result<Void, any Error>>.Continuation) {
            self.finished = finished
        }

        static func make() -> (AsyncStream<Result<Void, any Error>>, Observer) {
            let (stream, continuation) = AsyncStream.makeStream(of: Result<Void, any Error>.self)
            return (stream, Observer(finished: continuation))
        }

        func stream(_ stream: SCStream, didStopWithError error: any Error) {
            finished.yield(.failure(error))
        }

        func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: any Error) {
            finished.yield(.failure(error))
        }

        func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
            finished.yield(.success(()))
        }
    }
}
#endif
