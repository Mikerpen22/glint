import AppKit
import GlintCore
import GlintShell
import ImageIO
import UniformTypeIdentifiers

/// `--verify <journey> --fixture <spec.json> --out <dir>` runs one user flow against the real
/// app and fixture, writes `<out>/results/<journey>.json`, and exits 0 when verified, 1 when
/// not, and 2 when the run can't be judged.
struct VerifyRequest {
    let journey: String
    let fixture: URL
    let out: URL

    static func parse(_ arguments: [String]) -> VerifyRequest? {
        func value(_ flag: String) -> String? {
            arguments.firstIndex(of: flag).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
        }
        guard let journey = value("--verify"), let fixture = value("--fixture"), let out = value("--out") else { return nil }
        return VerifyRequest(journey: journey, fixture: URL(filePath: fixture), out: URL(filePath: out))
    }
}

enum Verdict: String, Encodable {
    case verified = "VERIFIED"
    case notVerified = "NOT VERIFIED"
    case inconclusive = "INCONCLUSIVE"

    var exitCode: Int32 { switch self { case .verified: 0; case .notVerified: 1; case .inconclusive: 2 } }
}

struct Check: Encodable {
    let name: String
    let expected: String
    let observed: String
    let passed: Bool
}

struct JourneyResult: Encodable {
    let journey: String
    let verdict: Verdict
    let note: String?
    let checks: [Check]
    let evidence: [String]
}

struct Inconclusive: Error { let reason: String }
struct Failed: Error { let reason: String }

final class Verifier {
    let request: VerifyRequest
    let fixture: FixtureSpec
    let preferences: Preferences
    let coordinator: CaptureCoordinator
    let driver = InputDriver()
    let saveFolder: URL
    private(set) var checks: [Check] = []
    private(set) var evidence: [String] = []
    private var interference: String?
    private var monitors: [Any] = []
    private let clipboard = ClipboardSnapshot()

    init(request: VerifyRequest, fixture: FixtureSpec) {
        self.request = request
        self.fixture = fixture
        saveFolder = request.out.appending(path: "saved/\(request.journey)")
        try? FileManager.default.removeItem(at: saveFolder)
        let suite = "io.github.mikerpen22.glint.verify"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        preferences = Preferences(defaults: defaults)
        preferences.saveFolder = saveFolder
        preferences.copyToClipboard = false
        preferences.playSounds = false
        preferences.showCaptureBubble = false
        preferences.windowShadow = false
        coordinator = CaptureCoordinator(preferences: preferences)
    }

    func check(_ name: String, expected: String, observed: String, _ passed: Bool) {
        checks.append(Check(name: name, expected: expected, observed: observed, passed: passed))
    }

    func expect<T: Equatable>(_ name: String, _ observed: T, equals expected: T) {
        check(name, expected: "\(expected)", observed: "\(observed)", observed == expected)
    }

    func waitFor<T>(_ what: String, timeout: TimeInterval = 10, _ probe: () -> T?) async throws -> T {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let value = probe() { return value }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw Failed(reason: "timed out after \(Int(timeout)) s waiting for \(what)")
    }

    func waitUntilStill(_ window: NSWindow) async throws {
        var last = window.frame
        var heldSince = Date()
        _ = try await waitFor("\(type(of: window)) to stop moving", timeout: 5) {
            if window.frame != last || window.alphaValue < 1 { (last, heldSince) = (window.frame, Date()) }
            return Date().timeIntervalSince(heldSince) >= 0.4 ? true : nil
        }
    }

    /// A window that opens under the person's resting pointer gets real hover.
    func requirePointerOff(_ window: NSWindow, _ what: String) throws {
        if window.frame.contains(NSEvent.mouseLocation) {
            throw Inconclusive(reason: "the pointer rests on \(what). Move it away and rerun")
        }
    }

