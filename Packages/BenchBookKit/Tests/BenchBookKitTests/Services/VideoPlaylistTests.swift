import BenchBookCore
import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData
import Testing

/// Reading a YouTube playlist and adding its videos as references (#102).
@MainActor
struct VideoPlaylistTests {
    typealias Video = VideoPlaylist.Video

    // MARK: - Links

    @Test(arguments: [
        ("https://www.youtube.com/playlist?list=PLx0sYbCqOb8TBPRdmBHs5Iftvv9TPboYG", "PLx0sYbCqOb8TBPRdmBHs5Iftvv9TPboYG"),
        ("https://m.youtube.com/playlist?list=UUBJycsmduvYEL83R_U4JriQ", "UUBJycsmduvYEL83R_U4JriQ"),
        ("https://www.youtube.com/watch?v=abc123&list=PLabc-_9&index=3", "PLabc-_9"),
        ("https://youtu.be/abc123?list=PLabc", "PLabc"),
    ])
    func findsThePlaylist(address: String, id: String) throws {
        #expect(VideoPlaylist.playlistID(in: try URL(test: address)) == id)
    }

    @Test(arguments: [
        "https://www.youtube.com/watch?v=abc123",
        "https://www.youtube.com/playlist?list=WL",
        "https://www.youtube.com/playlist?list=LL",
        "https://www.youtube.com/watch?v=abc123&list=RDabc123",
        "https://www.youtube.com/playlist?list=PL%3Cscript%3E",
        "https://example.com/playlist?list=PLabc",
        "https://vimeo.com/showcase/123?list=PLabc",
    ])
    func ignoresOtherLinks(address: String) throws {
        #expect(VideoPlaylist.playlistID(in: try URL(test: address)) == nil)
    }

    @Test func onlyAPlaylistPageIsAPlaylistLink() throws {
        #expect(VideoPlaylist.isPlaylistLink(try URL(test: "https://www.youtube.com/playlist?list=PLabc")))
        // A video watched in a playlist is saved as that video.
        #expect(!VideoPlaylist.isPlaylistLink(try URL(test: "https://www.youtube.com/watch?v=abc123&list=PLabc")))
    }

    // MARK: - Reading the page

    private static func page(_ data: String) -> String {
        """
        <html><head><title>Playlist - YouTube</title></head><body>
        <script nonce="x">var ytInitialData = \(data);</script>
        <script>var other = {"a": 1};</script>
        </body></html>
        """
    }

