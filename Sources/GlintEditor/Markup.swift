import CoreGraphics
import Foundation

/// Everything the user did to a screenshot. The base image never changes; exporting draws
/// a `Markup` over it.
nonisolated struct Markup: Equatable, Sendable {
    /// Back to front.
    let annotations: [Annotation]
    /// In screenshot points. Nil shows the whole image.
    let crop: CGRect?
    let backdrop: Backdrop?

    init(annotations: [Annotation] = [], crop: CGRect? = nil, backdrop: Backdrop? = nil) {
        self.annotations = annotations
        self.crop = crop
        self.backdrop = backdrop
    }

    static let empty = Markup()

    func annotation(_ id: UUID?) -> Annotation? {
        annotations.first { $0.id == id }
    }

    func adding(_ annotation: Annotation) -> Markup {
        Markup(annotations: annotations + [annotation], crop: crop, backdrop: backdrop)
    }

    /// Swaps in the annotation with the same id, keeping its place in the stack.
    func replacing(_ annotation: Annotation) -> Markup {
        Markup(annotations: annotations.map { $0.id == annotation.id ? annotation : $0 }, crop: crop, backdrop: backdrop)
    }

    func removing(_ id: UUID) -> Markup {
        Markup(annotations: annotations.filter { $0.id != id }, crop: crop, backdrop: backdrop)
    }

    func with(crop: CGRect?) -> Markup {
        Markup(annotations: annotations, crop: crop, backdrop: backdrop)
    }

    func with(backdrop: Backdrop?) -> Markup {
        Markup(annotations: annotations, crop: crop, backdrop: backdrop)
    }

    /// Counters continue from the highest number present, so deleting a middle step never
    /// produces a duplicate.
    var nextCounterNumber: Int {
        let numbers = annotations.compactMap { annotation -> Int? in
            guard case let .counter(number, _) = annotation.kind else { return nil }
            return number
        }
        return (numbers.max() ?? 0) + 1
    }
}

/// The gradient, padding, rounded corners and shadow that frame an exported screenshot.
nonisolated struct Backdrop: Equatable, Sendable {
    let preset: BackdropPreset
    /// Points around the screenshot.
    let padding: CGFloat
    /// Corner radius applied to the screenshot, in points.
    let cornerRadius: CGFloat
    let shadow: Bool

    static let paddingRange: ClosedRange<CGFloat> = 16...160

    init(preset: BackdropPreset = .sky, padding: CGFloat = 64, cornerRadius: CGFloat = 12, shadow: Bool = true) {
        self.preset = preset
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.shadow = shadow
    }

    func with(preset: BackdropPreset) -> Backdrop {
        Backdrop(preset: preset, padding: padding, cornerRadius: cornerRadius, shadow: shadow)
    }

    func with(padding: CGFloat) -> Backdrop {
        Backdrop(preset: preset, padding: padding, cornerRadius: cornerRadius, shadow: shadow)
    }

    func with(shadow: Bool) -> Backdrop {
        Backdrop(preset: preset, padding: padding, cornerRadius: cornerRadius, shadow: shadow)
    }
}

nonisolated enum BackdropPreset: String, CaseIterable, Sendable {
    case sky, peach, mint, lavender, sand, graphite

    /// Top-left to bottom-right.
    var colors: [CGColor] {
        switch self {
        case .sky: [Self.rgb(0.45, 0.72, 1), Self.rgb(0.36, 0.42, 0.96)]
        case .peach: [Self.rgb(1, 0.78, 0.58), Self.rgb(0.96, 0.44, 0.52)]
        case .mint: [Self.rgb(0.62, 0.93, 0.78), Self.rgb(0.2, 0.66, 0.74)]
        case .lavender: [Self.rgb(0.86, 0.74, 1), Self.rgb(0.52, 0.4, 0.9)]
        case .sand: [Self.rgb(0.97, 0.92, 0.84), Self.rgb(0.84, 0.74, 0.62)]
        case .graphite: [Self.rgb(0.36, 0.38, 0.42), Self.rgb(0.1, 0.11, 0.13)]
        }
    }

    private static func rgb(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> CGColor {
        CGColor(srgbRed: red, green: green, blue: blue, alpha: 1)
    }
}

/// Undo history as snapshots: every edit pushes a whole `Markup`, so undo is just stepping
/// back to the previous value.
nonisolated struct History: Equatable, Sendable {
    let past: [Markup]
    let present: Markup
    let future: [Markup]

    init(_ present: Markup = .empty) {
        self.init(past: [], present: present, future: [])
    }

    private init(past: [Markup], present: Markup, future: [Markup]) {
        self.past = past
        self.present = present
        self.future = future
    }

    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }

    /// A new edit. Pushing the current value again is a no-op so empty gestures leave no
    /// undo step behind.
    func pushing(_ markup: Markup) -> History {
        guard markup != present else { return self }
        return History(past: past + [present], present: markup, future: [])
    }

    func undone() -> History {
        guard let previous = past.last else { return self }
        return History(past: past.dropLast(), present: previous, future: [present] + future)
    }

    func redone() -> History {
        guard let next = future.first else { return self }
        return History(past: past + [present], present: next, future: Array(future.dropFirst()))
    }
}
