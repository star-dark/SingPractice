import SwiftUI
import AudioKit
import AudioKitEX
import Combine

// MARK: - NoteView (UIView)
class NoteView: UIView {
    var viewModel: MyMIDITrackViewModel?
    var cancellable = Set<AnyCancellable>()

    func addViewModel(_ withModel: MyMIDITrackViewModel) {
        self.viewModel = withModel
        self.viewModel?.$trackPosition
            .sink(receiveValue: { [unowned self] pixelValue in
                self.frame.origin.x = pixelValue
            }).store(in: &cancellable)
    }
}

// MARK: - NotesModel (UIViewRepresentable)
struct NotesModel: UIViewRepresentable {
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
                uiView.subviews.forEach({ $0.removeFromSuperview() })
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

// MARK: - MyMIDITrackView (SwiftUI View)
public struct MyMIDITrackView: View {
    @EnvironmentObject var viewModel: MyMIDITrackViewModel
    @Binding var fileURL: URL?
    var trackNumber: Int
    let trackWidth: CGFloat
    let trackHeight: CGFloat

    public init(fileURL: Binding<URL?>,
                trackNumber: Int,
                trackWidth: CGFloat,
                trackHeight: CGFloat) {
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
