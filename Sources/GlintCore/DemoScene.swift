import AppKit

/// A synthetic desktop with three app windows. Demos, tests and screenshots of Glint's own
/// UI run against it, so every surface works without Screen Recording permission and without
/// putting anyone's real screen in a fixture.
public enum DemoScene {
    public struct Scene: Sendable {
        public let display: FrozenDisplay
        /// Front to back, in AppKit global points.
        public let windows: [WindowTarget]
    }

    /// Covers `screen` at its real size and scale.
    public static func make(on screen: NSScreen? = NSScreen.main) -> Scene {
        make(frame: screen?.frame ?? CGRect(x: 0, y: 0, width: 1512, height: 982), scale: screen?.backingScaleFactor ?? 2)
    }

    public static func make(frame: CGRect, scale: CGFloat) -> Scene {
        let size = frame.size
        let context = CGContext(
            data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
        )!
        context.scaleBy(x: scale, y: scale)
        let previous = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        defer { NSGraphicsContext.current = previous }

        drawWallpaper(in: context, size: size)
        let windows = windowSpecs(for: size)
        for window in windows.reversed() {
            drawWindow(window, in: context)
        }
        drawMenuBar(in: context, size: size)

        let display = FrozenDisplay(id: 0, frame: frame, image: context.makeImage()!)
        let targets = windows.enumerated().map { index, window in
            WindowTarget(
                id: CGWindowID(index + 1), frame: window.frame.offsetBy(dx: frame.minX, dy: frame.minY),
                appName: window.title, title: window.title
            )
        }
        return Scene(display: display, windows: targets)
    }

    /// The front window plus a little desktop around it, for editor and preview demos.
    public static func screenshot(on screen: NSScreen? = NSScreen.main) -> Screenshot {
        let scene = make(on: screen)
        let area = scene.windows[0].frame.insetBy(dx: -48, dy: -40)
        return Screenshot(image: scene.display.crop(area)!, scale: scene.display.scale)
    }

    /// Covers `screen` with the synthetic desktop at `level`, so snapshots of Glint's UI never
    /// contain anyone's real screen. The windows ignore the mouse, so the person using this Mac
    /// can keep working. `coversSystemBars` also hides the real menu bar, its status items and the Dock.
    public static func backdrop(on screen: NSScreen, level: NSWindow.Level, coversSystemBars: Bool = false) -> [NSWindow] {
        let display = make(on: screen).display
        let aboveSystemBars = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        let bars = coversSystemBars ? systemBars(frame: screen.frame, visible: screen.visibleFrame) : []
        let regions = [(screen.frame, level)] + bars.map { ($0, aboveSystemBars) }
        return regions.compactMap { frame, level in
            display.crop(frame).map { image in
                let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
                window.level = level
                window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
                window.ignoresMouseEvents = true
                window.isReleasedWhenClosed = false
                window.contentView = NSImageView(image: NSImage(cgImage: image, size: frame.size))
                window.orderFrontRegardless()
                return window
            }
        }
    }

