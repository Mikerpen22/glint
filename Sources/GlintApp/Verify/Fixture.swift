#if DEBUG
import AppKit
import ImageIO

struct FixtureSpec: Decodable {
    struct Tile: Decodable {
        let x, y, w, h: Double
        let r, g, b: Int
    }

    let windowID: Int
    let frame: [Double]
    let scale: Double
    let tiles: [Tile]
    let background: [Int]
    let backingRect: [Double]
    let backingColor: [Int]
    let textRect: [Double]
    let textLines: [String]
    let motionRect: [Double]
    let stripColor: [Int]
    let barColor: [Int]
    let barWidth: Double
    let barSpeed: Double

    var windowFrame: CGRect { Self.rect(frame) }

    func global(fromWindowLocal local: CGRect) -> CGRect {
        local.offsetBy(dx: windowFrame.minX, dy: windowFrame.minY)
    }

    func globalTiles() -> [(rect: CGRect, color: RGB)] {
        tiles.map { (global(fromWindowLocal: CGRect(x: $0.x, y: $0.y, width: $0.w, height: $0.h)), RGB($0.r, $0.g, $0.b)) }
    }

    var textFrame: CGRect { global(fromWindowLocal: Self.rect(textRect)) }
    var motionFrame: CGRect { global(fromWindowLocal: Self.rect(motionRect)) }
    var strip: RGB { RGB(stripColor) }
    var bar: RGB { RGB(barColor) }

    func flatColorLookup() -> (CGPoint) -> RGB? {
        let (window, text, motion, tiles) = (windowFrame, textFrame, motionFrame, globalTiles())
        let (backing, backingColor, background) = (global(fromWindowLocal: Self.rect(backingRect)), RGB(backingColor), RGB(background))
        return { point in
            guard window.contains(point), !text.contains(point), !motion.contains(point) else { return nil }
            if let tile = tiles.first(where: { $0.rect.contains(point) }) { return tile.color }
            return backing.contains(point) ? backingColor : background
        }
    }

    private static func rect(_ values: [Double]) -> CGRect { CGRect(x: values[0], y: values[1], width: values[2], height: values[3]) }
}

struct RGB: Equatable, CustomStringConvertible {
    let r, g, b: Int
    init(_ r: Int, _ g: Int, _ b: Int) { (self.r, self.g, self.b) = (r, g, b) }
    init(_ values: [Int]) { self.init(values[0], values[1], values[2]) }
    var description: String { "rgb(\(r),\(g),\(b))" }

    func distance(to other: RGB) -> Int {
        (r - other.r) * (r - other.r) + (g - other.g) * (g - other.g) + (b - other.b) * (b - other.b)
    }

    static let captureTolerance = 8

    /// The fixture's text and moving bar are black, white and dark gray, blended only with each other.
    var isGray: Bool { max(r, g, b) - min(r, g, b) <= Self.captureTolerance }

    func matches(_ other: RGB, within tolerance: Int = captureTolerance) -> Bool {
        abs(r - other.r) <= tolerance && abs(g - other.g) <= tolerance && abs(b - other.b) <= tolerance
    }
}

struct Pixels {
    let width: Int
    let height: Int
    private let bytes: [UInt8]

    init(_ image: CGImage) {
        width = image.width
        height = image.height
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(
            data: &buffer, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        bytes = buffer
    }

    init?(contentsOf url: URL) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        self.init(image)
    }

    private init(width: Int, height: Int, bytes: [UInt8]) {
        (self.width, self.height, self.bytes) = (width, height, bytes)
    }

    func flippedVertically() -> Pixels {
        let row = width * 4
        let flipped = (0..<height).reversed().flatMap { bytes[($0 * row)..<($0 * row + row)] }
        return Pixels(width: width, height: height, bytes: flipped)
    }

    func painting(_ rect: CGRect, _ color: RGB) -> Pixels {
        var painted = bytes
        for y in Int(rect.minY)..<min(Int(rect.maxY), height) {
            for x in Int(rect.minX)..<min(Int(rect.maxX), width) {
                let index = (y * width + x) * 4
                (painted[index], painted[index + 1], painted[index + 2]) = (UInt8(color.r), UInt8(color.g), UInt8(color.b))
            }
        }
        return Pixels(width: width, height: height, bytes: painted)
    }

    func color(x: Int, y: Int) -> RGB {
        let index = (min(max(y, 0), height - 1) * width + min(max(x, 0), width - 1)) * 4
        return RGB(Int(bytes[index]), Int(bytes[index + 1]), Int(bytes[index + 2]))
    }
}

