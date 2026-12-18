import BenchBookCore
import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData
import Testing

/// Chapters in a video's description, and adding them as moments (#98).
@MainActor
struct VideoChaptersTests {
    typealias Chapter = VideoChapters.Chapter

    @Test func readsTheUsualForms() {
        let description = """
        Building Tamiya's 1/48 F-16CJ, start to finish.

        Chapters:
        0:00 Intro
        3:12 - Cockpit and seat
        • 9:40 – Painting: XF-54 over Mr. Surfacer
        (14:05) Decals
        [1:02:03] | Weathering
        ▶ 1:15:00: Final reveal

        Paints used: Tamiya XF-54, Mr. Color C307.
        """

        #expect(VideoChapters.parse(description) == [
            Chapter(seconds: 0, title: "Intro"),
            Chapter(seconds: 192, title: "Cockpit and seat"),
            Chapter(seconds: 580, title: "Painting: XF-54 over Mr. Surfacer"),
            Chapter(seconds: 845, title: "Decals"),
            Chapter(seconds: 3723, title: "Weathering"),
            Chapter(seconds: 4500, title: "Final reveal"),
        ])
    }

    @Test func needsAListThatStartsAtZeroWithThreeChapters() {
        #expect(VideoChapters.parse("3:12 Cockpit\n9:40 Painting\n14:05 Decals").isEmpty)
        #expect(VideoChapters.parse("0:00 Intro\n3:12 Cockpit").isEmpty)
        #expect(VideoChapters.parse("").isEmpty)
        #expect(VideoChapters.parse("Primed at 0:00 and painted by 3:12, decals at 9:40.").isEmpty)
    }

    @Test func endsAtTheFirstLineOutOfOrder() {
        let description = "0:00 Intro\n2:00 Cockpit\n5:00 Paint\n1:00 Not a chapter\n8:00 Nor this"
        #expect(VideoChapters.parse(description).map(\.seconds) == [0, 120, 300])
    }

    @Test(arguments: ["1:48.5 scale", "12:3 Odd", "0:75 Bad seconds", "1:2:03 Short", "123:00 Long", "0:00", "0:00   ", "Intro 0:00", "0:00Intro"])
    func ignoresLinesThatArentChapters(line: String) {
        #expect(VideoChapters.parse("\(line)\n0:30 B\n1:00 C").isEmpty)
    }

    @Test func cutsLongTitles() {
        let long = String(repeating: "x", count: 300)
        let chapters = VideoChapters.parse("0:00 \(long)\n1:00 B\n2:00 C")
        #expect(chapters.first?.title.count == VideoChapters.maxTitleLength)
    }

    // MARK: - As moments

    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try Fixtures.makeInMemoryContainer()
    }

    private func makeVideo(description: String?, length: Double? = nil) throws -> Reference {
        let project = Fixtures.makeProject("F-16", in: context)
        let video = Reference(project: project, kind: .videoLink, sourcePageURL: try URL(test: "https://youtu.be/abc123"))
        video.videoDescription = description
        video.videoDurationSeconds = length
        context.insert(video)
        try context.save()
        return video
    }

    @Test func addsChaptersAsTitledMomentsSkippingZeroTheEndAndOnesAlreadyThere() throws {
        let video = try makeVideo(description: "0:00 Intro\n1:00 Cockpit\n2:00 Gear\n3:00 Paint\n20:00 Beyond the end", length: 600)
        let service = VideoMomentService(context: context)
        try service.add(to: video, time: "2:00", title: "My gear note", note: "")

        #expect(VideoMomentService.newChapters(for: video).map(\.title) == ["Cockpit", "Paint"])
        #expect(try service.addChapters(to: video) == 2)

        #expect(video.sortedVideoMoments.map(\.offsetSeconds) == [60, 120, 180])
        #expect(video.sortedVideoMoments.map(\.title) == ["Cockpit", "My gear note", "Paint"])
        #expect(VideoMomentService.newChapters(for: video).isEmpty)
        #expect(try service.addChapters(to: video) == 0)
        #expect(!context.hasChanges)
    }

    @Test func nothingWithoutADescriptionWithChapters() throws {
        #expect(VideoMomentService.newChapters(for: try makeVideo(description: nil)).isEmpty)
        #expect(VideoMomentService.newChapters(for: try makeVideo(description: "Great build, thanks for watching")).isEmpty)
    }
}
