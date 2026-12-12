import CoreGraphics
import Foundation

/// One mark on a screenshot. Geometry is in the screenshot's point space (`Screenshot.pointSize`),
/// origin at the bottom-left, y up, the same orientation as a `CGContext`.
nonisolated struct Annotation: Identifiable, Equatable, Sendable {
    nonisolated enum Kind: Equatable, Sendable {
        case arrow(from: CGPoint, to: CGPoint)
        case line(from: CGPoint, to: CGPoint)
        case rectangle(CGRect)
        case filledRectangle(CGRect)
        case ellipse(CGRect)
        case pen([CGPoint])
        case highlighter([CGPoint])
        /// `origin` is the top-left corner of the first line; `size` is the font size.
        case text(String, origin: CGPoint, size: CGFloat)
        case counter(Int, center: CGPoint)
        case pixelate(CGRect)
        /// Dims everything outside the rect.
        case spotlight(CGRect)
    }

    let id: UUID
    let kind: Kind
    let color: AnnotationColor
    let strokeWidth: CGFloat

    init(id: UUID = UUID(), kind: Kind, color: AnnotationColor, strokeWidth: CGFloat) {
        self.id = id
        self.kind = kind
        self.color = color
        self.strokeWidth = strokeWidth
    }

    func with(kind: Kind) -> Annotation {
        Annotation(id: id, kind: kind, color: color, strokeWidth: strokeWidth)
    }

    func with(color: AnnotationColor) -> Annotation {
        Annotation(id: id, kind: kind, color: color, strokeWidth: strokeWidth)
    }

    /// Text scales its font with the stroke size so one control sizes every kind.
    func with(strokeSize: StrokeSize) -> Annotation {
        let resized = Annotation(id: id, kind: kind, color: color, strokeWidth: strokeSize.width)
        guard case let .text(string, origin, _) = kind else { return resized }
        return resized.with(kind: .text(string, origin: origin, size: strokeSize.textSize))
    }
}

nonisolated enum AnnotationColor: String, CaseIterable, Sendable {
    case red, orange, yellow, green, blue, black, white

    var cgColor: CGColor {
        switch self {
        case .red: CGColor(srgbRed: 1, green: 0.23, blue: 0.19, alpha: 1)
        case .orange: CGColor(srgbRed: 1, green: 0.58, blue: 0, alpha: 1)
        case .yellow: CGColor(srgbRed: 1, green: 0.8, blue: 0, alpha: 1)
        case .green: CGColor(srgbRed: 0.2, green: 0.78, blue: 0.35, alpha: 1)
        case .blue: CGColor(srgbRed: 0, green: 0.48, blue: 1, alpha: 1)
        case .black: CGColor(srgbRed: 0.07, green: 0.07, blue: 0.08, alpha: 1)
        case .white: CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
        }
    }

    /// Light enough that text on it, or an outline around it, needs dark ink.
    var isLight: Bool { self == .yellow || self == .white }

    /// The six swatches in the toolbar. The last one is the color that contrasts with the
    /// window's appearance, resolved when picked so exports never depend on appearance.
    static func palette(dark: Bool) -> [AnnotationColor] {
        [.red, .orange, .yellow, .green, .blue, dark ? .white : .black]
    }
}

nonisolated enum StrokeSize: Int, CaseIterable, Sendable {
    case small, medium, large

    var width: CGFloat {
        switch self {
        case .small: 3
        case .medium: 5
        case .large: 8
        }
    }

    var textSize: CGFloat {
        switch self {
        case .small: 20
        case .medium: 28
        case .large: 40
        }
    }

    init(width: CGFloat) {
        self = Self.allCases.min { abs($0.width - width) < abs($1.width - width) } ?? .medium
    }
}