    private static func lockup(_ id: String, title: String?, channel: String = "Scale Model Shop", length: String = "13:41") -> String {
        let titleJSON = title.map { #""title": {"content": "\#($0)"},"# } ?? ""
        return """
        {"lockupViewModel": {
          "contentImage": {"thumbnailViewModel": {"overlays": [{"thumbnailBottomOverlayViewModel": {"badges": [
            {"thumbnailBadgeViewModel": {"text": "\(length)"}}]}}]}},
          "metadata": {"lockupMetadataViewModel": {\(titleJSON)
            "metadata": {"contentMetadataViewModel": {"metadataRows": [
              {"metadataParts": [{"text": {"content": "\(channel)"}}]},
              {"metadataParts": [{"text": {"content": "1.7M"}}, {"text": {"content": "9h ago"}}]}]}}}},
          "contentId": "\(id)",
          "contentType": "LOCKUP_CONTENT_TYPE_VIDEO"}}
        """
    }

    /// Braces and an escaped quote, as JSON.
    private static let trickyTitle = #"Part 1: Cockpit {and} \"seat\""#

    @Test func readsTheCurrentLayout() throws {
        let html = Self.page("""
        {"metadata": {"playlistMetadataRenderer": {"title": "Tamiya F-16CJ build, part by part"}},
         "contents": {"items": [
           \(Self.lockup("vid-0000001", title: Self.trickyTitle)),
           \(Self.lockup("vid-0000002", title: "Part 2: Intakes", length: "1:02:03")),
           \(Self.lockup("vid-0000001", title: "Part 1 again")),
           \(Self.lockup("vid-gone", title: nil)),
           {"lockupViewModel": {"contentId": "PLother", "contentType": "LOCKUP_CONTENT_TYPE_PLAYLIST",
             "metadata": {"lockupMetadataViewModel": {"title": {"content": "Another playlist"}}}}},
           {"continuationItemViewModel": {"trigger": "CONTINUATION_TRIGGER_ON_ITEM_SHOWN"}}
         ]}}
        """)

        let playlist = try #require(VideoPlaylist.parseYouTubePage(html, id: "PLabc"))

        #expect(playlist.title == "Tamiya F-16CJ build, part by part")
        #expect(playlist.hasMore)
        #expect(playlist.videos == [
            Video(videoID: "vid-0000001", title: "Part 1: Cockpit {and} \"seat\"", channel: "Scale Model Shop", durationSeconds: 821),
            Video(videoID: "vid-0000002", title: "Part 2: Intakes", channel: "Scale Model Shop", durationSeconds: 3723),
        ])
        #expect(playlist.videos[0].watchURL.absoluteString == "https://www.youtube.com/watch?v=vid-0000001")
    }

    @Test func readsTheOlderLayout() throws {
        let html = Self.page("""
        {"contents": {"playlistVideoListRenderer": {"contents": [
          {"playlistVideoRenderer": {"videoId": "old0001", "title": {"runs": [{"text": "Walkaround: "}, {"text": "F-16C"}]},
           "shortBylineText": {"runs": [{"text": "Hangar Tours"}]}, "lengthSeconds": "754"}},
          {"playlistVideoRenderer": {"videoId": "old0002", "title": {"simpleText": "Decals"}}}
        ]}}}
        """)

        let playlist = try #require(VideoPlaylist.parseYouTubePage(html, id: "PLabc"))

        #expect(playlist.title == nil)
        #expect(!playlist.hasMore)
        #expect(playlist.videos == [
            Video(videoID: "old0001", title: "Walkaround: F-16C", channel: "Hangar Tours", durationSeconds: 754),
            Video(videoID: "old0002", title: "Decals"),
        ])
    }

    @Test func aPageWithoutItsDataIsNotRead() {
        #expect(VideoPlaylist.parseYouTubePage("<html><body>Before you continue to YouTube</body></html>", id: "PLabc") == nil)
        #expect(VideoPlaylist.parseYouTubePage(Self.page("{\"unclosed\": ["), id: "PLabc") == nil)
    }

    @Test func keepsAtMostTheLimit() throws {
        let items = (0..<(VideoPlaylist.maxVideos + 5)).map { Self.lockup(String(format: "v%06d", $0), title: "Part \($0)") }
        let html = Self.page(#"{"items": [\#(items.joined(separator: ","))]}"#)

        let playlist = try #require(VideoPlaylist.parseYouTubePage(html, id: "PLabc"))

        #expect(playlist.videos.count == VideoPlaylist.maxVideos)
        #expect(playlist.hasMore)
    }

    // MARK: - Fetching

    private static func fetcher(status: Int, body: String) -> VideoInfoFetcher {
        VideoInfoFetcher { request, rules in
            #expect(request.url?.absoluteString == "https://www.youtube.com/playlist?list=PLabc")
            #expect(rules == .video)
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            return (Data(body.utf8), response)
        }
    }

    @Test func fetchesThePlaylistPage() async throws {
        let html = Self.page(#"{"items": [\#(Self.lockup("vid-0000001", title: "Part 1"))]}"#)
        let playlist = try await Self.fetcher(status: 200, body: html).playlist(id: "PLabc")
        #expect(playlist.videos.map(\.videoID) == ["vid-0000001"])
    }

    @Test func privateOrEmptyPlaylistIsNotFound() async {
        await #expect(throws: LinkInfoError.notFound) {
            try await Self.fetcher(status: 200, body: Self.page(#"{"alerts": [{"alertRenderer": {}}]}"#)).playlist(id: "PLabc")
        }
        await #expect(throws: LinkInfoError.notFound) {
            try await Self.fetcher(status: 404, body: "").playlist(id: "PLabc")
        }
    }

    @Test func unreadablePageOrServerErrorIsUnavailable() async {
        await #expect(throws: LinkInfoError.unavailable) {
            try await Self.fetcher(status: 200, body: "<html>consent</html>").playlist(id: "PLabc")
        }
        await #expect(throws: LinkInfoError.unavailable) {
            try await Self.fetcher(status: 503, body: "").playlist(id: "PLabc")
        }
        await #expect(throws: LinkInfoError.unavailable) {
            try await VideoInfoFetcher { _, _ in throw URLError(.notConnectedToInternet) }.playlist(id: "PLabc")
        }
    }

    // MARK: - Adding videos

    @Test func addsChosenVideosAsVideoLinks() async throws {
        let folder = try TemporaryFolder()
        let library = AssetLibrary(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
        let container = try Fixtures.makeInMemoryContainer()
        let context = container.mainContext
        let project = Fixtures.makeProject("F-16", in: context)
        _ = await ReferenceImporter(context: context, library: library)
            .importItems([.link(url: try URL(test: "https://youtu.be/vid-0000001?t=30"), title: nil)], into: project)
        let coordinator = CaptureCoordinator(context: context, library: library, inbox: nil)

        #expect(ReferenceImporter.hasYouTubeVideo("vid-0000001", in: project))
        #expect(!ReferenceImporter.hasYouTubeVideo("vid-0000002", in: project))

        await coordinator.addPlaylistVideos([
            Video(videoID: "vid-0000002", title: "Part 2: Intakes"),
            Video(videoID: "vid-0000003", title: "Part 3: Paint"),
        ], into: project)

        let videos = project.references.filter { $0.kind == .videoLink }
        #expect(videos.count == 3)
        #expect(Set(videos.compactMap(\.title)) == ["Part 2: Intakes", "Part 3: Paint"])
        #expect(videos.contains { $0.sourcePageURL?.absoluteString == "https://www.youtube.com/watch?v=vid-0000003" })
        #expect(coordinator.report == nil)
        #expect(!context.hasChanges)
    }

    @Test func savingThePlaylistLinkInsteadMakesAWebpage() async throws {
        let folder = try TemporaryFolder()
        let library = AssetLibrary(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
        let container = try Fixtures.makeInMemoryContainer()
        let context = container.mainContext
        let project = Fixtures.makeProject("F-16", in: context)
        let coordinator = CaptureCoordinator(context: context, library: library, inbox: nil)
        let url = try URL(test: "https://www.youtube.com/playlist?list=PLabc")

        await coordinator.savePlaylistLink(PlaylistRequest(playlistID: "PLabc", url: url, project: project))

        let saved = try #require(project.references.first)
        #expect(saved.kind == .webpage)
        #expect(saved.sourcePageURL == url)
    }
}
