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
        preferences.saveToDisk ? preferences.saveFolder : scratchFolder
    }

    private static let scratchFolder = FileManager.default.temporaryDirectory.appending(path: "Glint Recordings")

    /// When the save folder can't take the file (say, an unplugged drive), the clip still
    /// lands in the scratch folder so the preview card can offer it.
    static func finish(_ temporary: URL, startedAt date: Date, in folder: URL) async throws -> Recording {
        let destination: URL
        do {
            destination = try move(temporary, into: folder, date: date)
        } catch {
            destination = try move(temporary, into: scratchFolder, date: date)
        }
        return try await recording(at: destination, createdAt: date)
    }

    private static func move(_ file: URL, into folder: URL, date: Date) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = Exporter.uniqueURL(in: folder, baseName: Exporter.baseName(for: date), fileExtension: "mp4")
        try FileManager.default.moveItem(at: file, to: destination)
        return destination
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
