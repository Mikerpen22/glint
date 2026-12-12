import CoreGraphics

/// Where preview cards go: a column in the bottom-left corner, newest at the bottom.
enum CardStackLayout {
    static let width: CGFloat = 220
    /// The floor keeps the hover buttons inside very wide captures; the ceiling lets a full
    /// stack of tall ones still fit on a laptop screen.
    static let heightRange: ClosedRange<CGFloat> = 112...150
    static let margin: CGFloat = 20
    static let spacing: CGFloat = 12
    static let capacity = 5

    static func cardSize(forPixelSize pixels: CGSize) -> CGSize {
        let natural = pixels.width > 0 ? width * pixels.height / pixels.width : heightRange.lowerBound
        return CGSize(width: width, height: min(max(natural.rounded(), heightRange.lowerBound), heightRange.upperBound))
    }

    /// Both arrays run oldest to newest.
    static func frames(for sizes: [CGSize], in visibleFrame: CGRect) -> [CGRect] {
        var y = visibleFrame.minY + margin
        let newestFirst = sizes.reversed().map { size in
            let frame = CGRect(origin: CGPoint(x: visibleFrame.minX + margin, y: y), size: size)
            y = frame.maxY + spacing
            return frame
        }
        return newestFirst.reversed()
    }

    /// Splits off the oldest cards that no longer fit.
    static func trimmed<Card>(_ cards: [Card]) -> (kept: [Card], evicted: [Card]) {
        let overflow = max(cards.count - capacity, 0)
        return (Array(cards.dropFirst(overflow)), Array(cards.prefix(overflow)))
    }
}