extension Verifier {
    func checkCrop(_ pixels: Pixels, shows rect: CGRect, scale: CGFloat, label: String, ignoring ignored: (CGPoint) -> Bool = { _ in false }) {
        let expectedSize = "\(Int(rect.width * scale))×\(Int(rect.height * scale))"
        expect("\(label) size", "\(pixels.width)×\(pixels.height)", equals: expectedSize)
        guard pixels.width == Int(rect.width * scale), pixels.height == Int(rect.height * scale) else { return }
        func pixel(_ point: CGPoint) -> (x: Int, y: Int) {
            (Int(((point.x - rect.minX) * scale).rounded(.down)), Int(((rect.maxY - point.y) * scale).rounded(.down)))
        }
        let tiles = fixture.globalTiles().filter { $0.rect.insetBy(dx: 4, dy: 4).intersects(rect) }
        check("\(label) area covers fixture tiles", expected: "at least 2 tiles to judge by", observed: "\(tiles.count)", tiles.count >= 2)

        let flatColor = fixture.flatColorLookup()
        var judged = 0
        var off: [String: Int] = [:]
        var (grays, colored) = (0, 0)
        let half = 0.5 / scale
        for y in stride(from: 0, to: pixels.height, by: 2) {
            for x in stride(from: 0, to: pixels.width, by: 2) {
                let center = CGPoint(x: rect.minX + (CGFloat(x) + 0.5) / scale, y: rect.maxY - (CGFloat(y) + 0.5) / scale)
                guard !ignored(center), fixture.windowFrame.contains(center) else { continue }
                guard let expected = flatColor(center) else {
                    grays += 1
                    if !pixels.color(x: x, y: y).isGray { colored += 1 }
                    continue
                }
                guard flatColor(CGPoint(x: center.x - half, y: center.y - half)) == expected,
                      flatColor(CGPoint(x: center.x + half, y: center.y + half)) == expected
                else { continue }
                judged += 1
                if !pixels.color(x: x, y: y).matches(expected) { off["\(expected)", default: 0] += 1 }
            }
        }
        let offTotal = off.values.reduce(0, +)
        let observed = offTotal == 0 ? "all \(judged) match" : "\(offTotal) of \(judged) off: " + off.map { "\($0.value) where \($0.key)" }.sorted().joined(separator: ", ")
        check("\(label) every flat fixture pixel", expected: "all match within \(RGB.captureTolerance) per channel", observed: observed, judged > 0 && offTotal == 0)
        if grays > 0 {
            check("\(label) text and bar strips hold only grays", expected: "no colored pixel", observed: colored == 0 ? "all \(grays) gray" : "\(colored) of \(grays) colored", colored == 0)
        }

        for tile in tiles {
            let row = tile.rect.midY
            if tile.rect.minX > rect.minX + 8, tile.rect.minX < rect.maxX - 8, row > rect.minY + 4, row < rect.maxY - 4 {
                let y = pixel(CGPoint(x: tile.rect.minX, y: row)).y
                let expected = (tile.rect.minX - rect.minX) * scale
                let found = firstColumn(in: pixels, row: y, from: Int(expected) - 12, to: Int(expected) + 12) { $0.matches(tile.color) }
                check("\(label) left edge of \(tile.color)", expected: String(format: "x=%.1f px", expected), observed: found.map { "x=\($0) px" } ?? "not found", found.map { abs(Double($0) - expected) <= 1.5 } ?? false)
            }
            let column = tile.rect.midX
            if tile.rect.maxY < rect.maxY - 8, tile.rect.maxY > rect.minY + 8, column > rect.minX + 4, column < rect.maxX - 4 {
                let x = pixel(CGPoint(x: column, y: tile.rect.maxY)).x
                let expected = (rect.maxY - tile.rect.maxY) * scale
                let found = firstRow(in: pixels, column: x, from: Int(expected) - 12, to: Int(expected) + 12) { $0.matches(tile.color) }
                check("\(label) top edge of \(tile.color)", expected: String(format: "y=%.1f px", expected), observed: found.map { "y=\($0) px" } ?? "not found", found.map { abs(Double($0) - expected) <= 1.5 } ?? false)
            }
        }
    }

    private func firstColumn(in pixels: Pixels, row: Int, from: Int, to: Int, where matches: (RGB) -> Bool) -> Int? {
        let low = max(from, 0)
        return (low...max(low, min(to, pixels.width - 1))).first { matches(pixels.color(x: $0, y: row)) }
    }

    private func firstRow(in pixels: Pixels, column: Int, from: Int, to: Int, where matches: (RGB) -> Bool) -> Int? {
        let low = max(from, 0)
        return (low...max(low, min(to, pixels.height - 1))).first { matches(pixels.color(x: column, y: $0)) }
    }
}
#endif
