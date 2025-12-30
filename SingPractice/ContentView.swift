import SwiftUI
import AVFoundation
import AudioKit
import AudioKitEX
import AudioKitUI
import AudioToolbox
import SoundpipeAudioKit
import Combine
import Foundation
struct TunerData {
    var pitch: Float = 0.0
    var amplitude: Float = 0.0
    var noteNameWithSharps = "-"
    var noteNameWithFlats = "-"
}

struct PitchPoint {
    let x: CGFloat
    let y: CGFloat
    let timestamp: Date
    let opacity: Double
}

class NoteView: UIView {
    var viewModel: MyMIDITrackViewModel?
    var cancellable = Set<AnyCancellable>()

    func addViewModel( _ withModel: MyMIDITrackViewModel) {
        self.viewModel = withModel
        self.viewModel?.$trackPosition
            .sink(receiveValue: { [unowned self] pixelValue in
                self.frame.origin.x = pixelValue
            }).store(in: &cancellable)
    }
}

struct NotesModel: ViewRepresentable {
    @Binding var fileURL: URL?
    var viewModel: MyMIDITrackViewModel
    let trackNumber: Int
    let trackHeight: CGFloat
    let noteZoom: CGFloat = 50_000.0
    func makeUIView(context: Context) -> some UIView {
        if let fileURL = fileURL {
            let noteMap = MIDIFileTrackNoteMap(midiFile: MIDIFile(url: fileURL), trackNumber: trackNumber)
            let length = CGFloat(noteMap.endOfTrack) * noteZoom
            let view = NoteView(frame: CGRect(x: 0, y: 0, width: length, height: trackHeight))
            view.addViewModel(viewModel)
            populateViewNotes(view, context: context, noteMap: noteMap)
            return view
        } else {
            let view = NoteView()
            view.addViewModel(viewModel)
            return view
        }
    }

    func updateUIView(_ uiView: UIViewType, context: Context) {
        if let fileURL = fileURL {
            let noteMap = MIDIFileTrackNoteMap(midiFile: MIDIFile(url: fileURL), trackNumber: trackNumber)
            let length = CGFloat(noteMap.endOfTrack) * noteZoom
            uiView.frame.size.width = length
            uiView.frame.size.height = trackHeight
            uiView.frame.origin.y = 0
            uiView.frame.origin.x = 0
            populateViewNotes(uiView, context: context, noteMap: noteMap)
        } else {
            if uiView.subviews.count > 0 {
                uiView.subviews.forEach({ $0.removeFromSuperview()})
            }
            uiView.frame.size.width = 0
            uiView.frame.size.height = 0
            uiView.frame.origin.y = 0
            uiView.frame.origin.x = 0
            viewModel.trackPosition = 0
        }
    }
    

    func populateViewNotes(_ uiView: UIView, context: Context, noteMap: MIDIFileTrackNoteMap) {
        let noteList = noteMap.noteList
        let low = noteMap.loNote
        let range = noteMap.noteRange
        let noteh = trackHeight / CGFloat(range)
        let maxh = trackHeight - noteh
        for note in noteList {
            let noteNumber = note.noteNumber - low
            let noteStart = note.noteStartTime
            let noteDuration = note.noteDuration
            let noteLength = CGFloat(noteDuration) * noteZoom
            let notePosition = CGFloat(noteStart) * noteZoom
            let noteLevel = (maxh - (CGFloat(noteNumber) * noteh))
            let singleNoteRect = CGRect(x: notePosition, y: noteLevel, width: noteLength, height: noteh)
            let singleNoteView = UIView(frame: singleNoteRect)
            singleNoteView.backgroundColor = UIColor.secondarySystemBackground
            singleNoteView.layer.cornerRadius = noteh * 0.5
            singleNoteView.clipsToBounds = true
            uiView.addSubview(singleNoteView)
        }
    }
}

public class MyMIDITrackViewModel: ObservableObject {
    @Published var trackPosition: CGFloat = 0.0
    let engine = AudioEngine()
    var lastTempo: Double = 0.0
    var sequencer: AppleSequencer = AppleSequencer()
    var sampler: MIDISampler = MIDISampler()
    var trackTimer: Timer = Timer()
    public init() {
        engine.output = Reverb(sampler, dryWetMix: 0.2)
    }

    public func startEngine() {
        do {
            try engine.start()
        } catch {
        }
    }
    public func stopEngine() {
        engine.stop()
    }

