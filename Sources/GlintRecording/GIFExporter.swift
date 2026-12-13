import AVFoundation
import GlintCore
import ImageIO
import UniformTypeIdentifiers

/// Converts a recording to a looping GIF next to it. Runs entirely off the main actor.
nonisolated enum GIFExporter {
    static let framesPerSecond = 15.0
    static let maxWidth: CGFloat = 1000

    /// Never upscales; keeps dimensions whole.
    static func frameSize(for natural: CGSize, maxWidth: CGFloat = maxWidth) -> CGSize {
        guard natural.width > maxWidth else { return natural }
        let scale = maxWidth / natural.width
        return CGSize(width: maxWidth, height: (natural.height * scale).rounded())
    }

    static func frameTimes(duration: Double, fps: Double = framesPerSecond) -> [CMTime] {
        let count = max(1, Int((duration * fps).rounded(.down)))
        return (0..<count).map { CMTime(seconds: Double($0) / fps, preferredTimescale: 600) }
    }

    @concurrent
    static func export(_ source: URL) async throws -> URL {
        let asset = AVURLAsset(url: source)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw RecordingError.empty }
        let (duration, natural) = try await (asset.load(.duration), track.load(.naturalSize))

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = frameSize(for: natural)
        let tolerance = CMTime(seconds: 0.5 / framesPerSecond, preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance

        let times = frameTimes(duration: duration.seconds)
        let destinationURL = Exporter.uniqueURL(
            in: source.deletingLastPathComponent(), baseName: source.deletingPathExtension().lastPathComponent, fileExtension: "gif"
        )
        guard let destination = CGImageDestinationCreateWithURL(
            destinationURL as CFURL, UTType.gif.identifier as CFString, times.count, nil
        ) else { throw CocoaError(.fileWriteUnknown) }
        let loopForever = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]]
        CGImageDestinationSetProperties(destination, loopForever as CFDictionary)
        let delay = 1 / framesPerSecond
        let frameProperties = [kCGImagePropertyGIFDictionary: [
            kCGImagePropertyGIFDelayTime: delay,
            kCGImagePropertyGIFUnclampedDelayTime: delay,
        ]] as CFDictionary

        // The destination was promised `times.count` frames, so a frame that fails to decode
        // repeats the previous one instead of leaving a gap.
        var previous: CGImage?
        for await result in generator.images(for: times) {
            guard let image = (try? result.image) ?? previous else { continue }
            CGImageDestinationAddImage(destination, image, frameProperties)
            previous = image
        }
        guard previous != nil, CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
        return destinationURL
    }
}
