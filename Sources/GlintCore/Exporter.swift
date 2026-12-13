import AppKit
import UniformTypeIdentifiers

public enum ImageFormat: String, CaseIterable, Codable, Sendable {
    case png
    case jpeg

    nonisolated public var utType: UTType { self == .png ? .png : .jpeg }
    public var fileExtension: String { self == .png ? "png" : "jpg" }

    public init?(fileExtension: String) {
        switch fileExtension.lowercased() {
        case "png": self = .png
        case "jpg", "jpeg": self = .jpeg
        default: return nil
        }
    }
}

public enum Exporter {
    /// Encodes with DPI metadata (72 × scale) so a Retina capture opens at its point size,
    /// the way macOS's own screenshots do.
    nonisolated public static func data(for image: CGImage, scale: CGFloat, format: ImageFormat) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, format.utType.identifier as CFString, 1, nil) else {
            return nil
        }
        let dpi = 72 * scale
        var properties: [CFString: Any] = [kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi]
        if format == .jpeg {
            properties[kCGImageDestinationLossyCompressionQuality] = 0.9
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    /// "Glint 2026-12-12 at 16.20.31"
    public static func baseName(for date: Date) -> String {
        "Glint \(date.formatted(fileDateStyle))"
    }

    /// The first free "name.ext", "name 2.ext", "name 3.ext"... in `folder`.
    nonisolated public static func uniqueURL(in folder: URL, baseName: String, fileExtension: String) -> URL {
        let fileManager = FileManager.default
        let candidates = sequence(first: 1) { $0 + 1 }.lazy.map { index in
            folder.appending(path: index == 1 ? "\(baseName).\(fileExtension)" : "\(baseName) \(index).\(fileExtension)")
        }
        return candidates.first { !fileManager.fileExists(atPath: $0.path(percentEncoded: false)) }!
    }

    /// Writes to the shot's existing file when it has one (re-saving after an edit, in that
    /// file's own format), otherwise to a new file in `folder`.
    public static func save(_ screenshot: Screenshot, in folder: URL, format: ImageFormat) async throws -> Screenshot {
        let url = screenshot.fileURL
            ?? uniqueURL(in: folder, baseName: baseName(for: screenshot.createdAt), fileExtension: format.fileExtension)
        let fileFormat = ImageFormat(fileExtension: url.pathExtension) ?? format
        try await write(screenshot.image, scale: screenshot.scale, format: fileFormat, to: url)
        return screenshot.saved(at: url)
    }

    /// Encoding a 5K capture takes about a third of a second, so it stays off the main actor.
    @concurrent private static func write(_ image: CGImage, scale: CGFloat, format: ImageFormat, to url: URL) async throws {
        guard let data = data(for: image, scale: scale, format: format) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    /// A throwaway file for drag and drop when the shot was never saved.
    public static func temporaryFile(for screenshot: Screenshot, format: ImageFormat) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: screenshot.id.uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "\(baseName(for: screenshot.createdAt)).\(format.fileExtension)")
        guard let data = data(for: screenshot.image, scale: screenshot.scale, format: format) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try data.write(to: url, options: .atomic)
        return url
    }

    public static func copyToPasteboard(_ screenshot: Screenshot, pasteboard: NSPasteboard = .general) {
        let image = NSImage(cgImage: screenshot.image, size: screenshot.pointSize)
        pasteboard.clearContents()
        pasteboard.writeObjects([image])
    }

    public static func copyToPasteboard(fileURL: URL) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([fileURL as NSURL])
    }

    public static func copyToPasteboard(text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    private static let fileDateStyle = Date.VerbatimFormatStyle(
        format: "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) at \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)).\(minute: .twoDigits).\(second: .twoDigits)",
        locale: Locale(identifier: "en_US_POSIX"),
        timeZone: .current,
        calendar: Calendar(identifier: .gregorian)
    )
}
