import AppKit
import GlintCore
import ServiceManagement
import SwiftUI

struct GeneralSettingsView: View {
    private static let privacyPolicy = URL(string: "https://github.com/Mikerpen22/glint/blob/main/PRIVACY.md")!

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
                    Button("Change…") { SaveFolderPanel.choose(for: preferences) }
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
            Section {
                Link("Privacy Policy", destination: Self.privacyPolicy)
                    .foregroundStyle(Accent.text)
            }
        }
        // The window lives as long as the app; approval happens over in System Settings.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            launchesAtLogin = SMAppService.mainApp.status == .enabled
        }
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
