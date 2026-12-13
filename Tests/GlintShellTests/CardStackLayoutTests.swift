import CoreGraphics
import Testing

@testable import GlintShell

struct CardStackLayoutTests {
    /// A second display to the left of the primary one, so origins are not zero.
    private let screen = CGRect(x: -1920, y: 40, width: 1920, height: 1040)

    @Test func stacksUpwardFromTheBottomLeftWithTheNewestAtTheBottom() {
        let sizes = [CGSize(width: 220, height: 150), CGSize(width: 220, height: 112), CGSize(width: 220, height: 130)]
        let frames = CardStackLayout.frames(for: sizes, in: screen)

        #expect(frames == [
            CGRect(x: -1900, y: 326, width: 220, height: 150),
            CGRect(x: -1900, y: 202, width: 220, height: 112),
            CGRect(x: -1900, y: 60, width: 220, height: 130),
        ])
    }

    @Test func keepsOnlyTheFiveNewest() {
        let (kept, evicted) = CardStackLayout.trimmed(Array(1...7))

        #expect(kept == [3, 4, 5, 6, 7])
        #expect(evicted == [1, 2])
    }

    @Test(arguments: [
        (CGSize(width: 3024, height: 1890), CGSize(width: 220, height: 138)),
        (CGSize(width: 2000, height: 100), CGSize(width: 220, height: 112)),
        (CGSize(width: 600, height: 2400), CGSize(width: 220, height: 150)),
    ])
    func cardHeightFollowsTheCaptureWithinLimits(pixels: CGSize, expected: CGSize) {
        #expect(CardStackLayout.cardSize(forPixelSize: pixels) == expected)
    }
}
