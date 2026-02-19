import SwiftUI

struct PlaybackControls: View {
    @ObservedObject var conductor: AudioRecorderManager

    var body: some View {
        VStack(spacing: 25) {
            VStack {
                Text("Speed: \(conductor.pitchData.rate, specifier: "%.2f")x")
                Slider(value: $conductor.pitchData.rate, in: 0.3125...5.0)
            }
            .padding()

            VStack {
                Text("Pitch: \(conductor.pitchData.pitch / 100, specifier: "%+0.f") semitones")
                Slider(value: $conductor.pitchData.pitch, in: -1200...1200, step: 100)
            }
            .padding()
        }
    }
}
