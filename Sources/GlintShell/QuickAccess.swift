import AppKit
import GlintCore
import SwiftUI

extension NSUserInterfaceItemIdentifier {
    /// Tells preview cards apart from Glint's other floating panels, which share their class.
    public static let previewCard = NSUserInterfaceItemIdentifier("previewCard")
}

public struct QuickAccessActions {
    public var annotate: (Screenshot) -> Void
    public var exportGIF: (Recording) -> Void

    public init(annotate: @escaping (Screenshot) -> Void, exportGIF: @escaping (Recording) -> Void) {
        self.annotate = annotate
        self.exportGIF = exportGIF
    }
}

/// The stack of floating preview cards that appears after each capture.
public final class QuickAccess {
    private struct Card {
        let model: CardModel
        let panel: FloatingPanel
        var id: UUID { model.item.id }
    }

    private let preferences: Preferences
    private let actions: QuickAccessActions
    /// Oldest first.
    private var cards: [Card] = []
    private var screen: NSScreen?
    /// Demos pin the stack to the display that gets screenshotted.
    var targetScreen: () -> NSScreen? = { ScreenSpace.screen(containing: NSEvent.mouseLocation) ?? NSScreen.main }

    public init(preferences: Preferences, actions: QuickAccessActions) {
        self.preferences = preferences
        self.actions = actions
    }

    public func show(_ item: CaptureItem) {
        screen = targetScreen()
        let card = makeCard(for: item)
        let (kept, evicted) = CardStackLayout.trimmed(cards + [card])
        cards = kept
        evicted.forEach(slideOut)
        arrange(entering: card.id)
    }

    /// Swaps in a newer version of a card's item, matched by `id`, after it was edited. A card
    /// that already has a file keeps it, rewritten with the new pixels: an editor opened before
    /// the card was saved doesn't know that file, and it must never keep the unmarked original.
    public func update(_ item: CaptureItem) {
        guard let card = cards.first(where: { $0.id == item.id }) else { return }
        guard case let .screenshot(shot) = item, shot.fileURL == nil, let url = card.model.item.fileURL else {
            return replace(card, with: item)
        }
        Task {
            let resaved = try? await Exporter.save(shot.saved(at: url), in: preferences.saveFolder, format: preferences.imageFormat)
            replace(card, with: .screenshot(resaved ?? shot))
        }
    }

    private func replace(_ card: Card, with item: CaptureItem) {
        withAnimation(Motion.standard) { card.model.replace(with: item) }
        arrange()
    }

    func setHovering(_ hovering: Bool, id: UUID) {
        guard let card = cards.first(where: { $0.id == id }) else { return }
        withAnimation(Motion.standard) { card.model.isHovering = hovering }
    }

    func markCopied(id: UUID) {
        guard let card = cards.first(where: { $0.id == id }) else { return }
        withAnimation(Motion.standard) { card.model.didCopy = true }
    }

    private func makeCard(for item: CaptureItem) -> Card {
        let model = CardModel(item: item)
        // Cards slide in from beyond the screen edge, so AppKit must not pull them back.
        let panel = FloatingPanel(level: .floating, focus: .whenNeeded, hasShadow: true, stationary: false, constrainsToScreen: false)
        panel.identifier = .previewCard
        let view = CardView(model: model, dragFile: { [weak self, weak model] in
            (self?.preferences.imageFormat).flatMap { model?.dragFile(format: $0) }
        }, perform: { [weak self, weak model] action in
            guard let model else { return }
            self?.perform(action, on: model)
        })
        let host = PanelHostingView(rootView: view)
        host.onHover = { [weak self, weak model] hovering in
            guard let model else { return }
            self?.setHovering(hovering, id: model.item.id)
        }
        panel.contentView = host
        return Card(model: model, panel: panel)
    }

    private func arrange(entering: UUID? = nil) {
        guard let screen else { return }
        let frames = CardStackLayout.frames(for: cards.map(\.model.size), in: screen.visibleFrame)
        for (card, frame) in zip(cards, frames) {
            if card.id == entering {
                card.panel.setFrame(offscreen(frame, on: screen), display: true)
                card.panel.alphaValue = 0
                card.panel.orderFrontRegardless()
            }
            NSAnimationContext.animate(Motion.standard) {
                card.panel.animator().setFrame(frame, display: true)
                card.panel.animator().alphaValue = 1
            } completion: {
                card.panel.invalidateShadow()
            }
        }
    }

    /// Under Reduce Motion the card only fades, so it starts where it will end up.
    private func offscreen(_ frame: CGRect, on screen: NSScreen) -> CGRect {
        guard !Motion.reduceMotion else { return frame }
        return CGRect(origin: CGPoint(x: screen.frame.minX - frame.width, y: frame.minY), size: frame.size)
    }

    private func slideOut(_ card: Card) {
        let target = screen.map { offscreen(card.panel.frame, on: $0) } ?? card.panel.frame
        NSAnimationContext.animate(Motion.standard) {
            card.panel.animator().setFrame(target, display: true)
            card.panel.animator().alphaValue = 0
        } completion: {
            card.panel.orderOut(nil)
        }
    }

    private func dismiss(_ id: UUID) {
        guard let card = cards.first(where: { $0.id == id }) else { return }
        cards = cards.filter { $0.id != id }
        slideOut(card)
        arrange()
    }

    private func perform(_ action: CardAction, on model: CardModel) {
        let id = model.item.id
        switch (action, model.item) {
        case (.close, _), (.dropped, _):
            dismiss(id)
        case let (.copy, item):
            copy(item)
            markCopied(id: id)
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                dismiss(id)
            }
        case let (.save, .screenshot(shot)):
            save(shot, into: model)
        case let (.reveal, item):
            guard let url = item.fileURL else { return }
            NSWorkspace.shared.activateFileViewerSelecting([url])
        case let (.annotate, .screenshot(shot)):
            actions.annotate(shot)
        case let (.pin, .screenshot(shot)):
            Pin.show(shot)
        case let (.open, .recording(recording)):
            NSWorkspace.shared.open(recording.fileURL)
        case let (.exportGIF, .recording(recording)):
            actions.exportGIF(recording)
        case (.save, .recording), (.annotate, .recording), (.pin, .recording),
             (.open, .screenshot), (.exportGIF, .screenshot):
            break
        }
    }

    private func copy(_ item: CaptureItem) {
        switch item {
        case let .screenshot(shot): Exporter.copyToPasteboard(shot)
        case let .recording(recording): Exporter.copyToPasteboard(fileURL: recording.fileURL)
        }
    }

    private func save(_ shot: Screenshot, into model: CardModel) {
        Task {
            do {
                let saved = try await Exporter.save(shot, in: preferences.saveFolder, format: preferences.imageFormat)
                withAnimation(Motion.standard) { model.replace(with: .screenshot(saved)) }
            } catch {
                Toast.show("Couldn't save to \(preferences.saveFolder.lastPathComponent)", symbol: "exclamationmark.triangle")
            }
        }
    }
}
