import Foundation
import AudioKit
import CoreGraphics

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

struct TimePitchData {
    var pitch: AUValue
    var rate: AUValue
}
