import Foundation
import AVFoundation

enum SongServiceError: Error, LocalizedError {
    case invalidURL
    case networkError(Error)
    case downloadFailed(Error)
    case decodingFailed(Error)
    case conversionFailed(Error)
    case noAudioTrack

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "잘못된 URL입니다."
        case .networkError(let e):
            return "네트워크 오류: \(e.localizedDescription)"
        case .downloadFailed(let e):
            return "다운로드 실패: \(e.localizedDescription)"
        case .decodingFailed(let e):
            return "데이터 파싱 실패: \(e.localizedDescription)"
        case .conversionFailed(let e):
            return "변환 실패: \(e.localizedDescription)"
        case .noAudioTrack:
            return "오디오 트랙을 찾을 수 없습니다."
        }
    }
}

class SongService: ObservableObject {
    static let workerBaseURL = "https://r2-music-search.den1116.workers.dev"
    static let catalogURL = "\(workerBaseURL)/catalog"

    private var cachesDirectory: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    }

    // MARK: - Fetch Song List

    func fetchSongs() async throws -> [Song] {
        guard let url = URL(string: Self.catalogURL) else {
            throw SongServiceError.invalidURL
        }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let response = try JSONDecoder().decode(CatalogResponse.self, from: data)
            return response.items
        } catch let error as DecodingError {
            throw SongServiceError.decodingFailed(error)
        } catch {
            throw SongServiceError.networkError(error)
        }
    }

    // MARK: - Download File

    /// 파일을 Caches 디렉토리에 다운로드. 이미 있으면 캐시된 파일 반환.
    /// HTTP 상태 코드를 검증해 에러 응답이 파일로 저장되는 것을 방지합니다.
    func downloadFile(from remoteURLString: String, fileName: String) async throws -> URL {
        guard let remoteURL = URL(string: remoteURLString) else {
            throw SongServiceError.invalidURL
        }
        let localURL = cachesDirectory.appendingPathComponent(fileName)

        if FileManager.default.fileExists(atPath: localURL.path) {
            return localURL
        }

        do {
            let (tempURL, response) = try await URLSession.shared.download(from: remoteURL)

            // HTTP 상태 코드 검증 — 2xx 이외는 실패 처리
            if let http = response as? HTTPURLResponse,
               !(200..<300).contains(http.statusCode) {
                throw URLError(
                    .badServerResponse,
                    userInfo: [NSLocalizedDescriptionKey: "서버 오류 (HTTP \(http.statusCode))"]
                )
            }

            if FileManager.default.fileExists(atPath: localURL.path) {
                try FileManager.default.removeItem(at: localURL)
            }
            try FileManager.default.moveItem(at: tempURL, to: localURL)
            return localURL
        } catch {
            throw SongServiceError.downloadFailed(error)
        }
    }

    // MARK: - 오디오 → WAV 변환

    /// MP3, MP4/AAC, M4A 등 모든 AVFoundation 지원 포맷을 WAV(PCM)로 변환합니다.
    /// AVAssetReader + AVAssetWriter를 사용해 파일 확장자에 관계없이 동작합니다.
    func convertAudioToWav(inputURL: URL, wavURL: URL) async throws {
        let asset = AVURLAsset(url: inputURL)

        // 오디오 트랙 로드
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        guard let audioTrack = audioTracks.first else {
            throw SongServiceError.noAudioTrack
        }

        let pcmSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 44100.0,
            AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]

        if FileManager.default.fileExists(atPath: wavURL.path) {
            try FileManager.default.removeItem(at: wavURL)
        }

        let reader = try AVAssetReader(asset: asset)
        let readerOutput = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: pcmSettings)
        reader.add(readerOutput)

        let writer = try AVAssetWriter(outputURL: wavURL, fileType: .wav)
        let writerInput = AVAssetWriterInput(mediaType: .audio, outputSettings: pcmSettings)
        writer.add(writerInput)

        reader.startReading()
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)

        // 비동기 읽기/쓰기 루프
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            writerInput.requestMediaDataWhenReady(on: DispatchQueue.global(qos: .userInitiated)) {
                while writerInput.isReadyForMoreMediaData {
                    if let sample = readerOutput.copyNextSampleBuffer() {
                        writerInput.append(sample)
                    } else {
                        // 모든 샘플 소진 → 완료
                        writerInput.markAsFinished()
                        writer.finishWriting {
                            if writer.status == .failed {
                                continuation.resume(throwing: SongServiceError.conversionFailed(
                                    writer.error ?? NSError(domain: "AVAssetWriter", code: -1,
                                                            userInfo: [NSLocalizedDescriptionKey: "쓰기 실패"])
                                ))
                            } else {
                                continuation.resume()
                            }
                        }
                        return
                    }
                }
            }
        }

        if reader.status == .failed {
            throw SongServiceError.conversionFailed(
                reader.error ?? NSError(domain: "AVAssetReader", code: -1,
                                        userInfo: [NSLocalizedDescriptionKey: "읽기 실패"])
            )
        }
    }

    // MARK: - 파일명 헬퍼

    /// "melody/사랑했잖아.mp3" → "사랑했잖아.mp3"
    func mp3CacheFileName(for song: Song) -> String {
        song.melodyKey.components(separatedBy: "/").last ?? song.melodyKey
    }

    /// "사랑했잖아.mp3" → "사랑했잖아.wav"
    func wavCacheFileName(for song: Song) -> String {
        let name = mp3CacheFileName(for: song)
        if let dotIndex = name.lastIndex(of: ".") {
            return String(name[..<dotIndex]) + ".wav"
        }
        return name + ".wav"
    }

    /// "midi/사랑했잖아.mid" → "사랑했잖아.mid"
    func midiCacheFileName(for song: Song) -> String {
        song.midiKey.components(separatedBy: "/").last ?? song.midiKey
    }

    func wavCacheURL(for song: Song) -> URL {
        cachesDirectory.appendingPathComponent(wavCacheFileName(for: song))
    }

    func mp3CacheURL(for song: Song) -> URL {
        cachesDirectory.appendingPathComponent(mp3CacheFileName(for: song))
    }

    func midiCacheURL(for song: Song) -> URL {
        cachesDirectory.appendingPathComponent(midiCacheFileName(for: song))
    }
}