    public func play() {
        let base: Double = (20 + (8.0 / 10.0) + (1.0 / 30.0))
        let inverse: Double = 1.0 / base
        let multiplier: Double = inverse * 60 * (10_000 / Double(50_000.0))
        sequencer.play()
        trackTimer = Timer.scheduledTimer(timeInterval: multiplier * (1/lastTempo),
                                          target: self, selector: #selector(self.update),
                                          userInfo: nil, repeats: true)
        RunLoop.main.add(trackTimer, forMode: .common)
    }

    public func stop() {
        sequencer.stop()
        trackTimer.invalidate()
    }

    @objc func update() {
        if lastTempo != sequencer.tempo && sequencer.allTempoEvents.count > 1 {
            lastTempo = sequencer.tempo
            trackTimer.invalidate()
            play()
        }
        trackPosition -= 1
    }

    public func loadSequencerFile(fileURL: URL) {
        sequencer.loadMIDIFile(fromURL: fileURL)
        if sequencer.allTempoEvents.isNotEmpty {
            lastTempo = sequencer.allTempoEvents[0].1
        } else {
            lastTempo = sequencer.tempo
        }
        sequencer.setGlobalMIDIOutput(sampler.midiIn)
        do {
            try sampler.loadSoundFont("UprightPianoKW-20190703", preset: 0, bank: 0)
        } catch {
        }
    }
}

public struct MyMIDITrackView: View {
    @EnvironmentObject var viewModel: MyMIDITrackViewModel
    @Binding var fileURL: URL?
    var trackNumber: Int
    let trackWidth: CGFloat
    let trackHeight: CGFloat

    public init(fileURL: Binding<URL?>,
                trackNumber: Int,
                trackWidth: CGFloat,
                trackHeight: CGFloat
    ) {
        _fileURL = fileURL
        self.trackNumber = trackNumber
        self.trackWidth = trackWidth
        self.trackHeight = trackHeight
    }

    public var body: some View {
        ZStack {
            NotesModel(fileURL: $fileURL, viewModel: viewModel, trackNumber: trackNumber, trackHeight: trackHeight)
        }
        .frame(width: trackWidth, height: trackHeight, alignment: .center)
    }
}

class AudioRecorderManager: ObservableObject, HasAudioEngine {
    @Published var data = TunerData()
    @Published var pitchHistory: [PitchPoint] = []
    @Published var isPlaying = false
    @StateObject var viewModel = MIDITrackViewModel()
    
    let engine = AudioEngine()
    let initialDevice: Device
    let mic: AudioEngine.InputNode
    let tappableNodeA: Fader
    let tappableNodeB: Fader
    let tappableNodeC: Fader
    let silence: Fader
    var tracker: PitchTap!
    
    // AudioKit Player 추가
    var player: AudioPlayer?
    var playerFader: Fader?
    var mixer: Mixer?
    
    // AVAudioPlayer로 폴백
    var avPlayer: AVAudioPlayer?
    