    func savedFiles() -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: saveFolder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { !$0.lastPathComponent.hasPrefix(".") }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    func keepEvidence(_ file: URL, as name: String) {
        guard checks.allSatisfy(\.passed) else { return }
        let folder = request.out.appending(path: "evidence")
        let target = folder.appending(path: "\(request.journey)-\(name).\(file.pathExtension)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: target)
        if (try? FileManager.default.copyItem(at: file, to: target)) != nil {
            evidence.append(target.path(percentEncoded: false))
        }
    }

    func keepEvidence(_ image: CGImage, as name: String) {
        guard checks.allSatisfy(\.passed) else { return }
        let folder = request.out.appending(path: "evidence")
        let target = folder.appending(path: "\(request.journey)-\(name).png")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let destination = CGImageDestinationCreateWithURL(target as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, image, nil)
        if CGImageDestinationFinalize(destination) { evidence.append(target.path(percentEncoded: false)) }
    }

    func windowImage(_ window: NSWindow) async throws -> CGImage {
        let target = WindowTarget(id: CGWindowID(window.windowNumber), frame: window.frame, appName: "Glint", title: "")
        return try await ScreenCapturer.captureWindow(target, includeShadow: false).image
    }

    func clipboardImage() -> CGImage? {
        let pasteboard = NSPasteboard.general
        guard let data = pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        return image
    }

    /// The clipboard may hold someone else's newer copy, so only a copy that passes its checks
    /// is claimed as the run's own.
    func checkClipboardImage(shows rect: CGRect, label: String) async throws {
        let image = try await waitFor("the image \(label) puts on the clipboard") { clipboardImage() }
        let first = checks.count
        checkCrop(Pixels(image), shows: rect, scale: fixture.scale, label: label)
        if checks[first...].allSatisfy(\.passed) { clipboard.claim() }
    }

    /// Text that doesn't match may be someone else's copy, so it is described, never recorded.
    func checkClipboardText(equals expected: [String], label: String) async {
        let text = try? await waitFor("text on the clipboard", timeout: 20) { NSPasteboard.general.string(forType: .string) }
        let lines = text.map(CaptureJourneys.lines) ?? []
        let matched = lines == expected
        if matched { clipboard.claim() }
        check(label, expected: expected.joined(separator: " / "), observed: matched ? "the same lines" : text == nil ? "no text" : "\(lines.count) other lines, not recorded", matched)
    }

    func clearClipboard() {
        NSPasteboard.general.clearContents()
        clipboard.claim()
    }

    func requireFixtureOnTop(covering rect: CGRect) async throws {
        DistributedNotificationCenter.default().postNotificationName(.init("io.github.mikerpen22.glint.verify.raise"), object: nil, deliverImmediately: true)
        await driver.settle(.milliseconds(300))
        let targets = ScreenCapturer.windowTargets()
        let inset = rect.insetBy(dx: 2, dy: 2)
        for point in [CGPoint(x: inset.minX, y: inset.minY), CGPoint(x: inset.maxX, y: inset.minY), CGPoint(x: inset.minX, y: inset.maxY), CGPoint(x: inset.maxX, y: inset.maxY), CGPoint(x: rect.midX, y: rect.midY)] {
            let top = targets.topmost(at: point)
            guard top?.id == CGWindowID(fixture.windowID) else {
                throw Inconclusive(reason: "\(top?.appName ?? "another window") covers the fixture at \(point)")
            }
        }
    }

    func control(_ name: String, rejectedBy reason: String, _ body: () -> Void) {
        let kept = checks
        body()
        let rejections = checks[kept.count...].filter { !$0.passed }.map(\.name)
        checks = kept
        let rejected = rejections.contains { $0.contains(reason) }
        check("control: \(name)", expected: "rejected by \(reason)", observed: rejections.isEmpty ? "accepted" : "rejected by " + rejections.joined(separator: "; "), rejected)
    }

    func waitForOverlayToClose() async throws {
        _ = try await waitFor("the overlay to close") { visibleWindows(named: CaptureJourneys.overlayPanel).isEmpty ? true : nil }
        await driver.settle(.milliseconds(400))
    }

    func visibleWindows(named className: String) -> [NSWindow] {
        NSApp.windows.filter { $0.isVisible && String(reflecting: type(of: $0)) == className }
    }

    func visibleWindows(identified identifier: NSUserInterfaceItemIdentifier) -> [NSWindow] {
        NSApp.windows.filter { $0.isVisible && $0.identifier == identifier }
    }

    private func noteInterference(_ event: NSEvent) {
        guard !driver.isPosted(event), interference == nil else { return }
        let window = event.window.map { String(reflecting: type(of: $0)) }
        let matters = switch event.type {
        case .scrollWheel, .magnify: window == CardJourneys.pinPanel
        // Other windows open under the real cursor, and AppKit reports it entering them.
        case .mouseEntered, .mouseExited: event.window?.identifier == .previewCard || window == CardJourneys.pinPanel
        default: true
        }
        if matters { interference = "real \(event.type) arrived in \(window ?? "another app") during the run" }
    }

    /// Windows that take keyboard focus need Glint active. Posted events carry no intent of the
    /// person's, so macOS grants activation only when the frontmost app lets it, idle Mac or not.
    func requireActive(for what: String) async throws {
        guard (try? await waitFor("Glint to activate", timeout: 2) { NSApp.isActive ? true : nil }) == nil else { return }
        let front = NSWorkspace.shared.frontmostApplication?.localizedName ?? "another app"
        NSApp.activate()
        guard (try? await waitFor("the verifier's own activation", timeout: 2) { NSApp.isActive ? true : nil }) != nil else {
            if NSApp.activationPolicy() == .prohibited { throw Failed(reason: "Glint's activation policy forbids activation, so \(what) can't take keyboard focus") }
            throw Inconclusive(reason: "macOS kept \(front) active and refused Glint any activation, so \(what) couldn't take keyboard focus")
        }
        throw Failed(reason: "macOS let Glint activate over \(front), but Glint wasn't active once \(what) opened")
    }

    func run(_ journey: Journey) async -> JourneyResult {
        journey.configure(preferences)
        coordinator.start()
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        monitors = [
            NSEvent.addLocalMonitorForEvents(matching: clicks.union([.leftMouseUp, .keyDown, .scrollWheel, .magnify, .mouseEntered, .mouseExited])) { [weak self] event in
                self?.noteInterference(event)
                return event
            },
            // A click in another app can take focus from the window a journey drives. Typing or
            // scrolling there can't, and clicks reach a global monitor without any permission.
            NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] event in self?.noteInterference(event) },
        ].compactMap(\.self)
        var note: String?
        var verdict: Verdict?
        do {
            try await journey.run(self)
        } catch let error as Inconclusive {
            verdict = .inconclusive
            note = error.reason
        } catch let error as Failed {
            check("flow completed", expected: "every step happened", observed: error.reason, false)
        } catch {
            check("flow completed", expected: "no error", observed: "\(error)", false)
        }
        monitors.forEach(NSEvent.removeMonitor)
        let restored = clipboard.restore()
        if let interference {
            verdict = .inconclusive
            note = interference
        }
        let final = verdict ?? (checks.isEmpty ? .inconclusive : checks.allSatisfy(\.passed) ? .verified : .notVerified)
        if final != .verified {
            evidence.forEach { try? FileManager.default.removeItem(atPath: $0) }
            evidence = []
        }
        let notes = [note ?? (checks.isEmpty ? "no checks ran" : nil), restored ? nil : "left the clipboard alone: something else was copied during the run"].compactMap(\.self)
        return JourneyResult(journey: request.journey, verdict: final, note: notes.isEmpty ? nil : notes.joined(separator: "; "), checks: checks, evidence: evidence)
    }
}

final class ClipboardSnapshot {
    private let items: [[(NSPasteboard.PasteboardType, Data)]]
    private var owned = NSPasteboard.general.changeCount

    init() {
        items = (NSPasteboard.general.pasteboardItems ?? []).map { item in
            item.types.compactMap { type in item.data(forType: type).map { (type, $0) } }
        }
    }

    func claim() { owned = NSPasteboard.general.changeCount }

    func restore() -> Bool {
        let pasteboard = NSPasteboard.general
        guard pasteboard.changeCount == owned else { return false }
        pasteboard.clearContents()
        let restored = items.map { pairs in
            let item = NSPasteboardItem()
            pairs.forEach { item.setData($0.1, forType: $0.0) }
            return item
        }
        if !restored.isEmpty { pasteboard.writeObjects(restored) }
        return true
    }
}
