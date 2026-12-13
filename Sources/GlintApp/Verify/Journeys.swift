#if DEBUG
import AppKit
import GlintCore

struct Journey {
    var configure: (Preferences) -> Void = { _ in }
    let run: (Verifier) async throws -> Void
}

enum Journeys {
    static let ordered: [(name: String, journey: Journey)] = [
        ("area", Journey(configure: CaptureJourneys.copies, run: CaptureJourneys.area)),
        ("previous-area", Journey(run: CaptureJourneys.previousArea)),
        ("window", Journey(run: CaptureJourneys.window)),
        ("fullscreen", Journey(run: CaptureJourneys.fullscreen)),
        ("text", Journey(run: CaptureJourneys.text)),
        ("cards", Journey(configure: CardJourneys.buttonsOnly, run: CardJourneys.cards)),
        ("editor", Journey(run: EditorJourney.editor)),
        ("hotkeys", Journey(run: AppJourneys.hotkeys)),
        ("settings", Journey(run: AppJourneys.settings)),
        ("bubble", Journey(configure: AppJourneys.showBubble, run: AppJourneys.bubble)),
        ("onboarding", Journey(configure: OnboardingJourney.firstLaunch, run: OnboardingJourney.onboarding)),
        ("record-mp4", Journey(configure: RecordingJourneys.mp4WithoutCursor, run: RecordingJourneys.mp4Recording)),
        ("record-gif", Journey(configure: RecordingJourneys.gifWithoutCursor, run: RecordingJourneys.gifRecording)),
    ]

    static let all = Dictionary(uniqueKeysWithValues: ordered.map { ($0.name, $0.journey) })
}

enum VerifyRun {
    static func start(_ request: VerifyRequest) {
        switch request.journey {
        case "list":
            write(Journeys.ordered.map(\.name))
            exit(0)
        case "doctor":
            exit(doctor(request))
        default:
            break
        }
        Task {
            let result: JourneyResult
            if let data = try? Data(contentsOf: request.fixture),
               let fixture = try? JSONDecoder().decode(FixtureSpec.self, from: data),
               let journey = Journeys.all[request.journey] {
                result = await Verifier(request: request, fixture: fixture).run(journey)
            } else {
                result = JourneyResult(journey: request.journey, verdict: .inconclusive, note: "unknown journey or unreadable fixture spec", checks: [], evidence: [])
            }
            let folder = request.out.appending(path: "results")
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            try? encoder.encode(result).write(to: folder.appending(path: "\(request.journey).json"))
            exit(result.verdict.exitCode)
        }
    }

    private static func doctor(_ request: VerifyRequest) -> Int32 {
        let fixture = (try? Data(contentsOf: request.fixture)).flatMap { try? JSONDecoder().decode(FixtureSpec.self, from: $0) }
        let onScreen = fixture.map { spec in ScreenCapturer.windowTargets().contains { $0.id == CGWindowID(spec.windowID) } } ?? false
        // Journeys save into the container, so this is the only check that real saves can reach
        // the default folder. A hidden file, removed at once.
        let pictures = Preferences.defaultSaveFolder.deletingLastPathComponent()
        let probe = pictures.appending(path: ".glint-verify-\(UUID().uuidString)")
        let writable = FileManager.default.createFile(atPath: probe.path(percentEncoded: false), contents: Data())
        try? FileManager.default.removeItem(at: probe)
        let findings: [(ok: Bool, line: String)] = [
            (ScreenRecordingPermission.isGranted, "Screen Recording granted to the process that launched Glint"),
            (!NSScreen.screens.isEmpty, "displays: \(NSScreen.screens.map { "\(Int($0.frame.width))×\(Int($0.frame.height)) @\(Int($0.backingScaleFactor))x" }.joined(separator: ", "))"),
            (fixture != nil, "fixture spec readable at \(request.fixture.path(percentEncoded: false))"),
            (onScreen, "fixture window on screen"),
            (writable, "the default save folder's parent is writable: \(pictures.path(percentEncoded: false))"),
        ]
        write(findings.map { "\($0.ok ? "ok  " : "FAIL") \($0.line)" })
        return findings.allSatisfy(\.ok) ? 0 : 1
    }

    private static func write(_ lines: [String]) {
        FileHandle.standardOutput.write(Data(lines.joined(separator: "\n").appending("\n").utf8))
    }
}
#endif
