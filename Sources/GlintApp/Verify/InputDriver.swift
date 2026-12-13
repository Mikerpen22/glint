#if DEBUG
import AppKit
import GlintCore

/// Events posted to Glint's own event queue go through `NSApplication.sendEvent` like real
/// input, but never reach the system: the cursor stays put and no other app sees them.
final class InputDriver {
    private var stamps: Set<TimeInterval> = []
    private var eventNumber = 0

    /// The queue hands a posted event back with its timestamp rounded to the nanosecond, so a
    /// match within a microsecond is ours. Real input landing that close to one is negligible.
    func isPosted(_ event: NSEvent) -> Bool { stamps.contains { abs($0 - event.timestamp) < 1e-6 } }

    func window(at point: CGPoint) -> NSWindow? {
        let entries = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        let pid = ProcessInfo.processInfo.processIdentifier
        return entries.lazy
            .filter { ($0[kCGWindowOwnerPID as String] as? pid_t) == pid }
            .compactMap { ($0[kCGWindowNumber as String] as? Int).flatMap(NSApp.window(withWindowNumber:)) }
            .first { $0.isVisible && !$0.ignoresMouseEvents && $0.alphaValue > 0 && $0.frame.contains(point) }
    }

    func click(_ point: CGPoint, in target: NSWindow? = nil) async throws {
        let window = try target ?? hit(point)
        try post(.leftMouseDown, at: point, in: window)
        try post(.leftMouseUp, at: point, in: window)
        await settle()
    }

    func drag(from start: CGPoint, to end: CGPoint, steps: Int = 12, in target: NSWindow? = nil) async throws {
        let window = try target ?? hit(start)
        try post(.leftMouseDown, at: start, in: window)
        await settle(.milliseconds(40))
        for step in 1...steps {
            let progress = CGFloat(step) / CGFloat(steps)
            let point = CGPoint(x: start.x + (end.x - start.x) * progress, y: start.y + (end.y - start.y) * progress)
            try post(.leftMouseDragged, at: point, in: window)
            await settle(.milliseconds(16))
        }
        try post(.leftMouseUp, at: end, in: window)
        await settle()
    }

    func move(to point: CGPoint, in target: NSWindow? = nil) async throws {
        try post(.mouseMoved, at: point, in: target ?? hit(point))
        await settle()
    }

    /// Hover belongs to the window server, so the driver posts the enter or exit event AppKit
    /// builds for each of the window's hover tracking areas when the cursor crosses it.
    func hover(_ window: NSWindow, entering: Bool) async {
        let center = window.convertPoint(fromScreen: CGPoint(x: window.frame.midX, y: window.frame.midY))
        for area in window.contentView.map(Self.hoverAreas) ?? [] {
            guard let event = NSEvent.enterExitEvent(
                with: entering ? .mouseEntered : .mouseExited, location: center, modifierFlags: [],
                timestamp: stamp(), windowNumber: window.windowNumber, context: nil, eventNumber: 0,
                trackingNumber: Int(bitPattern: Unmanaged.passUnretained(area).toOpaque()), userData: nil
            ) else { continue }
            NSApp.postEvent(event, atStart: false)
        }
        await settle(.milliseconds(500))
    }

    private static func hoverAreas(in view: NSView) -> [NSTrackingArea] {
        view.trackingAreas.filter { $0.options.contains(.mouseEnteredAndExited) } + view.subviews.flatMap(hoverAreas)
    }

    func key(_ keyCode: Int, _ characters: String, flags: NSEvent.ModifierFlags = []) async throws {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            guard let event = NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: flags, timestamp: stamp(),
                windowNumber: NSApp.keyWindow?.windowNumber ?? 0, context: nil, characters: characters,
                charactersIgnoringModifiers: characters, isARepeat: false, keyCode: UInt16(keyCode)
            ) else { throw Failed(reason: "couldn't make a key event") }
            NSApp.postEvent(event, atStart: false)
        }
        await settle()
    }

    func settle(_ duration: Duration = .milliseconds(120)) async {
        try? await Task.sleep(for: duration)
    }

    private func hit(_ point: CGPoint) throws -> NSWindow {
        guard let window = window(at: point) else { throw Failed(reason: "no Glint window takes the mouse at \(point)") }
        return window
    }

    private func post(_ type: NSEvent.EventType, at point: CGPoint, in window: NSWindow) throws {
        eventNumber += 1
        guard let event = NSEvent.mouseEvent(
            with: type, location: window.convertPoint(fromScreen: point), modifierFlags: [],
            timestamp: stamp(), windowNumber: window.windowNumber, context: nil,
            eventNumber: eventNumber, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
        ) else { throw Failed(reason: "couldn't make a \(type) event") }
        NSApp.postEvent(event, atStart: false)
    }

    private func stamp() -> TimeInterval {
        let time = ProcessInfo.processInfo.systemUptime
        stamps.insert(time)
        return time
    }
}
#endif
