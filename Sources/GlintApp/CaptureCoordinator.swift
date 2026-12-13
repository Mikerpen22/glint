import AppKit
import GlintBubble
import GlintCore
import GlintEditor
import GlintOverlay
import GlintRecording
import GlintShell
import Observation

/// Turns triggers (hotkeys, the menu, the bubble) into captures and hands the results to the
/// output surfaces. It owns the one rule every trigger shares: a single capture at a time.
final class CaptureCoordinator {
    private enum Phase {
        case idle
        case selecting
        case recording
    }

    let preferences: Preferences
    private var phase = Phase.idle
    /// The last area screenshot's rect, offered again by Capture Previous Area.
    private var previousArea: CGRect?
    private var statusMenu: StatusMenu?
    private var exportingGIFs: Set<Recording.ID> = []
    /// Set when the app is quitting mid-recording; runs once the recording has been delivered.
    private var afterRecording: (() -> Void)?

    private(set) lazy var quickAccess = QuickAccess(
        preferences: preferences,
        actions: QuickAccessActions(
            annotate: { [weak self] in self?.annotate($0) },
            exportGIF: { [weak self] in self?.exportGIF($0) }
        )
    )

    private(set) lazy var bubble = CaptureBubble(actions: BubbleActions(
        perform: { [weak self] in self?.perform($0) },
        captureWindow: { [weak self] in self?.captureDropped(on: $0) },
        stopRecording: { Recorder.stop() },
        dismiss: { [weak self] in self?.preferences.showCaptureBubble = false }
    ), preferences: preferences)

    init(preferences: Preferences) {
        self.preferences = preferences
    }

    var isRecording: Bool { phase == .recording }

    func start() {
        HotkeyCenter.shared.onTrigger = { [weak self] in self?.perform($0) }
        statusMenu = StatusMenu(coordinator: self)
        observePreferences()
        if !preferences.hasCompletedOnboarding {
            Onboarding.show(preferences: preferences)
        } else if !ScreenRecordingPermission.isGranted {
            PermissionWindow.show()
        }
    }

    func perform(_ action: HotkeyAction) {
        if action == .recordScreen, phase == .recording {
            Recorder.stop()
            return
        }
        begin { try await self.run(action) }
    }

    /// The gate every trigger goes through: one capture at a time, and only with permission.
    private func begin(_ capture: @escaping @MainActor () async throws -> Void) {
        guard phase == .idle else { return }
        guard ScreenRecordingPermission.isGranted else {
            return preferences.hasCompletedOnboarding ? PermissionWindow.show() : Onboarding.show(preferences: preferences)
        }
        // Claimed before the Task starts, so a second trigger in the same run loop turn can't
        // open a second overlay.
        phase = .selecting
        Task {
            defer { phase = .idle }
            do {
                try await capture()
            } catch {
                Toast.show(error.localizedDescription, symbol: "exclamationmark.triangle")
            }
        }
    }

    /// Stops the recording and calls `finish` once it has been saved and delivered.
    func stopRecording(then finish: @escaping () -> Void) {
        afterRecording = finish
        Recorder.stop()
    }

    func showSettings() {
        SettingsWindow.show(preferences: preferences)
    }

    func showOnboarding() {
        Onboarding.show(preferences: preferences)
    }

    func deliver(_ screenshot: Screenshot) async {
        if preferences.playSounds { Sound.shutter.play() }
        var shot = screenshot
        if preferences.saveToDisk {
            do {
                shot = try await Exporter.save(screenshot, in: preferences.saveFolder, format: preferences.imageFormat)
            } catch {
                Toast.show("Couldn't save to \(preferences.saveFolder.lastPathComponent)", symbol: "exclamationmark.triangle")
            }
        }
        if preferences.copyToClipboard { Exporter.copyToPasteboard(shot) }
        if preferences.showQuickAccess { quickAccess.show(.screenshot(shot)) }
        Onboarding.captureFinished()
    }

