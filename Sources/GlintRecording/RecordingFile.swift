import AVFoundation
import GlintCore

/// Turns a finished temporary MP4 into a `Recording` in its final home.
enum RecordingFile {
    static func temporaryURL() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "Glint-\(UUID().uuidString).mp4")
    }

    /// Where finished recordings go: the save folder, or a scratch folder when the user
    /// only wants the clipboard and the preview card.
    static func folder(for preferences: Preferences) -> URL {
        preferences.saveToDisk ? preferences.saveFolder : FileManager.default.temporaryDirectory.appending(path: "Glint Recordings")
    }

    static func finish(_ temporary: URL, startedAt date: Date, in folder: URL) async throws -> Recording {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = Exporter.uniqueURL(in: folder, baseName: Exporter.baseName(for: date), fileExtension: "mp4")
        try FileManager.default.moveItem(at: temporary, to: destination)
        return try await recording(at: destination, createdAt: date)
    }

    static func recording(at url: URL, createdAt date: Date) async throws -> Recording {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw RecordingError.empty }
        let (duration, size) = try await (asset.load(.duration), track.load(.naturalSize))
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        let poster = try? await generator.image(at: .zero).image
        return Recording(fileURL: url, duration: duration.seconds, pixelSize: size, poster: poster, createdAt: date)
    }

    /// Asks once; afterwards macOS answers from its records. Denied means record without it.
    static func microphoneAllowed() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: true
        case .notDetermined: await AVCaptureDevice.requestAccess(for: .audio)
        default: false
        }
    }
}
