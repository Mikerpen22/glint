// The verification fixture: a window with a known test pattern that Glint captures for real.
// Writes its spec as JSON to the path in argv[1] and quits after argv[2] seconds.
import AppKit

struct Tile: Codable { let x, y, w, h: Double; let r, g, b: Int }
struct Spec: Codable {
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
}

let size = CGSize(width: 680, height: 440)
let palette: [(Int, Int, Int)] = [
    (220, 40, 40), (40, 180, 60), (40, 80, 220), (230, 200, 40), (200, 50, 200), (40, 190, 200),
    (250, 170, 170), (170, 240, 180), (170, 190, 250), (250, 240, 170), (240, 170, 240), (110, 110, 30),
]
let tiles: [Tile] = (0..<12).map { index in
    let column = Double(index % 6), row = Double(index / 6)
    let color = palette[index]
    return Tile(x: 30 + column * 104, y: 222 + (1 - row) * 100, w: 100, h: 96, r: color.0, g: color.1, b: color.2)
}
let background = [128, 128, 128], backingColor = [0, 0, 0], stripColor = [30, 30, 30], barColor = [255, 255, 255]
let backingRect = CGRect(x: 26, y: 218, width: 628, height: 204)
let textRect = CGRect(x: 20, y: 100, width: 640, height: 110)
let textLines = ["Glint verify 2026", "螢幕截圖驗證"]
let motionRect = CGRect(x: 20, y: 20, width: 640, height: 60)
let barWidth = 24.0, barSpeed = 160.0
let epoch = Date().timeIntervalSince1970

func srgb(_ r: Int, _ g: Int, _ b: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
}

func srgb(_ rgb: [Int]) -> NSColor { srgb(rgb[0], rgb[1], rgb[2]) }

func numbers(_ rect: CGRect) -> [Double] { [rect.minX, rect.minY, rect.width, rect.height] }

final class PatternView: NSView {
    override var isFlipped: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        srgb(background).setFill()
        bounds.fill()
        srgb(backingColor).setFill()
        backingRect.fill()
        for tile in tiles {
            srgb(tile.r, tile.g, tile.b).setFill()
            CGRect(x: tile.x, y: tile.y, width: tile.w, height: tile.h).fill()
        }
        srgb(255, 255, 255).setFill()
        textRect.fill()
        let font = NSFont.systemFont(ofSize: 36, weight: .semibold)
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: srgb(0, 0, 0)]
        (textLines[0] as NSString).draw(at: CGPoint(x: 40, y: 158), withAttributes: attributes)
        (textLines[1] as NSString).draw(at: CGPoint(x: 40, y: 108), withAttributes: attributes)
        srgb(stripColor).setFill()
        motionRect.fill()
        let travel = motionRect.width - barWidth
        let offset = ((Date().timeIntervalSince1970 - epoch) * barSpeed).truncatingRemainder(dividingBy: travel)
        srgb(barColor).setFill()
        CGRect(x: motionRect.minX + offset, y: motionRect.minY, width: barWidth, height: motionRect.height).fill()
    }
}

final class Delegate: NSObject, NSApplicationDelegate {
    var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let screen = NSScreen.screens[0]
        let origin = CGPoint(x: (screen.frame.midX - size.width / 2).rounded(), y: (screen.frame.midY - size.height / 2).rounded())
        let window = NSWindow(contentRect: CGRect(origin: origin, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.title = "Glint Fixture"
        window.hasShadow = false
        window.isOpaque = true
        let view = PatternView(frame: CGRect(origin: .zero, size: size))
        window.contentView = view
        window.orderFrontRegardless()
        DistributedNotificationCenter.default().addObserver(forName: .init("io.github.mikerpen22.glint.verify.raise"), object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { window.orderFrontRegardless() }
        }
        self.window = window
        Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { _ in
            MainActor.assumeIsolated { view.setNeedsDisplay(motionRect) }
        }
        let frame = window.frame
        let spec = Spec(
            windowID: window.windowNumber,
            frame: numbers(frame), scale: window.backingScaleFactor, tiles: tiles,
            background: background, backingRect: numbers(backingRect), backingColor: backingColor,
            textRect: numbers(textRect), textLines: textLines, motionRect: numbers(motionRect),
            stripColor: stripColor, barColor: barColor, barWidth: barWidth, barSpeed: barSpeed
        )
        let data = try! JSONEncoder().encode(spec)
        try! data.write(to: URL(fileURLWithPath: CommandLine.arguments[1]), options: .atomic)
    }
}

let lifetime = CommandLine.arguments.count > 2 ? Double(CommandLine.arguments[2]) ?? 120 : 120
let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
DispatchQueue.main.asyncAfter(deadline: .now() + lifetime) { exit(0) }
app.run()
