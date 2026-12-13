import CoreGraphics

/// Where the screenshot lands in the rendered output once crop and backdrop apply.
nonisolated struct MarkupLayout: Equatable, Sendable {
    /// The whole output, backdrop included, in points.
    let outputSize: CGSize
    /// The visible part of the screenshot, in output points.
    let contentFrame: CGRect
    /// Add to a screenshot point to get an output point.
    let imageOffset: CGVector

    init(markup: Markup, imageSize: CGSize) {
        let content = markup.crop ?? CGRect(origin: .zero, size: imageSize)
        let padding = markup.backdrop?.padding ?? 0
        outputSize = CGSize(width: content.width + padding * 2, height: content.height + padding * 2)
        contentFrame = CGRect(x: padding, y: padding, width: content.width, height: content.height)
        imageOffset = CGVector(dx: padding - content.minX, dy: padding - content.minY)
    }
}

/// The one drawing routine behind both the canvas and every export, so what the user sees
/// is exactly what they copy or save.
nonisolated enum MarkupRenderer {
    /// Draws into `context`, whose user space is output points (see `MarkupLayout`).
    /// `mosaic` is `Pixelator`'s version of `base`; without it pixelated areas draw a flat
    /// placeholder, never the readable original.
    static func draw(_ markup: Markup, base: CGImage, imageSize: CGSize, mosaic: CGImage?, in context: CGContext) {
        let layout = MarkupLayout(markup: markup, imageSize: imageSize)
        let imageRect = CGRect(origin: .zero, size: imageSize)
        context.saveGState()
        defer { context.restoreGState() }
        context.interpolationQuality = .high

        if let backdrop = markup.backdrop {
            drawGradient(backdrop.preset, size: layout.outputSize, in: context)
            if backdrop.shadow {
                AnnotationPainter.softShadow(context, offset: 12, blur: 40, alpha: 0.35)
            }
        }
        // A transparency layer makes the backdrop shadow follow the screenshot's own alpha,
        // so a window capture's transparent corners cast no square shadow.
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        let radius = markup.backdrop?.cornerRadius ?? 0
        context.addPath(CGPath(roundedRect: layout.contentFrame, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.clip()
        context.translateBy(x: layout.imageOffset.dx, y: layout.imageOffset.dy)
        context.draw(base, in: imageRect)

        for annotation in markup.annotations {
            guard case let .pixelate(rect) = annotation.kind else { continue }
            drawMosaic(mosaic, in: rect, imageRect: imageRect, in: context)
        }
        drawSpotlights(markup.annotations, imageRect: imageRect, in: context)
        for annotation in markup.annotations {
            AnnotationPainter.draw(annotation, in: context)
        }
        context.endTransparencyLayer()
    }

    /// The flattened image at the screenshot's native scale.
    static func render(_ markup: Markup, base: CGImage, scale: CGFloat, mosaic: CGImage?) -> CGImage? {
        let imageSize = CGSize(width: CGFloat(base.width) / scale, height: CGFloat(base.height) / scale)
        let layout = MarkupLayout(markup: markup, imageSize: imageSize)
        let width = Int((layout.outputSize.width * scale).rounded()), height = Int((layout.outputSize.height * scale).rounded())
        let space = base.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
        guard width > 0, height > 0, let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }
        context.scaleBy(x: scale, y: scale)
        draw(markup, base: base, imageSize: imageSize, mosaic: mosaic, in: context)
        return context.makeImage()
    }

    private static func drawGradient(_ preset: BackdropPreset, size: CGSize, in context: CGContext) {
        guard let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: preset.colors as CFArray, locations: [0, 1]) else { return }
        context.saveGState()
        defer { context.restoreGState() }
        context.clip(to: CGRect(origin: .zero, size: size))
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: size.height), end: CGPoint(x: size.width, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    /// The mosaic covers the whole image, so pixelated areas share one block grid and
    /// moving a rect never needs a new filter pass.
    private static func drawMosaic(_ mosaic: CGImage?, in rect: CGRect, imageRect: CGRect, in context: CGContext) {
        context.saveGState()
        context.clip(to: rect)
        if let mosaic {
            context.interpolationQuality = .none
            context.draw(mosaic, in: imageRect)
        } else {
            context.setFillColor(CGColor(gray: 0.5, alpha: 1))
            context.fill(rect)
        }
        context.restoreGState()
    }

    /// Everything outside the union of all spotlight rects dims once, however many overlap.
    private static func drawSpotlights(_ annotations: [Annotation], imageRect: CGRect, in context: CGContext) {
        let rects = annotations.compactMap { annotation -> CGRect? in
            guard case let .spotlight(rect) = annotation.kind else { return nil }
            return rect
        }
        guard !rects.isEmpty else { return }
        context.saveGState()
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        context.setFillColor(CGColor(gray: 0, alpha: 0.55))
        context.fill(imageRect)
        context.setBlendMode(.clear)
        for rect in rects {
            let radius = min(10, rect.width / 2, rect.height / 2)
            context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        }
        context.fillPath()
        context.endTransparencyLayer()
        context.restoreGState()
    }
}
