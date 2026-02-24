import SwiftUI

struct PitchVisualizerView: View {
    let song: Song

    @StateObject private var conductor: AudioRecorderManager
    @StateObject private var midiTrackViewModel = MyMIDITrackViewModel()
    @State private var spherePosition: CGFloat = 0.5
    @State private var animationOffset: CGFloat = 0
    @State var isPlaying = false
    @State private var resolvedMidiURL: URL?

    private let midiURL: URL

    init(song: Song, audioURL: URL, midiURL: URL) {
        self.song = song
        self.midiURL = midiURL
        _conductor = StateObject(wrappedValue: AudioRecorderManager(audioURL: audioURL))
        _resolvedMidiURL = State(initialValue: midiURL)
    }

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
                        fileURL: $resolvedMidiURL,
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
        .navigationTitle(song.title)
        .navigationBarTitleDisplayMode(.inline)
        .onReceive(conductor.$data) { data in
            updateSpherePosition(data: data)
        }
        .onAppear {
            conductor.start()
            startFloatingAnimation()
            midiTrackViewModel.loadSequencerFile(fileURL: midiURL)
            midiTrackViewModel.play()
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
