import CoreGraphics
import Foundation
import GlintCore
import ImageIO
import Testing

@testable import GlintShell

struct CardModelTests {
    private func image(width: Int) throws -> CGImage {
        let context = try #require(CGContext(
            data: nil, width: width, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        return try #require(context.makeImage())
    }

    private func width(of url: URL) throws -> Int {
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil)).width
    }

    /// The editor reports an edit on Copy too, without rewriting the saved file. Dragging must
    /// not hand out the unedited (possibly unredacted) original.
    @Test func draggingAnEditedCardCarriesTheEditedPixels() throws {
        let saved = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).png")
        let original = Screenshot(image: try image(width: 8), scale: 1, fileURL: saved)
        let model = CardModel(item: .screenshot(original))
        #expect(model.dragFile(format: .png) == saved)

        model.replace(with: .screenshot(original.replacingImage(try image(width: 6))))
        let dragged = try #require(model.dragFile(format: .png))

        #expect(dragged != saved)
        #expect(try width(of: dragged) == 6)
    }
}
