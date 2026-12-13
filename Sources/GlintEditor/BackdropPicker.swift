import GlintCore
import SwiftUI

/// Picks the background gradient and padding. The first swatch removes the background.
struct BackdropPicker: View {
    let model: EditorModel

    private var backdrop: Backdrop? { model.markup.backdrop }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                swatch(isSelected: backdrop == nil, help: "No Background") {
                    model.setBackdrop(nil)
                } content: {
                    RoundedRectangle(cornerRadius: 7).fill(.quaternary)
                        .overlay(Image(systemName: "slash.circle").font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary))
                }
                ForEach(BackdropPreset.allCases, id: \.self) { preset in
                    swatch(isSelected: backdrop?.preset == preset, help: preset.rawValue.capitalized) {
                        model.setBackdrop((backdrop ?? model.lastBackdrop).with(preset: preset))
                    } content: {
                        RoundedRectangle(cornerRadius: 7).fill(LinearGradient(
                            colors: preset.colors.map { Color(cgColor: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing
                        ))
                    }
                }
            }
            HStack(spacing: 10) {
                Image(systemName: "square.dashed").foregroundStyle(.secondary)
                Slider(value: paddingBinding, in: Backdrop.paddingRange) { editing in
                    if !editing { model.commitPreview() }
                }
                Image(systemName: "square.dashed.inset.filled").foregroundStyle(.secondary)
            }
            .disabled(backdrop == nil)
            .opacity(backdrop == nil ? 0.4 : 1)
        }
        .padding(14)
        .frame(width: 290)
        .tint(Accent.color)
        .onDisappear { model.commitPreview() }
    }

    /// Reads straight from the markup so undo and preset changes always show the real value.
    private var paddingBinding: Binding<CGFloat> {
        Binding {
            backdrop?.padding ?? model.lastBackdrop.padding
        } set: { value in
            guard let backdrop, backdrop.padding != value else { return }
            model.previewBackdrop(backdrop.with(padding: value))
        }
    }

    private func swatch(isSelected: Bool, help: String, action: @escaping () -> Void, @ViewBuilder content: () -> some View) -> some View {
        Button(action: action) {
            content()
                .frame(width: 28, height: 28)
                .padding(2.5)
                .overlay {
                    RoundedRectangle(cornerRadius: 9.5).strokeBorder(Accent.color.opacity(isSelected ? 1 : 0), lineWidth: 2)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .animation(Motion.standard, value: isSelected)
    }
}
