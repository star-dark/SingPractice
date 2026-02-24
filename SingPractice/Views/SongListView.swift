import SwiftUI

struct SongListView: View {
    @StateObject private var service = SongService()
    @State private var songs: [Song] = []
    @State private var isLoading = false
    @State private var errorMessage: String? = nil
    @State private var searchText = ""

    var filteredSongs: [Song] {
        guard !searchText.isEmpty else { return songs }
        return songs.filter {
            $0.title.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    VStack(spacing: 16) {
                        ProgressView()
                            .scaleEffect(1.5)
                        Text("곡 목록 불러오는 중...")
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let error = errorMessage {
                    VStack(spacing: 20) {
                        Image(systemName: "wifi.slash")
                            .font(.system(size: 48))
                            .foregroundColor(.orange)
                        Text(error)
                            .multilineTextAlignment(.center)
                            .foregroundColor(.secondary)
                            .padding(.horizontal)
                        Button("다시 시도") {
                            Task { await loadSongs() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if songs.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "music.note.list")
                            .font(.system(size: 48))
                            .foregroundColor(.secondary)
                        Text("곡이 없습니다")
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if filteredSongs.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 48))
                            .foregroundColor(.secondary)
                        Text("'\(searchText)'에 대한 검색 결과가 없습니다")
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(filteredSongs) { song in
                        NavigationLink(value: song) {
                            HStack(spacing: 12) {
                                Image(systemName: "music.note")
                                    .foregroundColor(.blue)
                                    .frame(width: 24)
                                Text(song.title)
                                    .font(.headline)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("SingPractice")
            .searchable(text: $searchText, prompt: "곡 검색")
            .navigationDestination(for: Song.self) { song in
                SongLoadingView(song: song, service: service)
            }
        }
        .task {
            await loadSongs()
        }
    }

    private func loadSongs() async {
        isLoading = true
        errorMessage = nil
        do {
            songs = try await service.fetchSongs()
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}