    let noteFrequencies = [16.35, 17.32, 18.35, 19.45, 20.6, 21.83, 23.12, 24.5, 25.96, 27.5, 29.14, 30.87]
    let noteNamesWithSharps = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]
    let noteNamesWithFlats = ["C", "D♭", "D", "E♭", "E", "F", "G♭", "G", "A♭", "A", "B♭", "B"]
    
    let minPitch: Float = 80.0
    let maxPitch: Float = 800.0
    private var updateTimer: Timer?
    
    init() {
        // AudioKit 전용 오디오 세션 설정
        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(
                .playAndRecord,
                mode: .default,
                options: [
                    .defaultToSpeaker,
                    .mixWithOthers
                ]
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
        
        // 노래 파일 로드 시도
        setupAudioPlayer()
        // midi 파일 로드
        guard let midiurl = URL(string:"https://pub-cac2af06737f4edeb63de2e621719226.r2.dev/...%EC%82%AC%EB%9E%91%ED%96%88%EC%9E%96%EC%95%84...%20-%20%EB%A6%B0") else { fatalError("MIDIFile 생성 실패") }
        let midifile = MIDIFile(url: midiurl)
        let notemap = MIDIFileTrackNoteMap(midiFile: midifile, trackNumber: 0)
        print("총 노트 개수: \(notemap.noteList.count)")
        print("음역대: \(notemap.noteRange) 반음")
        print("트랙 길이: \(notemap.endOfTrack)초")
        // PitchTap 설정
        tracker = PitchTap(mic) { pitch, amp in
            DispatchQueue.main.async {
                self.update(pitch[0], amp[0])
            }
        }
        
        tracker.start()
        startTrailUpdateTimer()
        
        // 🎵 init에서 자동으로 노래 재생 시작
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            self.autoStartPlayback()
        }
    }
    private func autoStartPlayback() {
        guard let player = player else {
            print("❌ 플레이어가 초기화되지 않았습니다")
            return
        }
        
        print("🎵 자동 재생 시작...")
        print("🔍 엔진 상태:")
        print("   - 엔진 실행 중: \(engine.avEngine.isRunning)")
        print("   - 플레이어 준비: \(player.isStarted)")
        
        // 엔진이 멈춰있으면 시작
        if !engine.avEngine.isRunning {
            print("🔄 AudioKit 엔진 시작 중...")
            do {
                try engine.start()
                print("✅ AudioKit 엔진 시작됨")
            } catch {
                print("❌ AudioKit 엔진 시작 실패: \(error)")
                return
            }
        }
        
        // 플레이어 시작
        player.play()
        isPlaying = true
        
        print("▶️ 자동 재생 완료")
        print("   - Volume: \(player.volume)")
        print("   - IsPlaying: \(player.isPlaying)")
        print("   - IsStarted: \(player.isStarted)")
        
        // 1초 후 상태 재확인
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            print("🔍 1초 후 재생 상태:")
            print("   - IsPlaying: \(player.isPlaying)")
            print("   - 엔진 실행 중: \(self.engine.avEngine.isRunning)")
            
            if !player.isPlaying {
                print("⚠️ 재생이 멈췄습니다. 다시 시도...")
                player.play()
            }
        }
    }
    
    private func setupAudioPlayer() {
        guard let songURL = Bundle.main.url(forResource: "사랑했잖아...-린", withExtension: "wav") else {
            print("❌ vocals.wav 파일을 찾을 수 없습니다")
            print("📁 Bundle 경로: \(Bundle.main.bundlePath)")
            engine.output = silence
            return
        }
        
        print("✅ 파일 경로 확인: \(songURL.path)")
        
        do {
            let audioFile = try AVAudioFile(forReading: songURL)
            player = AudioPlayer(file: audioFile)
            player?.volume = 1.0
            player?.isLooping = false
            
            // 중요: Fader로 볼륨 조절 가능하게
            playerFader = Fader(player!, gain: 1.0)
            
            // Mixer로 플레이어와 마이크(silence) 믹싱
            mixer = Mixer(playerFader!, silence)
            engine.output = mixer
            
            print("✅ AudioKit Player로 파일 로드 성공")
            print("   샘플레이트: \(audioFile.fileFormat.sampleRate) Hz")
            print("   채널: \(audioFile.fileFormat.channelCount)")
            print("   길이: \(Double(audioFile.length) / audioFile.fileFormat.sampleRate) 초")
            
            // 🔥 중요: 엔진 시작
            do {
                try engine.start()
                print("✅ AudioKit 엔진 시작 완료")
            } catch {
                print("❌ AudioKit 엔진 시작 실패: \(error)")
            }
            
        } catch {
            print("⚠️ AudioKit Player 실패: \(error)")
            engine.output = silence
        }
    }
    
    func togglePlayback() {
        guard let player = player else {
            print("❌ 플레이어가 초기화되지 않았습니다")
            return
        }
        
        if player.isPlaying {
            player.pause()
            isPlaying = false
            print("⏸️ 재생 일시정지")
        } else {
            // 엔진 상태 확인
            print("🔍 엔진 상태:")
            print("   - 엔진 실행 중: \(engine.avEngine.isRunning)")
            print("   - 플레이어 준비: \(player.isStarted)")
            
            // 엔진이 멈춰있으면 재시작
            if !engine.avEngine.isRunning {
                print("🔄 AudioKit 엔진 재시작 중...")
                do {
                    try engine.start()
                    print("✅ AudioKit 엔진 시작됨")
                } catch {
                    print("❌ AudioKit 엔진 시작 실패: \(error)")
                    return
                }
            }
            
            // 플레이어 시작
            player.play()
            isPlaying = true
            
            print("▶️ 재생 시작")
            print("   - Volume: \(player.volume)")
            print("   - IsPlaying: \(player.isPlaying)")
            print("   - IsStarted: \(player.isStarted)")
            
            // 0.5초 후 상태 재확인
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                print("🔍 0.5초 후 상태:")
                print("   - IsPlaying: \(player.isPlaying)")
                print("   - 엔진 실행 중: \(self.engine.avEngine.isRunning)")
            }
        }
    }
    
    func stopPlayback() {
        player?.stop()
        isPlaying = false
        print("⏹️ 재생 중지")
    }
    
    private func startTrailUpdateTimer() {
        updateTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { _ in
            DispatchQueue.main.async {
                self.updateTrail()
            }
        }
    }
    
    func update(_ pitch: AUValue, _ amp: AUValue) {
        guard amp > 0.1 else { return }

        data.pitch = pitch
        data.amplitude = amp

        var frequency = pitch
        while frequency > Float(noteFrequencies[noteFrequencies.count - 1]) {
            frequency /= 2.0
        }
        while frequency < Float(noteFrequencies[0]) {
            frequency *= 2.0
        }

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
            
            let newPoint = PitchPoint(
                x: CGFloat(pitchHistory.count) * 2,
                y: clampedY,
                timestamp: currentTime,
                opacity: 1.0
            )
            
            pitchHistory.append(newPoint)
            
            if pitchHistory.count > 150 {
                pitchHistory.removeFirst()
            }
        }
    }
    
    deinit {
        updateTimer?.invalidate()
        tracker.stop()
        player?.stop()
        engine.stop()
    }
}

