#if DEBUG
import AppKit
import Carbon.HIToolbox
import GlintBubble
import GlintCore

enum AppJourneys {
    static func hotkeys(_ v: Verifier) async throws {
        let bindings = v.preferences.hotkeys
        let taken = HotkeyCenter.shared.register(bindings)
        let takenNames = taken.map { "\(bindings[$0]?.displayString ?? "?") for \($0)" }
        v.check("every default shortcut registers", expected: "none taken", observed: taken.isEmpty ? "none taken" : takenNames.joined(separator: ", "), taken.isEmpty)
        let capturesTheRealScreenAtOnce = HotkeyAction.captureFullscreen
        let completedToProveItsAction = HotkeyAction.captureText
        for action in HotkeyAction.allCases where action != capturesTheRealScreenAtOnce && bindings[action] != nil && !taken.contains(action) {
            let name = "\(bindings[action]?.displayString ?? "?") (\(action))"
            if action == completedToProveItsAction {
                try await v.requireFixtureOnTop(covering: v.fixture.textFrame)
                v.clearClipboard()
            }
            try sendHotKey(for: action)
            let overlay = try? await v.waitFor("the overlay", timeout: 4) { v.visibleWindows(named: CaptureJourneys.overlayPanel).first }
            v.check("\(name) opens the overlay", expected: "overlay", observed: overlay == nil ? "nothing" : "overlay", overlay != nil)
            guard overlay != nil else { continue }
            await v.driver.settle(.milliseconds(300))
            if action == completedToProveItsAction {
                try await CaptureJourneys.selectArea(v.fixture.textFrame, in: v)
                await v.checkClipboardText(equals: v.fixture.textLines, label: "\(name) copies the text it selects")
                try await v.waitForOverlayToClose()
                continue
            }
            try await v.driver.key(kVK_Escape, "\u{1b}")
            let closed = try? await v.waitFor("Escape to close the overlay", timeout: 3) { v.visibleWindows(named: CaptureJourneys.overlayPanel).isEmpty ? true : nil }
            v.check("Escape cancels \(name)", expected: "closed", observed: closed == nil ? "still open" : "closed", closed != nil)
            await v.driver.settle(.milliseconds(400))
        }
        v.expect("no file saved by these shortcuts", v.savedFiles().count, equals: 0)
    }

    private static let hotkeyCenterSignature = OSType(0x474C_4E54)

    private static func sendHotKey(for action: HotkeyAction) throws {
        guard let index = HotkeyAction.allCases.firstIndex(of: action) else { return }
        var hotKeyID = EventHotKeyID(signature: hotkeyCenterSignature, id: UInt32(index))
        var event: EventRef?
        CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed), 0, EventAttributes(kEventAttributeNone), &event)
        guard let event else { throw Failed(reason: "couldn't make a hot key event") }
        defer { ReleaseEvent(event) }
        SetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), MemoryLayout<EventHotKeyID>.size, &hotKeyID)
        let status = SendEventToEventTarget(event, GetApplicationEventTarget())
        guard status == noErr else { throw Failed(reason: "the hot key event was refused (\(status))") }
    }

    /// Rests the bubble high enough that its panel crosses the top of the screen, where AppKit
    /// would push a constrained panel down and draw the bubble away from where it reacts.
    static let showBubble: (Preferences) -> Void = { preferences in
        if let visible = NSScreen.screens.first?.visibleFrame {
            preferences.bubbleCenter = CGPoint(x: visible.maxX, y: visible.maxY - 100)
        }
        preferences.showCaptureBubble = true
    }

    static func bubble(_ v: Verifier) async throws {
        let panel = try await v.waitFor("the capture bubble") { v.visibleWindows(identified: .captureBubble).first }
        try await v.waitUntilStill(panel)
        let screen = NSScreen.screens.first { $0.frame.intersects(panel.frame) }
        v.check("the bubble's panel is on a screen", expected: "on screen", observed: "\(panel.frame)", screen != nil)
        if let rest = v.preferences.bubbleCenter {
            v.check("the bubble is drawn at the height it rests at", expected: "y \(rest.y)", observed: "y \(panel.frame.midY)", abs(panel.frame.midY - rest.y) < 1)
        }
        try v.requirePointerOff(panel, "the bubble's panel, so click-through can't be judged")
        v.check("the panel lets clicks through away from the bubble", expected: "ignores mouse", observed: panel.ignoresMouseEvents ? "ignores mouse" : "takes clicks", panel.ignoresMouseEvents)
        let middle = CGPoint(x: panel.frame.width / 2, y: panel.frame.height / 2)
        let taker = panel.contentView?.superview?.hitTest(middle)
        v.check("a click on the bubble reaches a view", expected: "a view", observed: taker.map { "\(type(of: $0))" } ?? "no view", taker != nil)
        v.preferences.showCaptureBubble = false
        let gone = try? await v.waitFor("the bubble to leave", timeout: 3) { panel.isVisible ? nil : true }
        v.check("turning the setting off hides the bubble", expected: "hidden", observed: gone == nil ? "still shown" : "hidden", gone != nil)
    }

    static func settings(_ v: Verifier) async throws {
        v.coordinator.showSettings()
        let window = try await v.waitFor("the Settings window") { NSApp.windows.first { $0.isVisible && $0.contentViewController is NSTabViewController } }
        try await v.requireActive(for: "Settings")
        let key = try? await v.waitFor("Settings to become key", timeout: 3) { window.isKeyWindow ? true : nil }
        v.check("Settings opens as the key window", expected: "key", observed: key == nil ? "not key" : "key", key != nil)
        try await v.driver.key(kVK_ANSI_W, "w", flags: .command)
        let closed = try? await v.waitFor("⌘W to close Settings", timeout: 3) { window.isVisible ? nil : true }
        v.check("⌘W closes Settings", expected: "closed", observed: closed == nil ? "still open" : "closed", closed != nil)
    }
}
#endif
