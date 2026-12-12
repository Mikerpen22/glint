import AppKit
import GlintCore
import SwiftUI

/// One drag on the canvas, from mouse down to mouse up. `base` is the markup before the
/// drag; each move previews a new markup derived from it, and mouse up commits one undo step.
enum CanvasGesture {
    case create(id: UUID, start: CGPoint, base: Markup)
    case freehand(id: UUID, points: [CGPoint], base: Markup)
    case move(original: Annotation, start: CGPoint, base: Markup)
    case reshape(original: Annotation, handle: AnnotationHandle, base: Markup)
    case crop(handle: RectHandle?, start: CGPoint, original: CGRect)
    case newCrop(start: CGPoint)

    var isCropping: Bool {
        switch self {
        case .crop, .newCrop: true
        default: false
        }
    }
}

extension CanvasView {
    override func mouseDown(with event: NSEvent) {
        let wasEditingText = model.editingTextID != nil
        window?.makeFirstResponder(self)
        model.endTextEditing()
        if wasEditingText, model.tool == .text { return }

        let geometry = geometry
        let point = geometry.image(convert(event.locationInWindow, from: nil))
        let tolerance = 6 / geometry.zoom

        if model.tool == .crop {
            gesture = cropGesture(at: point, geometry: geometry)
            return
        }
        if let selected = model.selectedAnnotation {
            let viewPoint = convert(event.locationInWindow, from: nil)
            if let (handle, _) = selected.handles.first(where: { geometry.view($0.1).distance(to: viewPoint) <= CanvasOverlay.handleReach }) {
                gesture = .reshape(original: selected, handle: handle, base: model.markup)
                return
            }
        }

        switch model.tool {
        case .select:
            let hit = model.markup.annotations.last { $0.contains(point, tolerance: tolerance) }
            model.select(hit?.id)
            guard let hit else { return }
            if event.clickCount == 2, case .text = hit.kind {
                model.editText(hit.id)
                return
            }
            gesture = .move(original: hit, start: point, base: model.markup)
        case .text:
            if let hit = model.markup.annotations.last(where: { $0.contains(point, tolerance: tolerance) }), case .text = hit.kind {
                model.editText(hit.id)
            } else {
                model.beginText(at: point)
            }
        default:
            if let selected = model.selectedAnnotation, selected.contains(point, tolerance: tolerance) {
                gesture = .move(original: selected, start: point, base: model.markup)
                return
            }
            model.select(nil)
            switch model.tool {
            case .counter:
                let counter = Annotation(
                    kind: .counter(model.markup.nextCounterNumber, center: point), color: model.color, strokeWidth: model.strokeSize.width
                )
                let placed = model.markup.adding(counter)
                model.setPreview(placed)
                gesture = .move(original: counter, start: point, base: placed)
            case .pen, .highlighter:
                gesture = .freehand(id: UUID(), points: [point], base: model.markup)
            default:
                gesture = .create(id: UUID(), start: point, base: model.markup)
            }
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let geometry = geometry
        let point = geometry.image(convert(event.locationInWindow, from: nil))
        let constrained = event.modifierFlags.contains(.shift)

        switch gesture {
        case let .create(id, start, base):
            model.setPreview(base.adding(shape(id: id, from: start, to: point, constrained: constrained)))
        case let .freehand(id, points, base):
            guard let last = points.last, last.distance(to: point) >= 1 / geometry.zoom else { return }
            let extended = points + [point]
            gesture = .freehand(id: id, points: extended, base: base)
            model.setPreview(base.adding(stroke(id: id, points: extended)))
        case let .move(original, start, base):
            model.setPreview(base.replacing(original.translated(by: CGVector(dx: point.x - start.x, dy: point.y - start.y))))
        case let .reshape(original, handle, base):
            model.setPreview(base.replacing(original.dragging(handle, to: point, constrained: constrained)))
        case let .crop(handle, start, original):
            if let handle {
                model.updateCropDraft(handle.dragging(original, to: point))
            } else {
                let bounds = model.imageBounds
                let dx = min(max(point.x - start.x, bounds.minX - original.minX), bounds.maxX - original.maxX)
                let dy = min(max(point.y - start.y, bounds.minY - original.minY), bounds.maxY - original.maxY)
                model.updateCropDraft(original.offsetBy(dx: dx, dy: dy))
            }
            needsDisplay = true
        case let .newCrop(start):
            model.updateCropDraft(constrained ? Constrain.square(from: start, to: point) : CGRect(corners: start, point))
            needsDisplay = true
        case nil:
            break
        }
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            gesture = nil
            needsDisplay = true
        }
        switch gesture {
        case let .create(id, _, _):
            // A click without a real drag draws nothing.
            guard let created = model.markup.annotation(id), created.bounds.width >= 4 || created.bounds.height >= 4 else {
                model.setPreview(nil)
                return
            }
            model.commitPreview(selecting: id)
        case let .freehand(id, _, _):
            model.commitPreview(selecting: id)
        case let .move(original, _, _), let .reshape(original, _, _):
            model.commitPreview(selecting: original.id)
        case .crop, .newCrop, nil:
            break
        }
    }

