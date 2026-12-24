import SwiftUI

struct SettingsView: View {
    @AppStorage(Haptics.strengthKey) private var strength = 0.8
    @AppStorage(Sounds.volumeKey) private var volume = 0.6
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Vibration", value: strength == 0 ? "Off" : "\(Int((strength * 100).rounded()))%")
                    Slider(value: $strength, in: 0...1, step: 0.1) { Text("Vibration strength") } minimumValueLabel: { Image(systemName: "iphone") } maximumValueLabel: { Image(systemName: "iphone.radiowaves.left.and.right") }.labelsHidden()
                    Button("Feel it") { Haptics.shared.play(.stomp) }.disabled(strength == 0)
                } footer: { Text("Felt in the phone, or in the controller when one is connected.") }
                Section {
                    LabeledContent("Sound", value: volume == 0 ? "Off" : "\(Int((volume * 100).rounded()))%")
                    Slider(value: $volume, in: 0...1, step: 0.1) { Text("Sound volume") }.labelsHidden()
                }
            }
            .formStyle(.grouped).navigationTitle("Settings").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .onChange(of: strength) { Haptics.shared.play(.stomp) }
        }
        #if os(macOS)
        .frame(width: 420, height: 380)
        #endif
    }
}
