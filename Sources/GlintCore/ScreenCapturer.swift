import AppKit
import ScreenCaptureKit

public enum CaptureError: LocalizedError {
    case windowUnavailable
    case noDisplays

    public var errorDescription: String? {
        switch self {
        case .windowUnavailable: "That window closed before it could be captured."
        case .noDisplays: "No display could be captured."
        }
    }
}

/// The only place Glint talks to ScreenCaptureKit for stills, and so the only place that
/// converts between Quartz and AppKit coordinates for captures.
public enum ScreenCapturer {
    /// Grabs every display at native resolution. Glint's own windows (preview cards, the
    /// capture bubble) are left out so they never end up in a screenshot.
    public static func freezeDisplays() async throws -> [FrozenDisplay] {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let screens = Dictionary(
            NSScreen.screens.compactMap { screen in ScreenSpace.displayID(of: screen).map { ($0, screen) } },
            uniquingKeysWith: { first, _ in first }
        )

        var frozen: [FrozenDisplay] = []
        for display in content.displays {
            guard let screen = screens[display.displayID] else { continue }
            let filter = filterExcludingGlint(display, in: content)
            let config = SCStreamConfiguration()
            config.width = Int(screen.frame.width * screen.backingScaleFactor)
            config.height = Int(screen.frame.height * screen.backingScaleFactor)
            config.showsCursor = false
            config.captureResolution = .best
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            frozen.append(FrozenDisplay(id: display.displayID, frame: screen.frame, image: image))
        }
        guard !frozen.isEmpty else { throw CaptureError.noDisplays }
        return frozen
    }

    /// Everything on `display` except Glint's own windows. Stills and recordings both use it.
    public static func filterExcludingGlint(_ display: SCDisplay, in content: SCShareableContent) -> SCContentFilter {
        let ownApp = content.applications.first { $0.processID == ProcessInfo.processInfo.processIdentifier }
        return ownApp.map { SCContentFilter(display: display, excludingApplications: [$0], exceptingWindows: []) }
            ?? SCContentFilter(display: display, excludingWindows: [])
    }

    /// Normal app windows currently on screen, front to back, excluding Glint's own.
    public static func windowTargets() -> [WindowTarget] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let entries = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return [] }
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let primaryHeight = ScreenSpace.primaryHeight
        return entries.compactMap { entry in
            guard (entry[kCGWindowLayer as String] as? Int) == 0,
                  (entry[kCGWindowOwnerPID as String] as? pid_t) != ownPID,
                  (entry[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let id = entry[kCGWindowNumber as String] as? CGWindowID,
                  let boundsInfo = entry[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsInfo as CFDictionary),
                  bounds.width >= 40, bounds.height >= 40
            else { return nil }
            return WindowTarget(
                id: id,
                frame: ScreenSpace.flip(bounds, primaryHeight: primaryHeight),
                appName: entry[kCGWindowOwnerName as String] as? String ?? "",
                title: entry[kCGWindowName as String] as? String ?? ""
            )
        }
    }

    /// Captures one window on its own with a transparent background, whatever covers it.
    public static func captureWindow(_ target: WindowTarget, includeShadow: Bool) async throws -> Screenshot {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let window = content.windows.first(where: { $0.windowID == target.id }) else {
            throw CaptureError.windowUnavailable
        }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let scale = CGFloat(filter.pointPixelScale)
        let config = SCStreamConfiguration()
        config.width = Int(filter.contentRect.width * scale)
        config.height = Int(filter.contentRect.height * scale)
        config.ignoreShadowsSingleWindow = !includeShadow
        config.ignoreGlobalClipSingleWindow = true
        config.shouldBeOpaque = false
        config.showsCursor = false
        config.captureResolution = .best
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        return Screenshot(image: image, scale: scale)
    }
}