struct PitchVisualizerView: View {
    @StateObject var conductor = AudioRecorderManager()
    @StateObject var midiTrackViewModel = MyMIDITrackViewModel()
    @State private var spherePosition: CGFloat = 0.5
    @State private var animationOffset: CGFloat = 0
    @State var isPlaying = false
    
    @State private var midiurl = URL(string:"https://pub-cac2af06737f4edeb63de2e621719226.r2.dev/...%EC%82%AC%EB%9E%91%ED%96%88%EC%9E%96%EC%95%84...%20-%20%EB%A6%B0")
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
                    // 정보 표시 패널
                    InfoPanel(conductor: conductor)
                        .padding()
                    
                    Spacer()
                        
                    // 재생 컨트롤
                    PlaybackControls(conductor: conductor)
                        .padding()
                }
                
                // 궤적 그리기
                TrailView(pitchHistory: conductor.pitchHistory, geometry: geometry).allowsHitTesting(false)
                MyMIDITrackView(fileURL: $midiurl, trackNumber: 0,trackWidth: geometry.size.width, trackHeight: geometry.size.height)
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
                    .animation(
                        .easeInOut(duration: 0.1),
                        value: spherePosition
                    )
                    .allowsHitTesting(false)
            }
        }
        .onReceive(conductor.$data) { data in
            updateSpherePosition(data: data)
        }
        .onAppear {
            conductor.start()
            startFloatingAnimation()
//            midiTrackViewModel.startEngine()
            if let midiurl = URL(string:"https://pub-cac2af06737f4edeb63de2e621719226.r2.dev/...%EC%82%AC%EB%9E%91%ED%96%88%EC%9E%96%EC%95%84...%20-%20%EB%A6%B0"){
                midiTrackViewModel.loadSequencerFile(fileURL: midiurl)
                midiTrackViewModel.play()
            }
        }
        .onDisappear {
            conductor.stop()
        }
        .onTapGesture {
            isPlaying.toggle()
        }
        .onChange(of: isPlaying, perform: { newValue in
            if newValue == true {
                midiTrackViewModel.play()
            } else {
                midiTrackViewModel.stop()
            }
        })
        .environmentObject(midiTrackViewModel)
    }
    
    private func updateSpherePosition(data: TunerData) {
        guard data.amplitude > 0.1 && data.pitch > 0 else { return }
        
        let normalizedPitch = (data.pitch - conductor.minPitch) / (conductor.maxPitch - conductor.minPitch)
        let clampedPitch = max(0, min(1, normalizedPitch))
        
        spherePosition = CGFloat(clampedPitch)
    }
    
    private func startFloatingAnimation() {
        withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) {
            animationOffset = 20
        }
    }
}

struct PlaybackControls: View {
    @ObservedObject var conductor: AudioRecorderManager
    
