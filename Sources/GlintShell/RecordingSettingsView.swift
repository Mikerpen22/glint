import GlintCore
import SwiftUI

struct RecordingSettingsView: View {
    @Bindable var preferences: Preferences

    var body: some View {
        Form {
            Section {
                Picker("Format", selection: $preferences.recordingFormat) {
                    Text("MP4").tag(RecordingFormat.mp4)
                    Text("GIF").tag(RecordingFormat.gif)
                }
                Picker("Frame rate", selection: $preferences.recordingFrameRate) {
                    Text("30 fps").tag(30)
                    Text("60 fps").tag(60)
                }
            }
            Section {
                Toggle("Show cursor", isOn: $preferences.recordCursor)
                Toggle("Highlight clicks", isOn: $preferences.highlightClicks)
                Toggle("System audio", isOn: $preferences.recordSystemAudio)
                Toggle("Microphone", isOn: $preferences.recordMicrophone)
            }
        }
        .pickerStyle(.segmented)
    }
}
