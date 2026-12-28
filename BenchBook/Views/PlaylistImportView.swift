import BenchBookCore
import BenchBookModel
import BenchBookServices
import BenchBookUI
import SwiftUI

/// Lists a YouTube playlist's videos so the user can choose which to add to
/// the project, each as its own video link. Videos already in the project are
/// shown but can't be chosen.
struct PlaylistImportView: View {
    let request: PlaylistRequest

    @Environment(\.captureCoordinator) private var captureCoordinator
    @Environment(\.dismiss) private var dismiss
    @State private var playlist: VideoPlaylist?
    @State private var failure: LinkInfoError?
    @State private var chosen = Set<String>()
    @State private var isAdding = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            buttons
        }
        .frame(minWidth: 520, idealWidth: 560, minHeight: 420, idealHeight: 560)
        .task(id: request.id) { await load() }
    }

    // MARK: - Parts

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(playlist?.title ?? String(localized: "YouTube Playlist"))
                .font(.headline)
                .lineLimit(2)
            if let playlist {
                Text(summary(for: playlist))
                    .foregroundStyle(.secondary)
            } else {
                Text("Add Videos to “\(request.project.name)”", comment: "Under the title of the sheet that adds a playlist's videos")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
    }

    @ViewBuilder
    private var content: some View {
        if let playlist {
            List(playlist.videos) { video in
                row(video)
            }
            .listStyle(.inset)
        } else if let failure {
            ContentUnavailableView {
                Label("Couldn't Read the Playlist", systemImage: "exclamationmark.triangle")
            } description: {
                switch failure {
                case .notFound:
                    Text("The playlist is private, empty or no longer on YouTube.")
                case .unavailable:
                    Text("BenchBook couldn't reach YouTube, or YouTube changed its page. Check that you're online and try again.")
                }
            } actions: {
                Button("Try Again") { Task { await load() } }
            }
        } else {
            ProgressView("Reading the playlist…")
        }
    }

    private func row(_ video: VideoPlaylist.Video) -> some View {
        let isSaved = ReferenceImporter.hasYouTubeVideo(video.videoID, in: request.project)
        return Toggle(isOn: Binding(
            get: { isSaved || chosen.contains(video.videoID) },
            set: { isOn in
                if isOn { chosen.insert(video.videoID) } else { chosen.remove(video.videoID) }
            }
        )) {
            HStack(spacing: 12) {
                AsyncImage(url: video.posterURL) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Rectangle().fill(.quaternary)
                }
                .frame(width: 96, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(video.title ?? video.videoID)
                        .lineLimit(2)
                    Text(details(for: video, isSaved: isSaved))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.vertical, 2)
        }
        .toggleStyle(.checkbox)
        .disabled(isSaved || isAdding)
    }

    private var buttons: some View {
        HStack {
            if let playlist {
                Button(chosen.count == addableIDs(in: playlist).count ? "Select None" : "Select All") {
                    let all = addableIDs(in: playlist)
                    chosen = chosen.count == all.count ? [] : all
                }
                .disabled(addableIDs(in: playlist).isEmpty || isAdding)
            } else if failure != nil {
                Button("Save Link Instead") {
                    let request = request
                    Task { await captureCoordinator?.savePlaylistLink(request) }
                    dismiss()
                }
                .help("Save the playlist's link as a webpage")
            }
            Spacer()
            Button("Cancel", role: .cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button("Add \(chosen.count) Videos", action: add)
                .keyboardShortcut(.defaultAction)
                .disabled(chosen.isEmpty || isAdding)
        }
        .padding(16)
    }

    // MARK: - Text

    private func summary(for playlist: VideoPlaylist) -> String {
        let saved = playlist.videos.count - addableIDs(in: playlist).count
        var parts = [String(localized: "\(playlist.videos.count) videos", comment: "Number of videos in a YouTube playlist")]
        if saved > 0 {
            parts.append(String(localized: "\(saved) already in this project", comment: "After the number of videos in a playlist"))
        }
        if playlist.hasMore {
            parts.append(String(localized: "YouTube lists only the first \(playlist.videos.count)",
                                comment: "The playlist has more videos than YouTube's page shows"))
        }
        return parts.joined(separator: " · ")
    }

    private func details(for video: VideoPlaylist.Video, isSaved: Bool) -> String {
        var parts: [String] = []
        if isSaved {
            parts.append(String(localized: "Already in this project", comment: "Beside a playlist video the project has"))
        }
        if let channel = video.channel { parts.append(channel) }
        if let duration = video.durationSeconds { parts.append(VideoLink.format(seconds: duration)) }
        return parts.joined(separator: " · ")
    }

    // MARK: - Actions

    private func addableIDs(in playlist: VideoPlaylist) -> Set<String> {
        Set(playlist.videos.map(\.videoID).filter { !ReferenceImporter.hasYouTubeVideo($0, in: request.project) })
    }

    private func load() async {
        failure = nil
        do {
            let loaded = try await VideoInfoFetcher().playlist(id: request.playlistID)
            playlist = loaded
            chosen = addableIDs(in: loaded)
        } catch {
            failure = error as? LinkInfoError ?? .unavailable
        }
    }

    private func add() {
        guard let playlist, let captureCoordinator else { return }
        let videos = playlist.videos.filter { chosen.contains($0.videoID) }
        let project = request.project
        isAdding = true
        Task {
            await captureCoordinator.addPlaylistVideos(videos, into: project)
            dismiss()
        }
    }
}
