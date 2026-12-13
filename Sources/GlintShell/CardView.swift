import GlintCore
import SwiftUI

struct CardView: View {
    let model: CardModel
    let dragFile: () -> URL?
    let perform: (CardAction) -> Void

    private static let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)

    var body: some View {
        ZStack {
            thumbnail
            if case let .recording(recording) = model.item, !model.isHovering {
                RecordingMarks(duration: recording.duration)
            }
            DragSurface(
                image: model.item.thumbnail,
                file: dragFile,
                onClick: { if case .recording = model.item { perform(.open) } },
                onDoubleClick: { if case .screenshot = model.item { perform(.annotate) } },
                onDrop: { perform(.dropped) }
            )
            if model.isHovering {
                CardActionsOverlay(model: model, perform: perform)
                    .transition(.opacity)
            }
        }
        .frame(width: model.size.width, height: model.size.height)
        .clipShape(Self.shape)
        .overlay(Self.shape.strokeBorder(.primary.opacity(0.12), lineWidth: 0.5).allowsHitTesting(false))
        .environment(\.appearsActive, true)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var thumbnail: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            // A visible mat, so letterboxing never reads as part of the capture.
            Color.primary.opacity(0.1)
            if let image = model.item.thumbnail {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .antialiased(true)
                    .scaledToFit()
                    .id(model.revision)
                    .transition(.opacity)
            }
        }
    }
}

private struct RecordingMarks: View {
    let duration: TimeInterval

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Image(systemName: "play.fill")
                .font(.system(size: 15))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(.black.opacity(0.55), in: .circle)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Text(Duration.seconds(duration), format: .time(pattern: duration < 3600 ? .minuteSecond : .hourMinuteSecond))
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.black.opacity(0.55), in: .capsule)
                .padding(8)
        }
        .allowsHitTesting(false)
    }
}

private struct CardActionsOverlay: View {
    let model: CardModel
    let perform: (CardAction) -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.4).allowsHitTesting(false)
            GlassEffectContainer(spacing: 6) {
                ZStack {
                    primaryButtons
                    corner(.topLeading, "Close", "xmark", .close)
                    cornerActions
                }
            }
        }
        // The controls sit on arbitrary imagery, so they stay light-on-dark in both appearances.
        .environment(\.colorScheme, .dark)
    }

    private var primaryButtons: some View {
        VStack(spacing: 6) {
            primary(.copy) {
                if model.didCopy {
                    Image(systemName: "checkmark").transition(.symbolEffect(.drawOn))
                } else {
                    Text("Copy")
                }
            }
            if model.item.fileURL == nil {
                primary(.save) { Text("Save") }
            } else {
                primary(.reveal) { Text("Show in Finder") }
            }
        }
        .frame(width: 128)
    }

    @ViewBuilder private var cornerActions: some View {
        switch model.item {
        case .screenshot:
            corner(.topTrailing, "Annotate", "pencil", .annotate)
            corner(.bottomLeading, "Pin", "pin.fill", .pin)
        case let .recording(recording):
            if recording.fileURL.pathExtension.lowercased() != "gif" {
                Button("GIF") { perform(.exportGIF) }
                    .font(.system(size: 11, weight: .bold))
                    .buttonStyle(.glass)
                    .buttonBorderShape(.capsule)
                    .help("Export GIF")
                    .padding(7)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
    }

    private func primary(_ action: CardAction, @ViewBuilder label: () -> some View) -> some View {
        Button { perform(action) } label: {
            label()
                .font(.system(size: 12, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 16)
        }
        .buttonStyle(.glass)
    }

    private func corner(_ alignment: Alignment, _ title: String, _ symbol: String, _ action: CardAction) -> some View {
        CircleButton(title, symbol: symbol) { perform(action) }
            .padding(7)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
    }
}
