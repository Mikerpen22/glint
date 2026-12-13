import CoreGraphics
import Foundation
import GlintCore
import Observation

@Observable
final class CardModel {
    private(set) var item: CaptureItem
    /// Bumped on every replacement, so the view can crossfade to the new thumbnail.
    private(set) var revision = 0
    var isHovering = false
    var didCopy = false

    init(item: CaptureItem) {
        self.item = item
    }

    var size: CGSize { CardStackLayout.cardSize(forPixelSize: item.pixelSize) }

    /// The saved file (edits are written back to it), else a throwaway copy written as the
    /// drag starts.
    func dragFile(format: ImageFormat) -> URL? {
        guard case let .screenshot(shot) = item, shot.fileURL == nil else { return item.fileURL }
        return try? Exporter.temporaryFile(for: shot, format: format)
    }

    func replace(with newItem: CaptureItem) {
        item = newItem
        revision += 1
    }
}

enum CardAction {
    case copy, save, reveal, annotate, pin, open, exportGIF, close
    /// A drag from the card landed somewhere.
    case dropped
}

extension CaptureItem {
    var thumbnail: CGImage? {
        switch self {
        case let .screenshot(shot): shot.image
        case let .recording(recording): recording.poster
        }
    }

    var pixelSize: CGSize {
        switch self {
        case let .screenshot(shot): CGSize(width: shot.image.width, height: shot.image.height)
        case let .recording(recording): recording.pixelSize
        }
    }

    var fileURL: URL? {
        switch self {
        case let .screenshot(shot): shot.fileURL
        case let .recording(recording): recording.fileURL
        }
    }
}
