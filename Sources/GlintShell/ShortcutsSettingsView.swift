import AppKit
import GlintCore
import SwiftUI

struct ShortcutsSettingsView: View {
    let preferences: Preferences
    let recorder: ShortcutRecorder

    var body: some View {
        Form {
            Section {
                ForEach(HotkeyAction.allCases, id: \.self) { action in
                    LabeledContent {
                        RecorderButton(
                            combo: preferences.hotkeys[action],
                            isRecording: recorder.action == action,
                            problem: recorder.action == action ? recorder.problem : nil
                        ) {
                            recorder.toggle(action)
                        }
                    } label: {
                        Label {
                            Text(action.title)
                        } icon: {
                            Image(systemName: action.symbolName).frame(width: 20)
                        }
                    }
                }
            }
        }
        // A recorder left listening would keep every global shortcut switched off.
        .onDisappear { recorder.stop() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in recorder.stop() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { _ in recorder.stop() }
    }
}

private struct RecorderButton: View {
    let combo: KeyCombo?
    let isRecording: Bool
    let problem: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if let problem {
                    Text(problem).foregroundStyle(.red)
                } else if isRecording {
                    Text("Type shortcut").foregroundStyle(Accent.text)
                } else if let combo {
                    Text(combo.displayString)
                } else {
                    Text("None").foregroundStyle(.secondary)
                }
            }
            .frame(minWidth: 160)
        }
    }
}
