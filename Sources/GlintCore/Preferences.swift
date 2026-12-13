import Foundation
import Observation

public enum RecordingFormat: String, CaseIterable, Codable, Sendable {
    case mp4
    case gif
}

/// Every user setting, persisted to UserDefaults as it changes. One instance lives for the
/// app's lifetime and is handed to each module that needs it.
@Observable
public final class Preferences {
    public var saveFolder: URL { didSet { defaults.set(saveFolder, forKey: Key.saveFolder) } }
    public var imageFormat: ImageFormat { didSet { defaults.set(imageFormat.rawValue, forKey: Key.imageFormat) } }
    public var copyToClipboard: Bool { didSet { defaults.set(copyToClipboard, forKey: Key.copyToClipboard) } }
    public var saveToDisk: Bool { didSet { defaults.set(saveToDisk, forKey: Key.saveToDisk) } }
    public var showQuickAccess: Bool { didSet { defaults.set(showQuickAccess, forKey: Key.showQuickAccess) } }
    public var showCaptureBubble: Bool { didSet { defaults.set(showCaptureBubble, forKey: Key.showCaptureBubble) } }
    public var playSounds: Bool { didSet { defaults.set(playSounds, forKey: Key.playSounds) } }
    public var windowShadow: Bool { didSet { defaults.set(windowShadow, forKey: Key.windowShadow) } }
    public var recordingFormat: RecordingFormat { didSet { defaults.set(recordingFormat.rawValue, forKey: Key.recordingFormat) } }
    public var recordingFrameRate: Int { didSet { defaults.set(recordingFrameRate, forKey: Key.recordingFrameRate) } }
    public var recordCursor: Bool { didSet { defaults.set(recordCursor, forKey: Key.recordCursor) } }
    public var highlightClicks: Bool { didSet { defaults.set(highlightClicks, forKey: Key.highlightClicks) } }
    public var recordSystemAudio: Bool { didSet { defaults.set(recordSystemAudio, forKey: Key.recordSystemAudio) } }
    public var recordMicrophone: Bool { didSet { defaults.set(recordMicrophone, forKey: Key.recordMicrophone) } }
    /// Where the capture bubble rests, nil until it has been placed.
    public var bubbleCenter: CGPoint? { didSet { defaults.set(bubbleCenter.map { [$0.x, $0.y] }, forKey: Key.bubbleCenter) } }
    public var hotkeys: [HotkeyAction: KeyCombo] {
        didSet { defaults.set(try? JSONEncoder().encode(hotkeys), forKey: Key.hotkeys) }
    }

    @ObservationIgnored private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        saveFolder = defaults.url(forKey: Key.saveFolder) ?? URL.desktopDirectory
        imageFormat = defaults.string(forKey: Key.imageFormat).flatMap(ImageFormat.init) ?? .png
        copyToClipboard = defaults.object(forKey: Key.copyToClipboard) as? Bool ?? true
        saveToDisk = defaults.object(forKey: Key.saveToDisk) as? Bool ?? true
        showQuickAccess = defaults.object(forKey: Key.showQuickAccess) as? Bool ?? true
        showCaptureBubble = defaults.object(forKey: Key.showCaptureBubble) as? Bool ?? true
        playSounds = defaults.object(forKey: Key.playSounds) as? Bool ?? true
        windowShadow = defaults.object(forKey: Key.windowShadow) as? Bool ?? true
        recordingFormat = defaults.string(forKey: Key.recordingFormat).flatMap(RecordingFormat.init) ?? .mp4
        recordingFrameRate = defaults.object(forKey: Key.recordingFrameRate) as? Int ?? 60
        recordCursor = defaults.object(forKey: Key.recordCursor) as? Bool ?? true
        highlightClicks = defaults.object(forKey: Key.highlightClicks) as? Bool ?? true
        recordSystemAudio = defaults.object(forKey: Key.recordSystemAudio) as? Bool ?? false
        recordMicrophone = defaults.object(forKey: Key.recordMicrophone) as? Bool ?? false
        bubbleCenter = (defaults.array(forKey: Key.bubbleCenter) as? [Double]).flatMap { $0.count == 2 ? CGPoint(x: $0[0], y: $0[1]) : nil }
        hotkeys = defaults.data(forKey: Key.hotkeys).flatMap { try? JSONDecoder().decode([HotkeyAction: KeyCombo].self, from: $0) }
            ?? Dictionary(uniqueKeysWithValues: HotkeyAction.allCases.compactMap { action in action.defaultCombo.map { (action, $0) } })
    }

    /// Default settings kept in their own `suite`, cleared first, so demos, tests and verify
    /// runs never read or change the person's own settings.
    public static func scratch(suite: String) -> Preferences {
        // UserDefaults refuses only the app's own domain and NSGlobalDomain as a suite.
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return Preferences(defaults: defaults)
    }

    private enum Key {
        static let saveFolder = "saveFolder"
        static let imageFormat = "imageFormat"
        static let copyToClipboard = "copyToClipboard"
        static let saveToDisk = "saveToDisk"
        static let showQuickAccess = "showQuickAccess"
        static let showCaptureBubble = "showCaptureBubble"
        static let playSounds = "playSounds"
        static let windowShadow = "windowShadow"
        static let recordingFormat = "recordingFormat"
        static let recordingFrameRate = "recordingFrameRate"
        static let recordCursor = "recordCursor"
        static let highlightClicks = "highlightClicks"
        static let recordSystemAudio = "recordSystemAudio"
        static let recordMicrophone = "recordMicrophone"
        static let bubbleCenter = "GlintBubble.restCenter"
        static let hotkeys = "hotkeys"
    }
}
