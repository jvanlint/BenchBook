import BenchBookCore
import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData
import Testing

/// A timestamped link to a video already in the project adds a moment to it,
/// instead of a second copy of the video (#95).
@MainActor
struct VideoMomentCaptureTests {
    let folder: TemporaryFolder
    let library: AssetLibrary
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    var importer: ReferenceImporter { ReferenceImporter(context: context, library: library) }

    init() throws {
        folder = try TemporaryFolder()
        library = AssetLibrary(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
        container = try Fixtures.makeInMemoryContainer()
    }

    private func save(_ address: String, to project: Project, tags: [String] = [], note: String? = nil) async throws -> CaptureOutcome {
        let outcomes = await importer.importItems([.link(url: try URL(test: address), title: nil)], into: project, tags: tags, note: note)
        return try #require(outcomes.first)
    }

    private func videos(in project: Project) -> [Reference] {
        project.references.filter { $0.kind == .videoLink }
    }

    @Test func timestampedLinkInAnotherFormAddsMomentToSavedVideo() async throws {
        let project = Fixtures.makeProject("F-16", in: context)
        _ = try await save("https://www.youtube.com/watch?v=abc123", to: project, tags: ["walkaround"])

        let outcome = try await save("https://youtu.be/abc123?t=754", to: project, tags: ["Cockpit"], note: "  Ejection seat  ")

        guard case .moment(let video, let seconds, let isNew) = outcome else {
            Issue.record("Expected .moment, got \(outcome)")
            return
        }
        #expect(isNew)
        #expect(seconds == 754)
        #expect(videos(in: project).count == 1)
        #expect(video.sourcePageURL?.absoluteString == "https://www.youtube.com/watch?v=abc123")
        let moment = try #require(video.videoMoments.first)
        #expect(video.videoMoments.count == 1)
        #expect(moment.offsetSeconds == 754)
        #expect(moment.note == "Ejection seat")
        #expect(Set(video.tags.map(\.name)) == ["walkaround", "Cockpit"])
        #expect(!context.hasChanges)
    }

    @Test func momentAlreadyThereIsReportedAndNotAddedAgain() async throws {
        let project = Fixtures.makeProject("F-16", in: context)
        _ = try await save("https://www.youtube.com/watch?v=abc123&t=1m30s", to: project)

        let outcome = try await save("https://m.youtube.com/shorts/abc123?t=90.4", to: project)

        guard case .moment(let video, _, let isNew) = outcome else {
            Issue.record("Expected .moment, got \(outcome)")
            return
        }
        #expect(!isNew)
        #expect(video.videoMoments.count == 1)
        #expect(videos(in: project).count == 1)
    }

    @Test func sameLinkWithTimestampSavedTwiceIsAMomentAlreadyThere() async throws {
        let project = Fixtures.makeProject("F-16", in: context)
        _ = try await save("https://youtu.be/abc123?t=42", to: project)

        let outcome = try await save("https://youtu.be/abc123?t=42", to: project)

        guard case .moment(_, _, let isNew) = outcome else {
            Issue.record("Expected .moment, got \(outcome)")
            return
        }
        #expect(!isNew)
        #expect(videos(in: project).count == 1)
    }

    @Test func linkWithoutTimestampInAnotherFormIsADuplicate() async throws {
        let project = Fixtures.makeProject("F-16", in: context)
        _ = try await save("https://youtu.be/abc123?t=42", to: project)

        let outcome = try await save("https://www.youtube.com/watch?v=abc123", to: project)

        guard case .duplicate = outcome else {
            Issue.record("Expected .duplicate, got \(outcome)")
            return
        }
        #expect(videos(in: project).count == 1)
    }

    @Test func videoInAnotherProjectIsAddedHereWithItsMoment() async throws {
        let first = Fixtures.makeProject("F-16", in: context)
        let second = Fixtures.makeProject("F-14", in: context)
        _ = try await save("https://www.youtube.com/watch?v=abc123", to: first)

        let outcome = try await save("https://youtu.be/abc123?t=10", to: second)

        guard case .added(let video) = outcome else {
            Issue.record("Expected .added, got \(outcome)")
            return
        }
        #expect(video.project?.id == second.id)
        #expect(video.videoMoments.map(\.offsetSeconds) == [10])
        #expect(first.references.first?.videoMoments.isEmpty == true)
    }

    @Test func otherVideosAreNotMatched() async throws {
        let project = Fixtures.makeProject("F-16", in: context)
        _ = try await save("https://www.youtube.com/watch?v=abc123", to: project)
        _ = try await save("https://vimeo.com/76979871", to: project)

        // A Vimeo video with the same digits as nothing saved, and another YouTube id.
        guard case .added = try await save("https://youtu.be/xyz789?t=5", to: project) else {
            Issue.record("Expected a new video")
            return
        }
        guard case .moment(_, let seconds, true) = try await save("https://player.vimeo.com/video/76979871#t=65s", to: project) else {
            Issue.record("Expected a moment on the Vimeo video")
            return
        }
        #expect(seconds == 65)
        #expect(videos(in: project).count == 3)
    }

    @Test func webpagesStillMatchOnlyTheExactAddress() async throws {
        let project = Fixtures.makeProject("F-16", in: context)
        _ = try await save("https://example.com/walkaround?page=1", to: project)

        guard case .added = try await save("https://example.com/walkaround?page=2", to: project) else {
            Issue.record("Expected a new webpage")
            return
        }
        guard case .duplicate = try await save("https://example.com/walkaround?page=1", to: project) else {
            Issue.record("Expected a duplicate")
            return
        }
    }
}
