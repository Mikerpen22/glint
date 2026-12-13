import AppKit
import GlintCore
import SwiftUI

/// One markup window per screenshot. Opening a screenshot that already has a window brings
/// that window forward instead.
final class EditorWindowController: NSObject, NSWindowDelegate, NSToolbarDelegate {
    private static var open: [UUID: EditorWindowController] = [:]
    private static let toolbarItem = NSToolbarItem.Identifier("tools")
    /// Wide enough for the whole toolbar between the traffic lights and the right edge.
    private static let minimumSize = CGSize(width: 920, height: 560)

    let window: EditorWindow
    let model: EditorModel
    private let canvas: CanvasView

    @discardableResult
    static func show(_ screenshot: Screenshot, preferences: Preferences, onUpdate: @escaping (Screenshot) -> Void) -> EditorWindowController {
        if let existing = open[screenshot.id] {
            existing.focus()
            return existing
        }
        let controller = EditorWindowController(screenshot: screenshot, preferences: preferences, onUpdate: onUpdate)
        open[screenshot.id] = controller
        controller.focus()
        return controller
    }

    private init(screenshot: Screenshot, preferences: Preferences, onUpdate: @escaping (Screenshot) -> Void) {
        model = EditorModel(screenshot: screenshot, preferences: preferences, onUpdate: onUpdate)
        canvas = CanvasView(model: model)
        window = EditorWindow(
            contentRect: Self.initialFrame(for: screenshot.pointSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        super.init()

        window.title = "Markup"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.contentMinSize = Self.minimumSize
        window.delegate = self
        window.tabbingMode = .disallowed

        let toolbar = NSToolbar(identifier: "GlintEditor")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        toolbar.centeredItemIdentifiers = [Self.toolbarItem]
        window.toolbar = toolbar
        window.toolbarStyle = .unified

        let content = NSHostingView(rootView: EditorView(model: model, canvas: canvas))
        content.sizingOptions = []
        window.contentView = content
        window.initialFirstResponder = canvas
        window.canvas = canvas
    }

    private func focus() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(canvas)
    }

    /// Fits the screenshot with room for the toolbar and margins: at most 80% of the screen,
    /// never smaller than the toolbar needs.
    private static func initialFrame(for imageSize: CGSize) -> CGRect {
        let screen = NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let wanted = CGSize(width: imageSize.width + 80, height: imageSize.height + 140)
        let size = CGSize(
            width: min(max(wanted.width, minimumSize.width), screen.width * 0.8),
            height: min(max(wanted.height, minimumSize.height), screen.height * 0.8)
        )
        return CGRect(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2, width: size.width, height: size.height).integral
    }

    func windowWillClose(_ notification: Notification) {
        Self.open[model.screenshot.id] = nil
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, Self.toolbarItem, .flexibleSpace]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard itemIdentifier == Self.toolbarItem else { return nil }
        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        item.view = NSHostingView(rootView: EditorToolbar(model: model))
        item.isBordered = false
        return item
    }
}

/// Routes ⌘ shortcuts to the canvas before the view hierarchy sees them, since an
/// accessory app has no menu bar to deliver them.
final class EditorWindow: NSWindow {
    weak var canvas: CanvasView?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        canvas?.handleShortcut(event) == true || super.performKeyEquivalent(with: event)
    }
}
