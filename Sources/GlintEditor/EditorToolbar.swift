import GlintCore
import SwiftUI

/// The title bar controls: tools, style, history.
struct EditorToolbar: View {
    @Bindable var model: EditorModel
    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var toolHighlight

    var body: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                tools
                style
                history
            }
        }
        .fixedSize()
    }

    private var tools: some View {
        HStack(spacing: 0) {
            ForEach(Tool.allCases) { tool in
                ToolButton(tool: tool, isSelected: model.tool == tool, highlight: toolHighlight) {
                    withAnimation(Motion.standard) { model.selectTool(tool) }
                }
            }
        }
        .padding(4)
        .glassEffect(.regular, in: .capsule)
    }

    private var style: some View {
        HStack(spacing: 2) {
            ForEach(AnnotationColor.palette(dark: colorScheme == .dark), id: \.self) { color in
                ColorSwatch(color: color, isSelected: model.color == color) { model.setColor(color) }
            }
            Spacer().frame(width: 6)
            ForEach(StrokeSize.allCases, id: \.self) { size in
                StrokeButton(size: size, isSelected: model.strokeSize == size) { model.setStrokeSize(size) }
            }
            if model.showsFillControl {
                IconButton(symbol: model.fillsRectangles ? "square.fill" : "square", isOn: model.fillsRectangles, help: "Fill") {
                    model.setFillsRectangles(!model.fillsRectangles)
                }
                .transition(.scale.combined(with: .opacity))
            }
            IconButton(symbol: "photo.artframe", isOn: model.markup.backdrop != nil, help: "Background") {
                model.toggleBackdrop()
            }
            .popover(isPresented: $model.isBackdropPickerShown, arrowEdge: .bottom) {
                BackdropPicker(model: model)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .glassEffect(.regular, in: .capsule)
        .animation(Motion.standard, value: model.showsFillControl)
    }

    private var history: some View {
        HStack(spacing: 0) {
            IconButton(symbol: "arrow.uturn.backward", help: "Undo  ⌘Z") { model.undo() }
                .disabled(!model.canUndo)
            IconButton(symbol: "arrow.uturn.forward", help: "Redo  ⇧⌘Z") { model.redo() }
                .disabled(!model.canRedo)
        }
        .padding(4)
        .glassEffect(.regular, in: .capsule)
    }
}

private struct ToolButton: View {
    let tool: Tool
    let isSelected: Bool
    let highlight: Namespace.ID
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    var body: some View {
        let pops = isSelected && !reduceMotion
        Button(action: action) {
            Image(systemName: tool.symbol)
                .symbolVariant(isSelected ? .fill : .none)
                .font(.system(size: 14, weight: .medium))
                .keyframeAnimator(initialValue: 1.0, trigger: isSelected) { content, scale in
                    content.scaleEffect(pops ? scale : 1)
                } keyframes: { _ in
                    SpringKeyframe(1.18, duration: 0.1)
                    SpringKeyframe(1, duration: 0.3, spring: .snappy)
                }
                .foregroundStyle(isSelected ? AnyShapeStyle(Accent.onFill) : AnyShapeStyle(.primary))
                .frame(width: 30, height: 28)
                .background {
                    if isSelected {
                        Capsule().fill(Accent.color).matchedGeometryEffect(id: "tool", in: highlight)
                    } else if isHovering {
                        Capsule().fill(.primary.opacity(0.08))
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help("\(tool.name)  \(String(tool.key).uppercased())")
    }
}

private struct ColorSwatch: View {
    let color: AnnotationColor
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(Color(cgColor: color.cgColor))
                .overlay(Circle().strokeBorder(.primary.opacity(0.18), lineWidth: 0.5))
                .frame(width: 15, height: 15)
                .padding(3.5)
                .overlay {
                    Circle().strokeBorder(.primary.opacity(isSelected ? 0.75 : 0), lineWidth: 1.5)
                }
                .scaleEffect(isSelected ? 1 : 0.9)
                .animation(Motion.standard, value: isSelected)
                .frame(width: 24, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(color.rawValue.capitalized)
    }
}

private struct StrokeButton: View {
    let size: StrokeSize
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "circle.fill")
                .font(.system(size: 5 + CGFloat(size.rawValue) * 3.5))
                .foregroundStyle(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
                .frame(width: 22, height: 28)
                .contentShape(Rectangle())
                .animation(Motion.standard, value: isSelected)
        }
        .buttonStyle(.plain)
        .help(["Thin", "Medium", "Thick"][size.rawValue])
    }
}

struct IconButton: View {
    let symbol: String
    var isOn = false
    var isAlert = false
    let help: String
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(isAlert ? AnyShapeStyle(Color.red) : isOn ? AnyShapeStyle(Accent.text) : AnyShapeStyle(.primary))
                .frame(width: 30, height: 28)
                .background {
                    if isHovering && isEnabled { Capsule().fill(.primary.opacity(0.08)) }
                }
                .contentShape(Capsule())
                .opacity(isEnabled ? 1 : 0.35)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help(help)
    }
}
