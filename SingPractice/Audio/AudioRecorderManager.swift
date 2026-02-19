import SwiftUI
import AVFoundation
import AudioKit
import AudioKitEX
import SoundpipeAudioKit
import Combine

class AudioRecorderManager: ObservableObject, HasAudioEngine {
    @Published var data = TunerData()
    @Published var pitchHistory: [PitchPoint] = []
    @Published var isPlaying = false
    @Published var pitchData = TimePitchData(pitch: 0, rate: 1)

    let engine = AudioEngine()
    let initialDevice: Device
    let mic: AudioEngine.InputNode
    let tappableNodeA: Fader
    let tappableNodeB: Fader
    let tappableNodeC: Fader
    let silence: Fader
    var tracker: PitchTap!

    // AudioKit Player
    var player: AudioPlayer?
    var playerFader: Fader?
    var mixer: Mixer?
    var timePitch: TimePitch?
    var avPlayer: AVAudioPlayer?

    let noteFrequencies = [16.35, 17.32, 18.35, 19.45, 20.6, 21.83, 23.12, 24.5, 25.96, 27.5, 29.14, 30.87]
    let noteNamesWithSharps = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]
    let noteNamesWithFlats = ["C", "D♭", "D", "E♭", "E", "F", "G♭", "G", "A♭", "A", "B♭", "B"]
    let minPitch: Float = 80.0
    let maxPitch: Float = 800.0
    private var updateTimer: Timer?
    private var cancellables = Set<AnyCancellable>()

    init() {
        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(
                .playAndRecord,
                mode: .default,
                options: [.defaultToSpeaker, .mixWithOthers]
            )
            try session.setActive(true)
            print("✅ 오디오 세션 설정 완료")
        } catch {
            print("❌ 오디오 세션 설정 실패: \(error)")
        }
        #endif

        guard let input = engine.input else { fatalError("No input available") }
        guard let device = engine.inputDevice else { fatalError("No input device") }

        initialDevice = device
        mic = input
        tappableNodeA = Fader(mic)
        tappableNodeB = Fader(tappableNodeA)
        tappableNodeC = Fader(tappableNodeB)
        silence = Fader(tappableNodeC, gain: 0)

        setupAudioPlayer()

        tracker = PitchTap(mic) { pitch, amp in
            DispatchQueue.main.async {
                self.update(pitch[0], amp[0])
            }
        }

        tracker.start()
        startTrailUpdateTimer()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            self.autoStartPlayback()
        }
    }

    private func autoStartPlayback() {
        guard let player = player else {
            print("❌ 플레이어가 초기화되지 않았습니다")
            return
        }

        if !engine.avEngine.isRunning {
            do {
                try engine.start()
            } catch {
                print("❌ AudioKit 엔진 시작 실패: \(error)")
                return
            }
        }

        player.play()

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            if !player.isPlaying {
                player.play()
            }
        }
    }

    private func setupAudioPlayer() {
        guard let songURL = Bundle.main.url(forResource: "사랑했잖아...-린", withExtension: "wav") else {
            print("❌ wav 파일을 찾을 수 없습니다")
            engine.output = silence
            return
        }

        do {
            let audioFile = try AVAudioFile(forReading: songURL)
            player = AudioPlayer(file: audioFile)
            player?.volume = 1.0
            player?.isLooping = false

            playerFader = Fader(player!, gain: 1.0)
            timePitch = TimePitch(playerFader!)
            timePitch?.pitch = pitchData.pitch
            timePitch?.rate = pitchData.rate

            mixer = Mixer(timePitch!, silence)
            engine.output = mixer

            $pitchData
                .sink { [weak self] newData in
                    self?.timePitch?.rate = newData.rate
                    self?.timePitch?.pitch = newData.pitch
                }
                .store(in: &cancellables)

            try engine.start()
            print("✅ AudioKit 엔진 시작 완료")

        } catch {
            print("⚠️ AudioKit Player 실패: \(error)")
            engine.output = silence
        }
    }

    func togglePlayback() {
        guard let player = player else { return }

        if player.isPlaying {
            player.pause()
            isPlaying = false
        } else {
            if !engine.avEngine.isRunning {
                do { try engine.start() } catch { return }
            }
            player.play()
            isPlaying = true
        }
    }

    func stopPlayback() {
        player?.stop()
        isPlaying = false
    }

    private func startTrailUpdateTimer() {
        updateTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { _ in
            DispatchQueue.main.async { self.updateTrail() }
        }
    }

    func update(_ pitch: AUValue, _ amp: AUValue) {
        guard amp > 0.1 else { return }

        data.pitch = pitch
        data.amplitude = amp

        var frequency = pitch
        while frequency > Float(noteFrequencies[noteFrequencies.count - 1]) { frequency /= 2.0 }
        while frequency < Float(noteFrequencies[0]) { frequency *= 2.0 }

        var minDistance: Float = 10000.0
        var index = 0
        for possibleIndex in 0 ..< noteFrequencies.count {
            let distance = fabsf(Float(noteFrequencies[possibleIndex]) - frequency)
            if distance < minDistance {
                index = possibleIndex
                minDistance = distance
            }
        }
        let octave = Int(log2f(pitch / frequency))
        data.noteNameWithSharps = "\(noteNamesWithSharps[index])\(octave)"
        data.noteNameWithFlats = "\(noteNamesWithFlats[index])\(octave)"
    }

    private func updateTrail() {
        let currentTime = Date()
        pitchHistory.removeAll { currentTime.timeIntervalSince($0.timestamp) > 3.0 }

        if data.amplitude > 0.1 && data.pitch > 0 {
            let normalizedY = CGFloat((data.pitch - minPitch) / (maxPitch - minPitch))
            let clampedY = max(0, min(1, normalizedY))
            let newPoint = PitchPoint(x: CGFloat(pitchHistory.count) * 2, y: clampedY, timestamp: currentTime, opacity: 1.0)
            pitchHistory.append(newPoint)
            if pitchHistory.count > 150 { pitchHistory.removeFirst() }
        }
    }

    deinit {
        updateTimer?.invalidate()
        tracker.stop()
        player?.stop()
        engine.stop()
    }
}