    var body: some View {
        HStack(spacing: 30) {
            Button(action: {
                print("🔘 정지 버튼 클릭됨")
                conductor.stopPlayback()
            }) {
                Image(systemName: "stop.fill")
                    .font(.system(size: 30))
                    .foregroundColor(.white)
                    .frame(width: 60, height: 60)
                    .background(Color.red.opacity(0.8))
                    .clipShape(Circle())
                    .shadow(radius: 5)
            }
            .buttonStyle(PlainButtonStyle()) // 버튼 스타일 명시
            
            Button(action: {
                print("🔘 재생/일시정지 버튼 클릭됨")
                conductor.togglePlayback()
            }) {
                Image(systemName: conductor.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 40))
                    .foregroundColor(.white)
                    .frame(width: 80, height: 80)
                    .background(
                        LinearGradient(
                            colors: [.purple, .blue],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(Circle())
                    .shadow(radius: 10)
            }
            .buttonStyle(PlainButtonStyle()) // 버튼 스타일 명시
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(.ultraThinMaterial)
                .shadow(radius: 10)
        )
    }
}

struct TrailView: View {
    let pitchHistory: [PitchPoint]
    let geometry: GeometryProxy
    
    var body: some View {
        Canvas { context, size in
            let currentTime = Date()
            
            for (index, point) in pitchHistory.enumerated() {
                let age = currentTime.timeIntervalSince(point.timestamp)
                let opacity = max(0, 1.0 - age / 3.0)
                
                if opacity > 0 {
                    let x = size.width - CGFloat(pitchHistory.count - index) * 3 - 250
                    let y = size.height * (1 - point.y)
                    
                    let color = Color.blue.opacity(opacity * 0.6)
                    let radius = 3.0 + (opacity * 2.0)
                    
                    context.fill(
                        Path(ellipseIn: CGRect(
                            x: x - radius/2,
                            y: y - radius/2,
                            width: radius,
                            height: radius
                        )),
                        with: .color(color)
                    )
                }
            }
            
            if pitchHistory.count > 1 {
                var path = Path()
                let firstPoint = pitchHistory[0]
                let firstX = size.width - CGFloat(pitchHistory.count) * 3 - 250
                let firstY = size.height * (1 - firstPoint.y)
                path.move(to: CGPoint(x: firstX, y: firstY))
                
                for (index, point) in pitchHistory.enumerated().dropFirst() {
                    let x = size.width - CGFloat(pitchHistory.count - index) * 3 - 250
                    let y = size.height * (1 - point.y)
                    path.addLine(to: CGPoint(x: x, y: y))
                }
                
                context.stroke(path, with: .color(Color.blue.opacity(0.3)), lineWidth: 2)
            }
        }
    }
}

struct InfoPanel: View {
    @ObservedObject var conductor: AudioRecorderManager
    
    var body: some View {
        VStack(spacing: 15) {
            HStack {
                VStack(alignment: .leading) {
                    Text("주파수")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text("\(conductor.data.pitch, specifier: "%.1f") Hz")
                        .font(.title2)
                        .bold()
                }
                
                Spacer()
                
                VStack(alignment: .trailing) {
                    Text("음계")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text("\(conductor.data.noteNameWithSharps)")
                        .font(.title2)
                        .bold()
                }
            }
            
            VStack(alignment: .leading) {
                Text("음량")
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                GeometryReader { geometry in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.gray.opacity(0.3))
                        .frame(height: 8)
                    
                    RoundedRectangle(cornerRadius: 4)
                        .fill(LinearGradient(
                            colors: [.green, .yellow, .red],
                            startPoint: .leading,
                            endPoint: .trailing
                        ))
                        .frame(
                            width: geometry.size.width * CGFloat(min(1.0, conductor.data.amplitude)),
                            height: 8
                        )
                }
                .frame(height: 8)
            }
            
            if conductor.isPlaying {
                HStack {
                    Image(systemName: "music.note")
                        .foregroundColor(.purple)
                    Text("재생 중")
                        .font(.caption)
                        .foregroundColor(.purple)
                }
            }
            
            InputDevicePicker(device: conductor.initialDevice)
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 15)
                .fill(.regularMaterial)
                .shadow(radius: 10)
        )
    }
}

struct InputDevicePicker: View {
    @State var device: Device

    var body: some View {
        Picker("입력: \(device.deviceID)", selection: $device) {
            ForEach(getDevices(), id: \.self) {
                Text($0.deviceID)
            }
        }
        .pickerStyle(MenuPickerStyle())
        .onChange(of: device, perform: setInputDevice)
    }

    func getDevices() -> [Device] {
        AudioEngine.inputDevices.compactMap { $0 }
    }

    func setInputDevice(to device: Device) {
        do {
            try AudioEngine.setInputDevice(device)
        } catch let err {
            print(err)
        }
    }
}

struct AudioLevelView: View {
    var body: some View {
        PitchVisualizerView()
    }
}
