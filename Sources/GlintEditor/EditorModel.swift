import AppKit
import GlintCore
import Observation

/// The state of one editor window. Edits replace `history` with a new value; an in-flight
/// gesture or text edit lives in `preview` until it commits as one undo step.
@Observable
final class EditorModel {
    enum Feedback: Equatable {
        case copied, saved, copyFailed, saveFailed
    }

    let screenshot: Screenshot
    private(set) var fileURL: URL?
    private(set) var history = History()
    private(set) var preview: Markup?
    private(set) var tool = Tool.arrow
    private(set) var color = AnnotationColor.red
    private(set) var strokeSize = StrokeSize.medium
    private(set) var fillsRectangles = false
    private(set) var selection: UUID?
    private(set) var editingTextID: UUID?
    /// The crop being adjusted while the crop tool is active.
    private(set) var cropDraft: CGRect?
    private(set) var mosaic: CGImage?
    private(set) var feedback: Feedback?
    var isBackdropPickerShown = false

    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let pasteboard: NSPasteboard
    @ObservationIgnored private let onUpdate: (Screenshot) -> Void
    @ObservationIgnored private var toolBeforeCrop = Tool.arrow
    /// The last background settings, restored when the background is turned back on.
    @ObservationIgnored private(set) var lastBackdrop = Backdrop()
    @ObservationIgnored private var feedbackReset: Task<Void, Never>?

    init(
        screenshot: Screenshot,
        preferences: Preferences,
        pasteboard: NSPasteboard = .general,
        onUpdate: @escaping (Screenshot) -> Void
    ) {
        self.screenshot = screenshot
        self.preferences = preferences
        self.pasteboard = pasteboard
        self.onUpdate = onUpdate
        fileURL = screenshot.fileURL
    }

    var markup: Markup { preview ?? history.present }

    /// What the canvas shows: the whole uncropped image while cropping, so the user can see
    /// what they are cutting away.
    var canvasMarkup: Markup {
        cropDraft == nil ? markup : markup.with(crop: nil).with(backdrop: nil)
    }

    var imageBounds: CGRect { CGRect(origin: .zero, size: screenshot.pointSize) }
    var selectedAnnotation: Annotation? { markup.annotation(selection) }
    var canUndo: Bool { history.canUndo && preview == nil }
    var canRedo: Bool { history.canRedo && preview == nil }

    /// True when the fill control applies: drawing rectangles, or one is selected.
    var showsFillControl: Bool {
        switch selectedAnnotation?.kind {
        case .rectangle, .filledRectangle: true
        default: tool == .rectangle
        }
    }

    func loadMosaic() async {
        mosaic = await Pixelator.makeMosaic(of: screenshot.image, scale: screenshot.scale)
    }

    // MARK: Tools and styles

    func selectTool(_ newTool: Tool) {
        endTextEditing()
        if tool == .crop, newTool != .crop { applyCrop() }
        if newTool != .select { selection = nil }
        if newTool == .crop, tool != .crop {
            toolBeforeCrop = tool
            cropDraft = markup.crop ?? imageBounds
        }
        tool = newTool
    }

    func setColor(_ newColor: AnnotationColor) {
        color = newColor
        updateSelection { $0.with(color: newColor) }
    }

    func setStrokeSize(_ size: StrokeSize) {
        strokeSize = size
        updateSelection { $0.with(strokeSize: size) }
    }

    func setFillsRectangles(_ fills: Bool) {
        fillsRectangles = fills
        updateSelection { annotation in
            switch annotation.kind {
            case let .rectangle(rect), let .filledRectangle(rect): annotation.with(kind: fills ? .filledRectangle(rect) : .rectangle(rect))
            default: annotation
            }
        }
    }

    /// Selecting adopts the annotation's style, so the toolbar shows what it looks like.
    func select(_ id: UUID?) {
        selection = id
        guard let annotation = selectedAnnotation else { return }
        color = annotation.color
        strokeSize = StrokeSize(width: annotation.strokeWidth)
        switch annotation.kind {
        case .rectangle: fillsRectangles = false
        case .filledRectangle: fillsRectangles = true
        default: break
        }
    }

    // MARK: Edits

    func setPreview(_ markup: Markup?) {
        preview = markup
    }

    func commitPreview(selecting id: UUID? = nil) {
        if let preview { history = history.pushing(preview) }
        preview = nil
        if let id { select(id) }
    }

    func commit(_ markup: Markup) {
        history = history.pushing(markup)
        preview = nil
    }

    func add(_ annotation: Annotation) {
        commit(markup.adding(annotation))
        select(annotation.id)
    }

    func deleteSelection() {
        guard let selection, editingTextID == nil else { return }
        commit(markup.removing(selection))
        self.selection = nil
    }

    func nudgeSelection(by delta: CGVector) {
        updateSelection { $0.translated(by: delta) }
    }

    func undo() {
        endTextEditing()
        guard canUndo else { return }
        history = history.undone()
        dropStaleSelection()
        resetCropDraft()
    }

    func redo() {
        endTextEditing()
        guard canRedo else { return }
        history = history.redone()
        dropStaleSelection()
        resetCropDraft()
    }

