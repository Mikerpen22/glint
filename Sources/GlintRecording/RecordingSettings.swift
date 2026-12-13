import CoreGraphics
import GlintCore

/// Everything the engine needs to record one area, resolved from the user's preferences at
/// the moment Record is pressed.
struct RecordingSettings: Equatable, Sendable {
    let displayID: CGDirectDisplayID
    /// Display-local points with a top-left origin, the space `SCStreamConfiguration.sourceRect` uses.
    let sourceRect: CGRect
    let pixelWidth: Int
    let pixelHeight: Int
    let frameRate: Int
    let showsCursor: Bool
    let showsClicks: Bool
    let capturesSystemAudio: Bool
    let capturesMicrophone: Bool

    init(
        area: CGRect, displayFrame: CGRect, displayID: CGDirectDisplayID, scale: CGFloat,
        frameRate: Int, showsCursor: Bool = true, showsClicks: Bool = false,
        capturesSystemAudio: Bool = false, capturesMicrophone: Bool = false
    ) {
        let source = Self.sourceRect(for: area, in: displayFrame)
        self.displayID = displayID
        sourceRect = source
        pixelWidth = Self.evenPixels(source.width * scale)
        pixelHeight = Self.evenPixels(source.height * scale)
        self.frameRate = max(1, frameRate)
        self.showsCursor = showsCursor
        self.showsClicks = showsClicks
        self.capturesSystemAudio = capturesSystemAudio
        self.capturesMicrophone = capturesMicrophone
    }

    init(area: CGRect, display: FrozenDisplay, preferences: Preferences, microphoneAllowed: Bool) {
        self.init(
            area: area, displayFrame: display.frame, displayID: display.id, scale: display.scale,
            frameRate: preferences.recordingFrameRate,
            showsCursor: preferences.recordCursor,
            showsClicks: preferences.highlightClicks,
            capturesSystemAudio: preferences.recordSystemAudio,
            capturesMicrophone: preferences.recordMicrophone && microphoneAllowed
        )
    }

    /// The module's only brush with Quartz-style coordinates: an AppKit global rect becomes
    /// a rect relative to the display's top-left corner, clipped to the display.
    static func sourceRect(for area: CGRect, in displayFrame: CGRect) -> CGRect {
        let clipped = area.intersection(displayFrame)
        guard !clipped.isNull else { return .zero }
        return CGRect(
            x: clipped.minX - displayFrame.minX,
            y: displayFrame.maxY - clipped.maxY,
            width: clipped.width,
            height: clipped.height
        )
    }

    /// H.264 needs even dimensions.
    static func evenPixels(_ value: CGFloat) -> Int {
        max(2, Int((value / 2).rounded()) * 2)
    }
}