    override func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option])
        switch Int(event.keyCode) {
        case 53:
            if model.cropDraft != nil { animate { model.cancelCrop() } } else { model.select(nil) }
        case 36, 76:
            if model.cropDraft != nil {
                animate { model.applyCrop() }
            } else if let selected = model.selectedAnnotation, case .text = selected.kind {
                model.editText(selected.id)
            }
        case 51, 117:
            model.deleteSelection()
        case 123, 124, 125, 126:
            let step: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1
            let delta = [123: CGVector(dx: -step, dy: 0), 124: CGVector(dx: step, dy: 0), 125: CGVector(dx: 0, dy: -step), 126: CGVector(dx: 0, dy: step)]
            model.nudgeSelection(by: delta[Int(event.keyCode)] ?? .zero)
        default:
            guard modifiers.isEmpty, let key = event.charactersIgnoringModifiers?.lowercased().first, let tool = Tool(key: key) else {
                return super.keyDown(with: event)
            }
            animate { model.selectTool(tool) }
        }
    }

    /// The window has no menu bar to route shortcuts through, so the canvas handles them.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.window === window, event.modifierFlags.contains(.command), let key = event.charactersIgnoringModifiers?.lowercased() else {
            return super.performKeyEquivalent(with: event)
        }
        let shift = event.modifierFlags.contains(.shift)
        if model.editingTextID != nil, let action = Self.textActions[key] {
            return NSApp.sendAction(action, to: nil, from: self)
        }
        switch key {
        case "z": shift ? model.redo() : model.undo()
        case "c": model.copy()
        case "s": model.save()
        case "w": window?.performClose(nil)
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }

    private static let textActions: [String: Selector] = [
        "a": #selector(NSText.selectAll(_:)), "c": #selector(NSText.copy(_:)),
        "v": #selector(NSText.paste(_:)), "x": #selector(NSText.cut(_:)),
    ]

    private func animate(_ change: () -> Void) {
        withAnimation(Motion.standard, change)
    }

    private func cropGesture(at point: CGPoint, geometry: CanvasGeometry) -> CanvasGesture {
        let draft = model.cropDraft ?? model.imageBounds
        let viewPoint = geometry.view(point)
        let viewDraft = geometry.view(draft).insetBy(dx: -2, dy: -2)
        if let handle = (RectHandle.corners + RectHandle.edges).first(where: { $0.point(on: viewDraft).distance(to: viewPoint) <= CanvasOverlay.handleReach * 1.5 }) {
            return .crop(handle: handle, start: point, original: draft)
        }
        return draft.contains(point) ? .crop(handle: nil, start: point, original: draft) : .newCrop(start: point)
    }

    private func shape(id: UUID, from start: CGPoint, to end: CGPoint, constrained: Bool) -> Annotation {
        let tip = constrained ? Constrain.angle(from: start, to: end) : end
        let rect = constrained ? Constrain.square(from: start, to: end) : CGRect(corners: start, end)
        let kind: Annotation.Kind = switch model.tool {
        case .line: .line(from: start, to: tip)
        case .rectangle: model.fillsRectangles ? .filledRectangle(rect) : .rectangle(rect)
        case .ellipse: .ellipse(rect)
        case .pixelate: .pixelate(rect)
        case .spotlight: .spotlight(rect)
        default: .arrow(from: start, to: tip)
        }
        return Annotation(id: id, kind: kind, color: model.color, strokeWidth: model.strokeSize.width)
    }

    private func stroke(id: UUID, points: [CGPoint]) -> Annotation {
        let kind: Annotation.Kind = model.tool == .highlighter ? .highlighter(points) : .pen(points)
        return Annotation(id: id, kind: kind, color: model.color, strokeWidth: model.strokeSize.width)
    }
}
