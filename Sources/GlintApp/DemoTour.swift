#if DEBUG
import AppKit
import Carbon.HIToolbox
import GlintCore
import GlintOverlay
import GlintShell

/// `--demo tour` acts out the core flow for the README: select an area of `DemoScene`, open the
/// capture from its preview card in the editor, and mark it up. A `GhostCursor` stands in for
/// the real pointer, which never moves, and every event goes only to Glint's own queue.
enum DemoTour {
    private static var retained: [AnyObject] = []

    static func run(with coordinator: CaptureCoordinator) {
        guard let screen = NSScreen.screens.first else { return }
        let scene = DemoScene.make(on: screen)
        // Below normal windows, so the editor opens above it.
        let backdrop = DemoScene.backdrop(on: screen, level: NSWindow.Level(rawValue: NSWindow.Level.normal.rawValue - 1))
        let cursor = GhostCursor(at: CGPoint(x: screen.frame.midX, y: screen.frame.midY))
        retained = backdrop + [cursor]
        Task {
            do {
                try await act(in: scene, cursor: cursor, coordinator: coordinator)
            } catch {
                FileHandle.standardError.write(Data("tour failed: \(error)\n".utf8))
                exit(1)
            }
        }
    }

    private static func act(in scene: DemoScene.Scene, cursor: GhostCursor, coordinator: CaptureCoordinator) async throws {
        let driver = InputDriver()
        // The person's own mouse and keys would steer the overlay and editor mid-take.
        let realInput: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .leftMouseDragged, .leftMouseUp, .rightMouseDown, .keyDown, .keyUp, .scrollWheel, .mouseEntered, .mouseExited]
        let monitor = NSEvent.addLocalMonitorForEvents(matching: realInput) { driver.isPosted($0) ? $0 : nil }
        defer { monitor.map(NSEvent.removeMonitor) }
        // The recording starts once Glint's windows are on screen.
        try await Task.sleep(for: .seconds(1.2))

        // The top of the Notes window, clear of the windows in front of it, so the selection, the
        // card in the bottom-left corner and the editor all fit the left of the screen.
        let notes = scene.windows[2].frame
        let area = CGRect(x: notes.minX - 20, y: notes.maxY - 338, width: 486, height: 358)
        let selection = Task { await SelectionOverlay.present(mode: .area, displays: [scene.display], windows: scene.windows) }
        let overlay = try await first { NSApp.windows.first { $0.isVisible && String(reflecting: type(of: $0)) == CaptureJourneys.overlayPanel } }
        cursor.set(.crosshair)
        let (start, end) = (CGPoint(x: area.minX, y: area.maxY), CGPoint(x: area.maxX, y: area.minY))
        await cursor.glide(to: start, duration: 0.8) { try? driver.post(.mouseMoved, at: $0, in: overlay) }
        try driver.post(.leftMouseDown, at: start, in: overlay)
        await cursor.glide(to: end, duration: 1.2) { try? driver.post(.leftMouseDragged, at: $0, in: overlay) }
        try await Task.sleep(for: .milliseconds(300))
        try driver.post(.leftMouseUp, at: end, in: overlay)
        guard case let .area(rect, display)? = await selection.value, let image = display.crop(rect) else {
            throw Failed(reason: "the overlay returned no area")
        }
        cursor.set(.arrow)

        coordinator.quickAccess.show(.screenshot(Screenshot(image: image, scale: display.scale)))
        let card = try await first { NSApp.windows.first { $0.isVisible && $0.identifier == .previewCard } }
        try await Task.sleep(for: .milliseconds(700))
        await cursor.glide(to: CGPoint(x: card.frame.midX, y: card.frame.midY), duration: 0.9)
        await driver.hover(card, entering: true)
        let edit = CGPoint(x: card.frame.maxX - 18, y: card.frame.maxY - 18)
        await cursor.glide(to: edit, duration: 0.35)
        try await driver.click(edit, in: card)
        await driver.hover(card, entering: false)

        let editor = try await first { NSApp.windows.first { $0.isVisible && String(reflecting: type(of: $0)) == EditorJourney.editorWindow } }
        try await Task.sleep(for: .milliseconds(400))
        // The editor shows a capture this small at full size, centered in the window.
        let canvas = CGPoint(x: editor.frame.midX, y: editor.frame.midY + 6)
        func shown(_ point: CGPoint) -> CGPoint { CGPoint(x: canvas.x + point.x - rect.midX, y: canvas.y + point.y - rect.midY) }
        func draw(from a: CGPoint, to b: CGPoint) async throws {
            await cursor.glide(to: a, duration: 0.5)
            try driver.post(.leftMouseDown, at: a, in: editor)
            await cursor.glide(to: b, duration: 0.6) { try? driver.post(.leftMouseDragged, at: $0, in: editor) }
            try driver.post(.leftMouseUp, at: b, in: editor)
            try await Task.sleep(for: .milliseconds(150))
        }
        // DemoScene's notes: the body text starts 28 pt into the window, one line every 26 pt.
        let left = notes.minX + 28
        func line(_ index: Int) -> CGFloat { notes.maxY - 108 - CGFloat(index) * 26 }
        try await driver.key(kVK_ANSI_R, "r")
        try await draw(from: shown(CGPoint(x: left - 10, y: line(4) + 15)), to: shown(CGPoint(x: left + 405, y: line(7) - 13)))
        try await driver.key(kVK_ANSI_H, "h")
        try await draw(from: shown(CGPoint(x: left, y: line(1))), to: shown(CGPoint(x: left + 293, y: line(1))))
        try await driver.key(kVK_ANSI_A, "a")
        try await draw(from: shown(CGPoint(x: left + 420, y: line(0) + 34)), to: shown(CGPoint(x: left + 305, y: line(1) + 6)))
        try await driver.key(kVK_Escape, "\u{1B}")
        await cursor.glide(to: shown(CGPoint(x: left + 470, y: line(3))), duration: 0.5)
        DemoTake.finish()
    }

    private static func first<T>(_ probe: () -> T?) async throws -> T {
        for _ in 0..<100 {
            if let value = probe() { return value }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw Failed(reason: "a window the tour needs never opened")
    }
}
#endif
