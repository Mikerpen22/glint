import AppKit

/// Inline text editing. The text view's own glyphs are clear: the canvas renders the text
/// annotation live, outline and all, so typing looks exactly like the result. The text view
/// only supplies the caret, selection and input handling.
final class TextEditorView: NSTextView {
    /// NSText only reports end-of-editing after a change, so Escape ends it explicitly.
    override func cancelOperation(_ sender: Any?) {
        (superview as? CanvasView)?.model.endTextEditing()
        window?.makeFirstResponder(superview)
    }
}

extension CanvasView: NSTextViewDelegate {
    func makeTextEditor() -> TextEditorView {
        let editor = TextEditorView(frame: .zero)
        editor.drawsBackground = false
        editor.isRichText = false
        editor.allowsUndo = false
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isContinuousSpellCheckingEnabled = false
        editor.textContainerInset = .zero
        editor.textContainer?.lineFragmentPadding = 0
        editor.textContainer?.widthTracksTextView = false
        editor.textContainer?.containerSize = CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        editor.isHorizontallyResizable = true
        editor.isVerticallyResizable = true
        editor.textColor = .clear
        editor.delegate = self
        return editor
    }

    /// Shows, moves or hides the text view to match the annotation being edited.
    func syncTextEditor() {
        guard let annotation = model.markup.annotation(model.editingTextID), case let .text(string, origin, size) = annotation.kind else {
            if textEditor.superview != nil {
                textEditor.removeFromSuperview()
                window?.makeFirstResponder(self)
            }
            return
        }
        let geometry = geometry
        let frame = geometry.view(TextStyle.frame(of: string, origin: origin, size: size))
        let font = TextStyle.font(size: size * geometry.zoom)
        textEditor.font = font
        textEditor.typingAttributes = [.font: font, .foregroundColor: NSColor.clear]
        textEditor.insertionPointColor = NSColor(cgColor: annotation.color.cgColor) ?? .controlAccentColor
        textEditor.frame = CGRect(x: frame.minX, y: frame.minY, width: frame.width + 8, height: frame.height)
        if textEditor.string != string { textEditor.string = string }
        if textEditor.superview == nil {
            addSubview(textEditor)
            window?.makeFirstResponder(textEditor)
            textEditor.setSelectedRange(NSRange(location: (string as NSString).length, length: 0))
        }
    }

    func textDidChange(_ notification: Notification) {
        model.updateText(textEditor.string)
        syncTextEditor()
    }

    func textDidEndEditing(_ notification: Notification) {
        model.endTextEditing()
    }
}
