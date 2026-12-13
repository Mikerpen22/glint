import CoreImage
import CoreImage.CIFilterBuiltins

/// A coarse mosaic of the whole screenshot. Pixelate annotations show it through their
/// rect, so the blocks hide text completely and moving or resizing a rect is free.
nonisolated enum Pixelator {
    /// Block size in points: large enough that a line of body text becomes a few flat tiles.
    static let blockSize: CGFloat = 12

    @concurrent static func makeMosaic(of image: CGImage, scale: CGFloat) async -> CGImage? {
        mosaic(of: image, scale: scale)
    }

    static func mosaic(of image: CGImage, scale: CGFloat) -> CGImage? {
        let input = CIImage(cgImage: image)
        let filter = CIFilter.pixellate()
        // Clamping first keeps edge blocks from averaging in transparent pixels.
        filter.inputImage = input.clampedToExtent()
        filter.scale = Float(blockSize * scale)
        filter.center = .zero
        guard let output = filter.outputImage?.cropped(to: input.extent) else { return nil }
        let space = image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
        return CIContext().createCGImage(output, from: input.extent, format: .RGBA8, colorSpace: space)
    }
}
