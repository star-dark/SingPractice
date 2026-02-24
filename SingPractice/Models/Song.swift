import Foundation

struct Song: Identifiable, Codable, Hashable {
    let title: String
    let melodyKey: String   // e.g. "melody/사랑했잖아.mp3"
    let midiKey: String     // e.g. "midi/사랑했잖아.mid"
    let melodyUrl: String   // Worker /object URL
    let midiUrl: String     // Worker /object URL

    var id: String { melodyKey }
}

struct CatalogResponse: Codable {
    let items: [Song]
    let count: Int
}
