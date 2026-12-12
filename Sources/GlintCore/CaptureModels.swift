import CoreGraphics
import Foundation

/// A display's pixels, grabbed the moment a capture began. Selection UI draws this image
/// instead of the live screen, so area crops are instant and match what the user saw.
public struct FrozenDisplay: Identifiable, Sendable {
    public let id: CGDirectDisplayID
    /// AppKit global points.
    public let frame: CGRect
    public let image: CGImage

    public init(id: CGDirectDisplayID, frame: CGRect, image: CGImage) {
        self.id = id
        self.frame = frame
        self.image = image
    }

    public var scale: CGFloat { CGFloat(image.width) / frame.width }

    /// Crops `rect` (AppKit global points) at native resolution. Edges round to the nearest
    /// pixel so a half-point selection on a 2x display stays pixel exact.
    public func crop(_ rect: CGRect) -> CGImage? {
        let local = rect.intersection(frame).offsetBy(dx: -frame.minX, dy: -frame.minY)
        guard !local.isNull else { return nil }
        let minX = (local.minX * scale).rounded()
        let maxX = (local.maxX * scale).rounded()
        let minY = ((frame.height - local.maxY) * scale).rounded()
        let maxY = ((frame.height - local.minY) * scale).rounded()
        guard maxX - minX >= 1, maxY - minY >= 1 else { return nil }
        return image.cropping(to: CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY))
    }
}

/// An on-screen app window that can be captured on its own.
public struct WindowTarget: Identifiable, Sendable, Equatable {
    public let id: CGWindowID
    /// AppKit global points.
    public let frame: CGRect
    public let appName: String
    public let title: String

    public init(id: CGWindowID, frame: CGRect, appName: String, title: String) {
        self.id = id
        self.frame = frame
        self.appName = appName
        self.title = title
    }
}

public extension Array where Element == WindowTarget {
    /// The frontmost window under `point`. The array is ordered front to back.
    func topmost(at point: CGPoint) -> WindowTarget? {
        first { $0.frame.contains(point) }
    }
}

public struct Screenshot: Identifiable, Sendable {
    public let id: UUID
    public let image: CGImage
    /// Pixels per point of the display it came from: 2 on Retina.
    public let scale: CGFloat
    public let createdAt: Date
    /// Where it was saved, once it has been.
    public let fileURL: URL?

    public init(image: CGImage, scale: CGFloat, createdAt: Date = .now, id: UUID = UUID(), fileURL: URL? = nil) {
        self.id = id
        self.image = image
        self.scale = scale
        self.createdAt = createdAt
        self.fileURL = fileURL
    }

    public var pointSize: CGSize {
        CGSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
    }

    public func saved(at url: URL) -> Screenshot {
        Screenshot(image: image, scale: scale, createdAt: createdAt, id: id, fileURL: url)
    }

    /// The same capture after editing: identity and save location carry over.
    public func replacingImage(_ newImage: CGImage) -> Screenshot {
        Screenshot(image: newImage, scale: scale, createdAt: createdAt, id: id, fileURL: fileURL)
    }
}

public struct Recording: Identifiable, Sendable {
    public let id: UUID
    public let fileURL: URL
    public let duration: TimeInterval
    public let pixelSize: CGSize
    /// First frame, for thumbnails.
    public let poster: CGImage?
    public let createdAt: Date

    public init(fileURL: URL, duration: TimeInterval, pixelSize: CGSize, poster: CGImage?, createdAt: Date = .now, id: UUID = UUID()) {
        self.id = id
        self.fileURL = fileURL
        self.duration = duration
        self.pixelSize = pixelSize
        self.poster = poster
        self.createdAt = createdAt
    }
}

public enum CaptureItem: Identifiable, Sendable {
    case screenshot(Screenshot)
    case recording(Recording)

    public var id: UUID {
        switch self {
        case let .screenshot(shot): shot.id
        case let .recording(recording): recording.id
        }
    }
}