    private func run(_ action: HotkeyAction) async throws {
        switch action {
        case .captureArea: try await screenshot(.area)
        case .capturePreviousArea: try await screenshot(.area, startingFrom: previousArea)
        case .captureWindow: try await screenshot(.window)
        case .captureFullscreen: try await captureFullscreen()
        case .captureText: try await recognizeText()
        case .recordScreen: try await record()
        }
    }

    private func select(_ mode: SelectionMode, startingFrom initialArea: CGRect? = nil) async throws -> Selection? {
        let windows = ScreenCapturer.windowTargets()
        let displays = try await ScreenCapturer.freezeDisplays()
        return await SelectionOverlay.present(mode: mode, displays: displays, windows: windows, initialArea: initialArea)
    }

    private func screenshot(for selection: Selection) async throws -> Screenshot? {
        switch selection {
        case let .area(rect, display):
            return display.crop(rect).map { Screenshot(image: $0, scale: display.scale) }
        case let .window(target):
            return try await ScreenCapturer.captureWindow(target, includeShadow: preferences.windowShadow)
        }
    }

    private func screenshot(_ mode: SelectionMode, startingFrom initialArea: CGRect? = nil) async throws {
        guard let selection = try await select(mode, startingFrom: initialArea),
              let shot = try await screenshot(for: selection)
        else { return }
        if case let .area(rect, _) = selection { previousArea = rect }
        await deliver(shot)
    }

    /// Only the display under the pointer: one image per capture keeps the card and the
    /// clipboard unambiguous, unlike ⇧⌘3's file per display.
    private func captureFullscreen() async throws {
        let displays = try await ScreenCapturer.freezeDisplays()
        let mouse = NSEvent.mouseLocation
        guard let display = displays.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? displays.first else { return }
        await deliver(Screenshot(image: display.image, scale: display.scale))
    }

    private func recognizeText() async throws {
        guard let selection = try await select(.text), let shot = try await screenshot(for: selection) else { return }
        let text = try await TextRecognizer.text(in: shot.image)
        if text.isEmpty {
            Toast.show("No text found", symbol: "text.viewfinder")
        } else {
            Exporter.copyToPasteboard(text: text)
            Toast.show("Copied text", symbol: "doc.on.doc")
        }
    }

    private func record() async throws {
        guard case let .area(rect, display) = try await select(.recording) else { return }
        phase = .recording
        defer {
            afterRecording?()
            afterRecording = nil
        }
        let recording = try await Recorder.record(area: rect, on: display, preferences: preferences) { bubble.setRecording(since: $0) }
        guard let recording else { return }
        if preferences.copyToClipboard { Exporter.copyToPasteboard(fileURL: recording.fileURL) }
        if preferences.showQuickAccess { quickAccess.show(.recording(recording)) }
    }

    private func captureDropped(on window: WindowTarget) {
        begin { await self.deliver(try await ScreenCapturer.captureWindow(window, includeShadow: self.preferences.windowShadow)) }
    }

    private func annotate(_ screenshot: Screenshot) {
        Editor.open(screenshot, preferences: preferences) { [weak self] updated in
            self?.quickAccess.update(.screenshot(updated))
        }
    }

    private func exportGIF(_ recording: Recording) {
        guard exportingGIFs.insert(recording.id).inserted else { return }
        Task {
            defer { exportingGIFs.remove(recording.id) }
            do {
                let url = try await Recorder.exportGIF(recording)
                Exporter.copyToPasteboard(fileURL: url)
                Toast.show("GIF copied", symbol: "photo.on.rectangle")
            } catch {
                Toast.show(error.localizedDescription, symbol: "exclamationmark.triangle")
            }
        }
    }

    private func observePreferences() {
        Task { [preferences] in
            for await hotkeys in Observations({ preferences.hotkeys }) {
                let failed = HotkeyCenter.shared.register(hotkeys)
                if let action = failed.first, let combo = hotkeys[action] {
                    Toast.show("\(combo.displayString) is taken by another app", symbol: "exclamationmark.triangle")
                }
            }
        }
        Task { [preferences, bubble] in
            for await visible in Observations({ preferences.showCaptureBubble }) {
                visible ? bubble.show() : bubble.hide()
            }
        }
    }
}
