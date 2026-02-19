import Foundation
import AudioKit
import AudioKitEX
import SoundpipeAudioKit
import Combine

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
        trackTimer.invalidate()
        let base: Double = (20 + (8.0 / 10.0) + (1.0 / 30.0))
        let inverse: Double = 1.0 / base
        let multiplier: Double = inverse * 60 * (10_000 / Double(50_000.0))
        sequencer.play()
        trackTimer = Timer.scheduledTimer(timeInterval: multiplier * (1 / lastTempo),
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
