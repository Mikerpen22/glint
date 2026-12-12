import AppKit
import GlintCore

/// Demo states for `Glint --demo editor:<state>`, used to screenshot this module's UI
/// against `DemoScene`. Returns false for an unknown state.
public enum EditorDemo {
    public static func present(_ state: String, preferences: Preferences) -> Bool {
        let screenshot = DemoScene.screenshot()
        let markup = sampleMarkup(for: screenshot.pointSize)
        let configure: ((EditorModel) -> Void)? = switch state {
        case "empty": { _ in }
        case "annotated": { model in
            model.commit(markup)
            model.select(markup.annotations.first { if case .rectangle = $0.kind { true } else { false } }?.id)
        }
        case "backdrop": { model in
            model.commit(markup.with(backdrop: Backdrop(preset: .sky)))
        }
        case "backdrop-picker": { model in
            model.commit(markup.with(backdrop: Backdrop(preset: .sky)))
            Task {
                try? await Task.sleep(for: .seconds(1))
                model.isBackdropPickerShown = true
            }
        }
        case "text": { model in
            model.commit(markup)
            if let text = markup.annotations.first(where: { if case .text = $0.kind { true } else { false } }) {
                model.editText(text.id)
            }
        }
        case "crop": { model in
            model.commit(markup)
            model.selectTool(.crop)
            model.updateCropDraft(CGRect(origin: .zero, size: screenshot.pointSize).insetBy(dx: 30, dy: 26).offsetBy(dx: 10, dy: -6))
        }
        default: nil
        }
        guard let configure else { return false }
        let controller = EditorWindowController.show(screenshot, preferences: preferences) { _ in }
        configure(controller.model)
        return true
    }

    /// One of every annotation kind, laid out over the Charts window that
    /// `DemoScene.screenshot()` frames with a 48 × 40 point margin.
    private static func sampleMarkup(for size: CGSize) -> Markup {
        let window = CGRect(x: 48, y: 40, width: size.width - 96, height: size.height - 80)
        let content = CGRect(x: window.minX + 28, y: window.minY + 24, width: window.width - 56, height: window.height - 92)
        let slot = content.width / 7
        let bars = [0.35, 0.52, 0.44, 0.71, 0.63, 0.88, 0.76].enumerated().map { index, value in
            CGRect(x: content.minX + CGFloat(index) * slot, y: content.minY, width: slot * 0.6, height: (content.height - 56) * value)
        }
        let best = bars[5]
        let tail = CGPoint(x: best.minX - 96, y: best.maxY + 34)
        let title = CGPoint(x: window.midX, y: window.maxY - 22)

        let kinds: [(Annotation.Kind, AnnotationColor, StrokeSize)] = [
            (.arrow(from: tail, to: CGPoint(x: best.minX - 14, y: best.maxY - 2)), .red, .medium),
            (.spotlight(window), .red, .medium),
            (.pixelate(CGRect(x: content.minX - 6, y: content.maxY - 32, width: 168, height: 34)), .red, .medium),
            (.rectangle(best.insetBy(dx: -9, dy: -9)), .red, .medium),
            (.highlighter([CGPoint(x: title.x - 30, y: title.y), CGPoint(x: title.x + 30, y: title.y)]), .yellow, .medium),
            (.ellipse(CGRect(x: bars[6].midX - slot * 0.5, y: bars[6].maxY - 16, width: slot, height: 32)), .blue, .medium),
            (.line(from: CGPoint(x: content.minX, y: content.minY - 7), to: CGPoint(x: bars[6].maxX, y: content.minY - 7)), .green, .small),
            (.pen(stride(from: 0.15, through: 1.05, by: 0.05).map { turn in
                CGPoint(x: window.minX + 44 + cos(turn * .pi * 2) * 42, y: title.y + sin(turn * .pi * 2) * 15)
            }), .orange, .small),
            (.filledRectangle(CGRect(x: window.maxX - 112, y: title.y - 11, width: 90, height: 22)), .black, .medium),
            (.text("Best week", origin: CGPoint(x: tail.x - 150, y: tail.y + 18), size: StrokeSize.medium.textSize), .red, .medium),
            (.counter(1, center: CGPoint(x: bars[0].midX, y: bars[0].maxY + 26)), .blue, .medium),
            (.counter(2, center: CGPoint(x: bars[3].midX, y: bars[3].maxY + 26)), .blue, .medium),
        ]
        return Markup(annotations: kinds.map { Annotation(kind: $0.0, color: $0.1, strokeWidth: $0.2.width) })
    }
}
