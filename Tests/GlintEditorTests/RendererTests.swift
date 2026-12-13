import CoreGraphics
import Foundation
import Testing
@testable import GlintEditor

/// A 2x screenshot, 100×50 points, of fine one-pixel stripes: any filter or stroke that
/// touches a pixel changes it.
private func stripes() -> CGImage {
    let context = CGContext(
        data: nil, width: 200, height: 100, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    for x in 0..<200 {
        context.setFillColor(x.isMultiple(of: 2) ? CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1) : CGColor(srgbRed: 0.1, green: 0.3, blue: 0.6, alpha: 1))
        context.fill(CGRect(x: x, y: 0, width: 1, height: 100))
    }
    return context.makeImage()!
}

/// RGBA bytes of `image`, rows top to bottom.
private struct Pixels: Equatable {
    let width: Int
    let bytes: [UInt8]

    init(_ image: CGImage) {
        width = image.width
        var buffer = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = CGContext(
            data: &buffer, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        bytes = buffer
    }

    /// The pixel under a point given in 2x screenshot points (y up).
    func at(_ x: CGFloat, _ y: CGFloat, height: Int) -> [UInt8] {
        let column = Int(x * 2), row = height - 1 - Int(y * 2)
        let start = (row * width + column) * 4
        return Array(bytes[start..<start + 4])
    }
}

struct RendererTests {
    let base = stripes()

    private func render(_ markup: Markup, mosaic: CGImage? = nil) throws -> CGImage {
        try #require(MarkupRenderer.render(markup, base: base, scale: 2, mosaic: mosaic))
    }

    @Test func outputMatchesTheImageAtNativeScale() throws {
        let image = try render(.empty)
        #expect((image.width, image.height) == (200, 100))
        #expect(Pixels(image) == Pixels(base))
    }

    @Test func cropSetsTheOutputSize() throws {
        let image = try render(Markup(crop: CGRect(x: 10, y: 5, width: 30, height: 20)))
        #expect((image.width, image.height) == (60, 40))
    }

    @Test func backdropAddsPaddingOnEverySide() throws {
        let crop = CGRect(x: 10, y: 5, width: 30, height: 20)
        let image = try render(Markup(crop: crop, backdrop: Backdrop(padding: 16)))
        #expect((image.width, image.height) == (124, 104))
    }

    @Test func rectangleStrokesItsEdgeButNotItsInterior() throws {
        let rect = CGRect(x: 20, y: 10, width: 60, height: 30)
        let annotation = Annotation(kind: .rectangle(rect), color: .red, strokeWidth: 4)
        let marked = Pixels(try render(Markup(annotations: [annotation])))
        let original = Pixels(base)
        #expect(marked.at(rect.midX, rect.minY, height: 100) != original.at(rect.midX, rect.minY, height: 100))
        #expect(marked.at(rect.minX, rect.midY, height: 100) != original.at(rect.minX, rect.midY, height: 100))
        #expect(marked.at(rect.midX, rect.midY, height: 100) == original.at(rect.midX, rect.midY, height: 100))
        #expect(marked.at(rect.minX + 10, rect.minY + 10, height: 100) == original.at(rect.minX + 10, rect.minY + 10, height: 100))
    }

    @Test func pixelateChangesOnlyItsRect() throws {
        let rect = CGRect(x: 24, y: 12, width: 36, height: 24)
        let mosaic = try #require(Pixelator.mosaic(of: base, scale: 2))
        let marked = Pixels(try render(Markup(annotations: [Annotation(kind: .pixelate(rect), color: .red, strokeWidth: 3)]), mosaic: mosaic))
        let original = Pixels(base)

        let inside = stride(from: rect.minX + 0.5, to: rect.maxX, by: 0.5).map { marked.at($0, rect.midY, height: 100) }
        let insideOriginal = stride(from: rect.minX + 0.5, to: rect.maxX, by: 0.5).map { original.at($0, rect.midY, height: 100) }
        #expect(inside != insideOriginal)

        for y in stride(from: CGFloat(0.25), to: 50, by: 0.5) {
            for x in stride(from: CGFloat(0.25), to: 100, by: 0.5) where !rect.insetBy(dx: -0.5, dy: -0.5).contains(CGPoint(x: x, y: y)) {
                #expect(marked.at(x, y, height: 100) == original.at(x, y, height: 100))
            }
        }
    }

    @Test func layoutMapsImagePointsIntoTheBackdrop() {
        let layout = MarkupLayout(markup: Markup(crop: CGRect(x: 10, y: 5, width: 30, height: 20), backdrop: Backdrop(padding: 16)), imageSize: CGSize(width: 100, height: 50))
        #expect(layout.outputSize == CGSize(width: 62, height: 52))
        #expect(layout.contentFrame == CGRect(x: 16, y: 16, width: 30, height: 20))
        #expect(layout.imageOffset == CGVector(dx: 6, dy: 11))
    }
}
