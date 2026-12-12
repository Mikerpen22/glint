import AppKit
import Carbon.HIToolbox
import GlintCore

/// One trip through pre-roll, countdown, capture and save. Every input (buttons, keys, the
/// countdown timer, `Recorder.stop()`, the engine's callbacks) becomes a `Signal` on one
/// stream, so the whole flow reads top to bottom in `run`.
final class RecordingSession {
    enum Signal: Sendable {
        case start
        case skip
        case cancel
        case stop
        case tick
        case engine(RecordingEvent)
    }

    static let countdownStep = Duration.milliseconds(800)

    private let area: CGRect
    private let display: FrozenDisplay
    private let preferences: Preferences
    private let signals: AsyncStream<Signal>
    private let send: AsyncStream<Signal>.Continuation

    private let outline = AreaOutline()
    private let bar: ControlBar
    private let countdown: Countdown
    private let statusItem: RecordingStatusItem
    private var keyMonitor: Any?

    init(area: CGRect, display: FrozenDisplay, preferences: Preferences) {
        self.area = area
        self.display = display
        self.preferences = preferences
        let (signals, send) = AsyncStream.makeStream(of: Signal.self)
        self.signals = signals
        self.send = send
        bar = ControlBar(preferences: preferences, onRecord: { send.yield(.start) }, onCancel: { send.yield(.cancel) })
        countdown = Countdown { send.yield(.skip) }
        statusItem = RecordingStatusItem { send.yield(.stop) }
    }

    func request(_ signal: Signal) {
        send.yield(signal)
    }

    /// Returns nil when the user cancels before capture starts.
    func run(onStart: (Date) -> Void, onStop: () -> Void = {}) async throws -> Recording? {
        var inbox = signals.makeAsyncIterator()
        defer { tearDown() }

        outline.show(around: area)
        bar.show(below: area)
        listenForKeys()
        guard case .start? = await next(&inbox, among: [.start, .cancel, .stop]) else { return nil }

        // Preparing the stream overlaps the countdown, so frames begin the moment it ends.
        let temporary = RecordingFile.temporaryURL()
        let engineSetup = Task { [area, display, preferences, send] in
            let settings = RecordingSettings(
                area: area, display: display, preferences: preferences,
                microphoneAllowed: preferences.recordMicrophone ? await RecordingFile.microphoneAllowed() : false
            )
            return try await RecordingEngine(settings: settings, fileURL: temporary) { send.yield(.engine($0)) }
        }
        guard await runCountdown(&inbox) else {
            engineSetup.cancel()
            return nil
        }
        stopListeningForKeys()

        let engine = try await engineSetup.value
        try await engine.start()
        switch await nextEngineEvent(&inbox, orStop: true) {
        case .started: break
        case let .failed(error)?: throw error
        case .finished, nil:
            try? await engine.stop()
            try? FileManager.default.removeItem(at: temporary)
            return nil
        }

        let startDate = Date.now
        if preferences.playSounds { Sound.recordingStarted.play() }
        outline.setRecording(true)
        statusItem.show(since: startDate)
        onStart(startDate)

        if case let .failed(error)? = await nextEngineEvent(&inbox, orStop: true) {
            try? await engine.stop()
            try? FileManager.default.removeItem(at: temporary)
            throw Self.interruption(error)
        }
        tearDown()
        onStop()
        if preferences.playSounds { Sound.recordingStopped.play() }
        try await engine.stop()
        if case let .failed(error)? = await nextEngineEvent(&inbox, orStop: false) {
            try? FileManager.default.removeItem(at: temporary)
            throw Self.interruption(error)
        }

        let recording = try await RecordingFile.finish(temporary, startedAt: startDate, in: RecordingFile.folder(for: preferences))
        guard preferences.recordingFormat == .gif else { return recording }
        let gif = try await GIFExporter.export(recording.fileURL)
        try? FileManager.default.removeItem(at: recording.fileURL)
        return Recording(
            fileURL: gif, duration: recording.duration, pixelSize: GIFExporter.frameSize(for: recording.pixelSize),
            poster: recording.poster, createdAt: startDate, id: recording.id
        )
    }

    /// True when it ran out or was skipped, false when cancelled.
    private func runCountdown(_ inbox: inout AsyncStream<Signal>.Iterator) async -> Bool {
        bar.hide()
        var remaining = 3
        countdown.show(remaining, centeredOn: area)
        let ticker = Task { [send] in
            while (try? await Task.sleep(for: Self.countdownStep)) != nil { send.yield(.tick) }
        }
        defer {
            ticker.cancel()
            countdown.hide()
        }
        while let signal = await next(&inbox, among: [.tick, .start, .skip, .cancel, .stop]) {
            switch signal {
            case .tick where remaining > 1:
                remaining -= 1
                countdown.set(remaining)
            case .cancel, .stop: return false
            default: return true
            }
        }
        return false
    }

    /// Waits for the next signal of one of `kinds`; engine events are not among them.
    private func next(_ inbox: inout AsyncStream<Signal>.Iterator, among kinds: [Signal]) async -> Signal? {
        while let signal = await inbox.next(isolation: #isolation) {
            if kinds.contains(where: { $0.sameKind(as: signal) }) { return signal }
        }
        return nil
    }

    /// The next engine event, or nil when the user asks to stop first (if `orStop`).
    private func nextEngineEvent(_ inbox: inout AsyncStream<Signal>.Iterator, orStop: Bool) async -> RecordingEvent? {
        while let signal = await inbox.next(isolation: #isolation) {
            switch signal {
            case let .engine(event): return event
            case .stop where orStop, .cancel where orStop: return nil
            default: continue
            }
        }
        return nil
    }

    private static func interruption(_ error: any Error) -> any Error {
        error is RecordingError ? error : RecordingError.interrupted
    }

    private func listenForKeys() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [send] event in
            switch Int(event.keyCode) {
            case kVK_Escape: send.yield(.cancel)
            case kVK_Return, kVK_ANSI_KeypadEnter: send.yield(.start)
            default: return event
            }
            return nil
        }
    }

    private func stopListeningForKeys() {
        keyMonitor.map(NSEvent.removeMonitor)
        keyMonitor = nil
    }

    private func tearDown() {
        stopListeningForKeys()
        outline.hide()
        bar.hide()
        countdown.hide()
        statusItem.hide()
    }
}

private extension RecordingSession.Signal {
    func sameKind(as other: Self) -> Bool {
        switch (self, other) {
        case (.start, .start), (.skip, .skip), (.cancel, .cancel), (.stop, .stop), (.tick, .tick), (.engine, .engine): true
        default: false
        }
    }
}