    /// Restyles the selection: in place while its text is being typed, as an undo step
    /// otherwise.
    private func updateSelection(_ transform: (Annotation) -> Annotation) {
        guard let annotation = selectedAnnotation else { return }
        let updated = markup.replacing(transform(annotation))
        if editingTextID != nil {
            preview = updated
        } else if preview == nil {
            commit(updated)
        }
    }

    /// Undo while cropping must not let Return re-apply a crop from before the undo.
    private func resetCropDraft() {
        if cropDraft != nil { cropDraft = markup.crop ?? imageBounds }
    }

    private func dropStaleSelection() {
        if markup.annotation(selection) == nil { selection = nil }
    }

    // MARK: Text

    func beginText(at point: CGPoint) {
        let annotation = Annotation(
            kind: .text("", origin: point, size: strokeSize.textSize), color: color, strokeWidth: strokeSize.width
        )
        preview = markup.adding(annotation)
        selection = annotation.id
        editingTextID = annotation.id
    }

    func editText(_ id: UUID) {
        guard case .text = markup.annotation(id)?.kind else { return }
        select(id)
        preview = markup
        editingTextID = id
    }

    func updateText(_ string: String) {
        guard let annotation = markup.annotation(editingTextID), case let .text(_, origin, size) = annotation.kind else { return }
        preview = markup.replacing(annotation.with(kind: .text(string, origin: origin, size: size)))
    }

    /// Commits the typed text as one undo step. Empty text disappears.
    func endTextEditing() {
        guard let id = editingTextID else { return }
        editingTextID = nil
        let edited = markup
        guard case let .text(string, _, _) = edited.annotation(id)?.kind, !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            commit(edited.removing(id))
            selection = nil
            return
        }
        commit(edited)
    }

    // MARK: Crop

    func updateCropDraft(_ rect: CGRect) {
        let clamped = rect.intersection(imageBounds).pixelAligned(scale: screenshot.scale)
        guard clamped.width >= 8, clamped.height >= 8 else { return }
        cropDraft = clamped
    }

    func applyCrop() {
        guard let draft = cropDraft else { return }
        cropDraft = nil
        commit(markup.with(crop: draft == imageBounds ? nil : draft))
        if tool == .crop { tool = toolBeforeCrop }
    }

    func cancelCrop() {
        guard cropDraft != nil else { return }
        cropDraft = nil
        tool = toolBeforeCrop
    }

    // MARK: Backdrop

    func toggleBackdrop() {
        endTextEditing()
        if markup.backdrop == nil {
            commit(markup.with(backdrop: lastBackdrop))
        }
        isBackdropPickerShown.toggle()
    }

    func setBackdrop(_ backdrop: Backdrop?) {
        endTextEditing()
        if let backdrop { lastBackdrop = backdrop }
        commit(markup.with(backdrop: backdrop))
    }

    /// Live padding while the slider moves; `commitPreview` makes it one undo step.
    func previewBackdrop(_ backdrop: Backdrop) {
        endTextEditing()
        lastBackdrop = backdrop
        preview = history.present.with(backdrop: backdrop)
    }

    // MARK: Export

    func copy() async {
        guard let shot = flattenedScreenshot() else { return flash(.copyFailed) }
        Exporter.copyToPasteboard(shot, pasteboard: pasteboard)
        // A saved capture's file must match its card, or Show in Finder would reveal pixels the
        // markup covers.
        if shot.fileURL != nil,
           (try? await Exporter.save(shot, in: preferences.saveFolder, format: preferences.imageFormat)) == nil {
            return flash(.saveFailed)
        }
        onUpdate(shot)
        flash(.copied)
    }

    func save() async {
        guard let shot = flattenedScreenshot() else { return flash(.saveFailed) }
        do {
            let saved = try await Exporter.save(shot, in: preferences.saveFolder, format: preferences.imageFormat)
            fileURL = saved.fileURL
            onUpdate(saved)
            flash(.saved)
        } catch {
            flash(.saveFailed)
        }
    }

    /// A PNG of the current markup in a temporary folder, for dragging out of the window.
    func dragFile() -> URL? {
        flattenedScreenshot().flatMap { try? Exporter.temporaryFile(for: $0, format: .png) }
    }

    func flattened() -> CGImage? {
        let final = history.present
        let needsMosaic = final.annotations.contains { if case .pixelate = $0.kind { true } else { false } }
        let mosaic = needsMosaic ? (mosaic ?? Pixelator.mosaic(of: screenshot.image, scale: screenshot.scale)) : nil
        return MarkupRenderer.render(final, base: screenshot.image, scale: screenshot.scale, mosaic: mosaic)
    }

    private func flattenedScreenshot() -> Screenshot? {
        endTextEditing()
        applyCrop()
        commitPreview()
        guard let image = flattened() else { return nil }
        return Screenshot(image: image, scale: screenshot.scale, createdAt: screenshot.createdAt, id: screenshot.id, fileURL: fileURL)
    }

    private func flash(_ value: Feedback) {
        feedback = value
        feedbackReset?.cancel()
        feedbackReset = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.4))
            guard !Task.isCancelled else { return }
            self?.feedback = nil
        }
    }
}