    /// The strips of `frame` outside `visible`: the menu bar on top, and the Dock on whichever side
    /// it sits when it isn't hidden.
    static func systemBars(frame: CGRect, visible: CGRect) -> [CGRect] {
        [
            CGRect(x: frame.minX, y: visible.maxY, width: frame.width, height: frame.maxY - visible.maxY),
            CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: visible.minY - frame.minY),
            CGRect(x: frame.minX, y: visible.minY, width: visible.minX - frame.minX, height: visible.height),
            CGRect(x: visible.maxX, y: visible.minY, width: frame.maxX - visible.maxX, height: visible.height),
        ].filter { $0.width > 0 && $0.height > 0 }
    }

    private struct WindowSpec {
        let title: String
        let frame: CGRect
        let dark: Bool
        let body: Body
    }

    private enum Body {
        case prose
        case code
        case chart
    }

    private static func windowSpecs(for size: CGSize) -> [WindowSpec] {
        let w = size.width, h = size.height
        return [
            WindowSpec(title: "Charts", frame: CGRect(x: w * 0.56, y: h * 0.14, width: w * 0.32, height: h * 0.42), dark: false, body: .chart),
            WindowSpec(title: "Editor", frame: CGRect(x: w * 0.34, y: h * 0.34, width: w * 0.38, height: h * 0.48), dark: true, body: .code),
            WindowSpec(title: "Notes", frame: CGRect(x: w * 0.07, y: h * 0.16, width: w * 0.36, height: h * 0.62), dark: false, body: .prose),
        ]
    }

    /// App Store art puts captures on an orange canvas, where the purple wallpaper (and the glass
    /// that picks it up) clashes. `Scripts/store-shots.sh` sets this for a dark, warm desktop.
    private static let isStorePalette: Bool = {
        #if DEBUG
        ProcessInfo.processInfo.environment["GLINT_DEMO_PALETTE"] == "store"
        #else
        false
        #endif
    }()

    private static func drawWallpaper(in context: CGContext, size: CGSize) {
        let colors = (isStorePalette ? [
            CGColor(srgbRed: 0.40, green: 0.17, blue: 0.06, alpha: 1),
            CGColor(srgbRed: 0.14, green: 0.07, blue: 0.05, alpha: 1),
            CGColor(srgbRed: 0.05, green: 0.04, blue: 0.04, alpha: 1),
        ] : [
            CGColor(srgbRed: 0.98, green: 0.55, blue: 0.33, alpha: 1),
            CGColor(srgbRed: 0.55, green: 0.32, blue: 0.75, alpha: 1),
            CGColor(srgbRed: 0.10, green: 0.20, blue: 0.52, alpha: 1),
        ]) as CFArray
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 0.55, 1])!
        context.drawLinearGradient(
            gradient, start: .zero, end: CGPoint(x: size.width * 0.3, y: size.height),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }

    private static func drawMenuBar(in context: CGContext, size: CGSize) {
        context.setFillColor(CGColor(gray: 1, alpha: 0.28))
        context.fill(CGRect(x: 0, y: size.height - 30, width: size.width, height: 30))
        let items = ["Finder", "File", "Edit", "View", "Go", "Window", "Help"]
        var x: CGFloat = 46
        for (index, item) in items.enumerated() {
            let text = NSAttributedString(string: item, attributes: [
                .font: NSFont.systemFont(ofSize: 13, weight: index == 0 ? .bold : .regular),
                .foregroundColor: NSColor.white,
            ])
            text.draw(at: CGPoint(x: x, y: size.height - 22))
            x += text.size().width + 20
        }
    }

    private static func drawWindow(_ window: WindowSpec, in context: CGContext) {
        let frame = window.frame
        let shape = CGPath(roundedRect: frame, cornerWidth: 16, cornerHeight: 16, transform: nil)

        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -18), blur: 50, color: CGColor(gray: 0, alpha: 0.45))
        context.addPath(shape)
        context.setFillColor(window.dark ? CGColor(srgbRed: 0.12, green: 0.12, blue: 0.14, alpha: 1) : CGColor(gray: 0.99, alpha: 1))
        context.fillPath()
        context.restoreGState()

        context.saveGState()
        context.addPath(shape)
        context.clip()
        let titleBar = CGRect(x: frame.minX, y: frame.maxY - 44, width: frame.width, height: 44)
        context.setFillColor(window.dark ? CGColor(srgbRed: 0.17, green: 0.17, blue: 0.19, alpha: 1) : CGColor(gray: 0.95, alpha: 1))
        context.fill(titleBar)
        let lights = [
            CGColor(srgbRed: 1, green: 0.37, blue: 0.34, alpha: 1),
            CGColor(srgbRed: 1, green: 0.74, blue: 0.18, alpha: 1),
            CGColor(srgbRed: 0.16, green: 0.79, blue: 0.25, alpha: 1),
        ]
        for (index, color) in lights.enumerated() {
            context.setFillColor(color)
            context.fillEllipse(in: CGRect(x: frame.minX + 18 + CGFloat(index) * 20, y: titleBar.midY - 6, width: 12, height: 12))
        }
        let title = NSAttributedString(string: window.title, attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: window.dark ? NSColor(white: 0.85, alpha: 1) : NSColor(white: 0.25, alpha: 1),
        ])
        title.draw(at: CGPoint(x: titleBar.midX - title.size().width / 2, y: titleBar.midY - 8))

        let content = CGRect(x: frame.minX + 28, y: frame.minY + 24, width: frame.width - 56, height: frame.height - 92)
        switch window.body {
        case .prose: drawProse(in: content)
        case .code: drawCode(in: content)
        case .chart: drawChart(in: context, rect: content)
        }
        context.restoreGState()
    }

    private static func drawProse(in rect: CGRect) {
        let heading = NSAttributedString(string: "Launch checklist\n", attributes: [
            .font: NSFont.systemFont(ofSize: 26, weight: .bold), .foregroundColor: NSColor(white: 0.1, alpha: 1),
        ])
        let body = NSAttributedString(string: """
        Ship the capture bubble before the weekly review.
        Every screenshot keeps its Retina pixels.
        Recordings export as MP4 or GIF in one click.

        Open questions
        1. Should the preview card stay until dismissed?
        2. Which background presets feel the most native?
        3. Do step counters need more than three colors?
        """, attributes: [
            .font: NSFont.systemFont(ofSize: 16), .foregroundColor: NSColor(white: 0.25, alpha: 1),
            .paragraphStyle: { let style = NSMutableParagraphStyle(); style.lineSpacing = 7; return style }(),
        ])
        let text = NSMutableAttributedString(attributedString: heading)
        text.append(body)
        text.draw(in: rect)
    }

    private static func drawCode(in rect: CGRect) {
        let font = NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
        let lines: [(String, NSColor)] = [
            ("struct Capture: Identifiable {", NSColor(srgbRed: 0.99, green: 0.47, blue: 0.66, alpha: 1)),
            ("    let id = UUID()", NSColor(white: 0.85, alpha: 1)),
            ("    let image: CGImage", NSColor(white: 0.85, alpha: 1)),
            ("    let scale: CGFloat", NSColor(white: 0.85, alpha: 1)),
            ("}", NSColor(srgbRed: 0.99, green: 0.47, blue: 0.66, alpha: 1)),
            ("", .white),
            ("func freeze() async throws {", NSColor(srgbRed: 0.40, green: 0.75, blue: 1, alpha: 1)),
            ("    // grab every display at native scale", NSColor(white: 0.5, alpha: 1)),
            ("    let shots = try await capture()", NSColor(white: 0.85, alpha: 1)),
            ("    overlay.present(shots)", NSColor(white: 0.85, alpha: 1)),
            ("}", NSColor(srgbRed: 0.40, green: 0.75, blue: 1, alpha: 1)),
        ]
        let text = NSMutableAttributedString()
        for (line, color) in lines {
            text.append(NSAttributedString(string: line + "\n", attributes: [.font: font, .foregroundColor: color]))
        }
        text.draw(in: rect)
    }

    private static func drawChart(in context: CGContext, rect: CGRect) {
        let label = NSAttributedString(string: "Weekly captures", attributes: [
            .font: NSFont.systemFont(ofSize: 18, weight: .semibold), .foregroundColor: NSColor(white: 0.15, alpha: 1),
        ])
        label.draw(at: CGPoint(x: rect.minX, y: rect.maxY - 24))
        let values: [CGFloat] = [0.35, 0.52, 0.44, 0.71, 0.63, 0.88, 0.76]
        let barWidth = rect.width / CGFloat(values.count) * 0.6
        let chartHeight = rect.height - 56
        for (index, value) in values.enumerated() {
            let x = rect.minX + CGFloat(index) * rect.width / CGFloat(values.count)
            let bar = CGRect(x: x, y: rect.minY, width: barWidth, height: chartHeight * value)
            let tint = isStorePalette ? CGColor(srgbRed: 1, green: 0.58, blue: 0, alpha: 1) : CGColor(srgbRed: 0, green: 0.48, blue: 1, alpha: 1)
            context.setFillColor(tint.copy(alpha: index == 5 ? 1 : 0.35) ?? tint)
            context.addPath(CGPath(roundedRect: bar, cornerWidth: 6, cornerHeight: 6, transform: nil))
            context.fillPath()
        }
    }
}
