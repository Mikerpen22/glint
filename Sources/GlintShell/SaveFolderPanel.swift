import AppKit
import GlintCore

/// Asks where captures go. Under the sandbox the open panel is what grants Glint the folder,
/// and `Preferences.saveFolder` keeps that grant as a bookmark.
enum SaveFolderPanel {
    static func choose(for preferences: Preferences) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = preferences.saveFolder
        panel.prompt = "Choose"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        preferences.saveFolder = url
    }

    /// "Pictures › Glint": the folder and its parent, enough to recognize it at a glance.
    static func shortName(of folder: URL) -> String {
        [folder.deletingLastPathComponent().lastPathComponent, folder.lastPathComponent].joined(separator: " › ")
    }
}
