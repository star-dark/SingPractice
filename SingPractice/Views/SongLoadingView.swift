import SwiftUI

private enum LoadingPhase {
    case idle
    case downloadingAudio
    case convertingAudio
    case downloadingMIDI
    case ready(audioURL: URL, midiURL: URL)
    case failed(String)
}

struct SongLoadingView: View {
    let song: Song
    let service: SongService

    @State private var phase: LoadingPhase = .idle

    var body: some View {
        switch phase {
        case .idle, .downloadingAudio, .convertingAudio, .downloadingMIDI:
            VStack(spacing: 20) {
                ProgressView()
                    .scaleEffect(1.5)
                Text(loadingText)
                    .foregroundColor(.secondary)
                    .font(.subheadline)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle(song.title)
            .navigationBarTitleDisplayMode(.inline)
            .task { await prepareFiles() }

        case .ready(let audioURL, let midiURL):
            PitchVisualizerView(song: song, audioURL: audioURL, midiURL: midiURL)

        case .failed(let message):
            VStack(spacing: 20) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 48))
                    .foregroundColor(.orange)
                Text(message)
                    .multilineTextAlignment(.center)
                    .foregroundColor(.secondary)
                    .padding(.horizontal)
                Button("다시 시도") {
                    Task { await prepareFiles() }
                }
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle(song.title)
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var loadingText: String {
        switch phase {
        case .downloadingAudio: return "오디오 다운로드 중..."
        case .convertingAudio:  return "오디오 변환 중..."
        case .downloadingMIDI:  return "MIDI 다운로드 중..."
        default:                return "준비 중..."
        }
    }

    private func prepareFiles() async {
        do {
            // 1) WAV 캐시가 이미 있으면 다운로드+변환 스킵
            let wavURL = service.wavCacheURL(for: song)
            if !FileManager.default.fileExists(atPath: wavURL.path) {
                // 2) MP3 다운로드 (캐시 확인 포함)
                phase = .downloadingAudio
                let mp3URL = try await service.downloadFile(
                    from: song.melodyUrl,
                    fileName: service.mp3CacheFileName(for: song)
                )

                // 3) 오디오 → WAV 변환 (MP3, MP4/AAC 등 모든 포맷 지원)
                phase = .convertingAudio
                try await service.convertAudioToWav(inputURL: mp3URL, wavURL: wavURL)
            }

            // 4) MIDI 다운로드 (캐시 확인 포함)
            phase = .downloadingMIDI
            let midiURL = try await service.downloadFile(
                from: song.midiUrl,
                fileName: service.midiCacheFileName(for: song)
            )

            phase = .ready(audioURL: wavURL, midiURL: midiURL)
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }
}
