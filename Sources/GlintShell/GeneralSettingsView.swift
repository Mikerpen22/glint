import AppKit
import GlintCore
import ServiceManagement
import SwiftUI

struct GeneralSettingsView: View {
    @Bindable var preferences: Preferences
    @State private var launchesAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section {
                LabeledContent("Save to") {
                    Text(preferences.saveFolder.lastPathComponent)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(preferences.saveFolder.path(percentEncoded: false))
                    Button("Change…", action: chooseFolder)
                }
                Picker("Format", selection: $preferences.imageFormat) {
                    Text("PNG").tag(ImageFormat.png)
                    Text("JPEG").tag(ImageFormat.jpeg)
                }
            }
            Section("After capture") {
                Toggle("Copy to clipboard", isOn: $preferences.copyToClipboard)
                Toggle("Save file", isOn: $preferences.saveToDisk)
                Toggle("Show preview", isOn: $preferences.showQuickAccess)
            }
            Section {
                Toggle("Capture bubble", isOn: $preferences.showCaptureBubble)
                Toggle("Sounds", isOn: $preferences.playSounds)
                Toggle("Window shadow", isOn: $preferences.windowShadow)
                // A closure, not the method itself: Swift 6.3 (Xcode 26) crashes emitting the
                // thunk for a main-actor method passed as the setter.
                Toggle("Launch at login", isOn: Binding(get: { launchesAtLogin }, set: { setLaunchAtLogin($0) }))
            }
        }
        // The window lives as long as the app; approval happens over in System Settings.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            launchesAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = preferences.saveFolder
        panel.prompt = "Choose"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        preferences.saveFolder = url
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            Toast.show("Couldn't change launch at login", symbol: "exclamationmark.triangle")
        }
        if SMAppService.mainApp.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        }
        launchesAtLogin = SMAppService.mainApp.status == .enabled
    }
}
