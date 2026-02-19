import SwiftUI

struct PitchVisualizerView: View {
    @StateObject var conductor = AudioRecorderManager()
    @StateObject var midiTrackViewModel = MyMIDITrackViewModel()
    @State private var spherePosition: CGFloat = 0.5
    @State private var animationOffset: CGFloat = 0
    @State var isPlaying = false
    @State private var midiurl = URL(string: "https://pub-cac2af06737f4edeb63de2e621719226.r2.dev/...%EC%82%AC%EB%9E%91%ED%96%88%EC%9E%96%EC%95%84...%20-%20%EB%A6%B0")

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // 배경
                LinearGradient(
                    colors: [Color.blue.opacity(0.1), Color.purple.opacity(0.2)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()

                VStack {
                    MyMIDITrackView(
                        fileURL: $midiurl,
                        trackNumber: 0,
                        trackWidth: geometry.size.width,
                        trackHeight: geometry.size.height * 0.5
                    )
                    .padding()

                    PlaybackControls(conductor: conductor)
                        .padding()
                        .clipped()
                }

                // 피치 궤적
                TrailView(pitchHistory: conductor.pitchHistory, geometry: geometry)
                    .allowsHitTesting(false)
                    .offset(y: -350)

                // 움직이는 구체
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color.white, Color.blue.opacity(0.8)],
                            center: .center,
                            startRadius: 5,
                            endRadius: 25
                        )
                    )
                    .frame(width: 50, height: 50)
                    .shadow(color: .blue.opacity(0.5), radius: 10)
                    .position(
                        x: geometry.size.width - 250 + animationOffset,
                        y: geometry.size.height * (1 - spherePosition)
                    )
                    .offset(y: -350)
                    .animation(.easeInOut(duration: 0.1), value: spherePosition)
                    .allowsHitTesting(false)
            }
        }
        .onReceive(conductor.$data) { data in
            updateSpherePosition(data: data)
        }
        .onAppear {
            conductor.start()
            startFloatingAnimation()
            if let midiurl = URL(string: "https://pub-cac2af06737f4edeb63de2e621719226.r2.dev/...%EC%82%AC%EB%9E%91%ED%96%88%EC%9E%96%EC%95%84...%20-%20%EB%A6%B0") {
                midiTrackViewModel.loadSequencerFile(fileURL: midiurl)
                midiTrackViewModel.play()
            }
        }
        .onDisappear {
            conductor.stop()
        }
        .onTapGesture {
            isPlaying.toggle()
            conductor.togglePlayback()
        }
        .onChange(of: isPlaying) { newValue in
            if newValue == false {
                midiTrackViewModel.play()
            } else {
                midiTrackViewModel.stop()
            }
        }
        .environmentObject(midiTrackViewModel)
    }

    private func updateSpherePosition(data: TunerData) {
        guard data.amplitude > 0.1 && data.pitch > 0 else { return }
        let normalizedPitch = (data.pitch - conductor.minPitch) / (conductor.maxPitch - conductor.minPitch)
        spherePosition = CGFloat(max(0, min(1, normalizedPitch)))
    }

    private func startFloatingAnimation() {
        withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) {
            animationOffset = 20
        }
    }
}
