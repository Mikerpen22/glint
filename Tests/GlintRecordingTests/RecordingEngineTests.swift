import AppKit
import GlintCore
import ImageIO
import Testing
@testable import GlintRecording

/// Records a real 2 s clip of a small region of the main display. Needs Screen Recording
/// permission, which `swift test` borrows from the terminal; skipped without it.
@Suite(.enabled(if: CGPreflightScreenCaptureAccess()))
struct RecordingEngineTests {
    @Test func recordsAnMP4AndExportsAGIF() async throws {
        let screen = try #require(NSScreen.screens.first)
        let displayID = try #require(ScreenSpace.displayID(of: screen))
        let area = CGRect(x: screen.frame.midX - 160, y: screen.frame.midY - 90, width: 320, height: 180)
        let settings = RecordingSettings(
            area: area, displayFrame: screen.frame, displayID: displayID, scale: screen.backingScaleFactor, frameRate: 30
        )
        let folder = FileManager.default.temporaryDirectory.appending(path: "GlintRecordingTests-\(UUID().uuidString)")
        let temporary = RecordingFile.temporaryURL()
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: temporary)
        }

        let (events, sink) = AsyncStream.makeStream(of: RecordingEvent.self)
        var iterator = events.makeAsyncIterator()
        let engine = try await RecordingEngine(settings: settings, fileURL: temporary) { sink.yield($0) }
        try await engine.start()
        #expect(try await next(&iterator) == "started")
        try await Task.sleep(for: .seconds(2))
        try await engine.stop()
        #expect(try await next(&iterator) == "finished")

        let recording = try await RecordingFile.finish(temporary, startedAt: .now, in: folder)
        #expect(recording.fileURL.pathExtension == "mp4")
        // CI's virtual Macs start and stop capture slowly (once 0.61 s off). A second of slack
        // still catches an empty file or a broken timescale.
        #expect(abs(recording.duration - 2) < 1)
        #expect(recording.pixelSize == CGSize(width: settings.pixelWidth, height: settings.pixelHeight))
        #expect(recording.poster != nil)

        let gif = try await GIFExporter.export(recording.fileURL)
        #expect(gif.deletingPathExtension().lastPathComponent == recording.fileURL.deletingPathExtension().lastPathComponent)
        let source = try #require(CGImageSourceCreateWithURL(gif as CFURL, nil))
        #expect(CGImageSourceGetCount(source) >= 20)
    }

    /// The next event's name; a failure event throws its error.
    private func next(_ iterator: inout AsyncStream<RecordingEvent>.Iterator) async throws -> String? {
        switch await iterator.next(isolation: #isolation) {
        case .started: "started"
        case .finished: "finished"
        case let .failed(error): throw error
        case nil: nil
        }
    }
}

/// Drives a whole session (pre-roll, skipped countdown, capture, stop) the way the buttons
/// and the hotkey would, and checks it returns a saved recording with its UI gone.
@Suite(.enabled(if: CGPreflightScreenCaptureAccess()))
struct RecordingSessionTests {
    @Test func startSkipStopProducesARecording() async throws {
        let preferences = scratchPreferences()

        let screen = try #require(NSScreen.screens.first)
        let displayID = try #require(ScreenSpace.displayID(of: screen))
        let display = FrozenDisplay(id: displayID, frame: screen.frame, image: DemoScene.make(on: screen).display.image)
        let area = CGRect(x: screen.frame.midX - 120, y: screen.frame.midY - 80, width: 240, height: 160)
        let session = RecordingSession(area: area, display: display, preferences: preferences)

        let (starts, onStart) = AsyncStream.makeStream(of: Date.self)
        let run = Task {
            defer { onStart.finish() }
            return try await session.run { onStart.yield($0) }
        }
        session.request(.start)
        session.request(.skip)
        // A stop before the first frame is a cancel by design, and a cold runner can take
        // seconds to start capturing, so stop only once the session reports it started.
        var startIterator = starts.makeAsyncIterator()
        let started = await startIterator.next(isolation: #isolation)
        try #require(started != nil, "the session never started capturing")
        try await Task.sleep(for: .seconds(1))
        session.request(.stop)
        let recording = try #require(try await run.value)
        defer { try? FileManager.default.removeItem(at: recording.fileURL) }

        #expect(recording.fileURL.path().hasPrefix(RecordingFile.folder(for: preferences).path()))
        #expect(recording.duration > 0.5)
        #expect(recording.pixelSize == CGSize(width: 240 * screen.backingScaleFactor, height: 160 * screen.backingScaleFactor))
    }

    @Test func cancelBeforeStartReturnsNil() async throws {
        let preferences = scratchPreferences()
        let scene = DemoScene.make()
        let session = RecordingSession(area: scene.windows[0].frame, display: scene.display, preferences: preferences)
        let run = Task { try await session.run { _ in } }
        session.request(.cancel)
        #expect(try await run.value == nil)
    }

    /// Settings that keep files out of the save folder and stay silent. One fixed suite, so
    /// runs reuse a single scratch domain instead of leaving one behind each time.
    private func scratchPreferences() -> Preferences {
        let preferences = Preferences.scratch(suite: "GlintRecordingTests")
        preferences.saveToDisk = false
        preferences.playSounds = false
        return preferences
    }
}
