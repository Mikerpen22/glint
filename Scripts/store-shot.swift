// Composes one 2880×1800 App Store screenshot.
//   swift Scripts/store-shot.swift <out.png> <desktop.png> <leading|center|trailing> [window.png]
// The desktop is scaled to fill the frame and cropped from the given side, and from the bottom
// so the menu bar stays. A window snap, if given, is drawn centered at the same scale with a
// window shadow, as it would sit on screen. The PNG has no alpha channel.
import AppKit

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("store-shot: \(message)\n".utf8))
    exit(1)
}

func pixelSize(_ image: NSImage) -> CGSize {
    image.representations.first.map { CGSize(width: $0.pixelsWide, height: $0.pixelsHigh) } ?? image.size
}

let args = CommandLine.arguments
guard args.count == 4 || args.count == 5 else {
    fail("usage: store-shot.swift <out.png> <desktop.png> <leading|center|trailing> [window.png]")
}
guard let desktop = NSImage(contentsOfFile: args[2]) else { fail("can't read \(args[2])") }
let window = args.count == 5 ? NSImage(contentsOfFile: args[4]) : nil
if args.count == 5, window == nil { fail("can't read \(args[4])") }

let canvas = CGSize(width: 2880, height: 1800)
let source = pixelSize(desktop)
let scale = max(canvas.width / source.width, canvas.height / source.height)
guard scale <= 1 else { fail("\(args[2]) is \(Int(source.width))×\(Int(source.height)); it needs at least 2880×1800 pixels") }
let drawn = CGSize(width: source.width * scale, height: source.height * scale)
let spare = drawn.width - canvas.width
let x: CGFloat = switch args[3] {
case "leading": 0
case "center": -spare / 2
case "trailing": -spare
default: fail("the side must be leading, center or trailing, not \(args[3])")
}

let context = CGContext(
    data: nil, width: Int(canvas.width), height: Int(canvas.height), bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
)!
NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
desktop.draw(in: CGRect(x: x, y: canvas.height - drawn.height, width: drawn.width, height: drawn.height))
if let window {
    let pixels = pixelSize(window)
    let size = CGSize(width: pixels.width * scale, height: pixels.height * scale)
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.4)
    shadow.shadowBlurRadius = 60
    shadow.shadowOffset = CGSize(width: 0, height: -24)
    shadow.set()
    window.draw(in: CGRect(x: (canvas.width - size.width) / 2, y: (canvas.height - size.height) / 2, width: size.width, height: size.height))
}
guard let image = context.makeImage(),
      let file = CGImageDestinationCreateWithURL(URL(fileURLWithPath: args[1]) as CFURL, "public.png" as CFString, 1, nil)
else { fail("can't write \(args[1])") }
CGImageDestinationAddImage(file, image, nil)
guard CGImageDestinationFinalize(file) else { fail("can't write \(args[1])") }
