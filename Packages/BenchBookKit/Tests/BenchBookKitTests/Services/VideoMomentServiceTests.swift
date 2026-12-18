import BenchBookCore
import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData
import Testing

/// Adding, editing and deleting a video's moments (#96).
@MainActor
struct VideoMomentServiceTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    var service: VideoMomentService { VideoMomentService(context: context) }

    init() throws {
        container = try Fixtures.makeInMemoryContainer()
    }

    private func makeVideo(length: Double? = nil) throws -> Reference {
        let project = Fixtures.makeProject("F-16", in: context)
        let video = Reference(project: project, kind: .videoLink, sourcePageURL: try URL(test: "https://youtu.be/abc123"))
        video.videoDurationSeconds = length
        context.insert(video)
        try context.save()
        return video
    }

    @Test(arguments: [("83", 83.0), ("83s", 83), ("1m23s", 83), ("1:23", 83), (" 1:02:03 ", 3723), ("90.7", 90)])
    func addReadsTypedTimesAsWholeSeconds(text: String, seconds: Double) throws {
        let video = try makeVideo()

        let moment = try service.add(to: video, time: text, title: "  Cockpit  ", note: " ")

        #expect(moment.offsetSeconds == seconds)
        #expect(moment.title == "Cockpit")
        #expect(moment.note == nil)
        #expect(video.videoMoments.count == 1)
        #expect(!context.hasChanges)
    }

    @Test func refusesTimesItCantRead() throws {
        let video = try makeVideo()

        #expect(throws: VideoMomentError.invalidTime("")) { try service.add(to: video, time: "  ", title: "", note: "") }
        #expect(throws: VideoMomentError.invalidTime("soon")) { try service.add(to: video, time: "soon", title: "", note: "") }
        #expect(throws: VideoMomentError.invalidTime("1:2:3:4")) { try service.add(to: video, time: "1:2:3:4", title: "", note: "") }
        #expect(video.videoMoments.isEmpty)
    }

    @Test func refusesTimesPastTheEnd() throws {
        let video = try makeVideo(length: 723)

        #expect(throws: VideoMomentError.pastEnd(length: "12:03")) { try service.add(to: video, time: "12:04", title: "", note: "") }
        #expect(try service.add(to: video, time: "12:03", title: "", note: "").offsetSeconds == 723)
    }

    @Test func refusesASecondMomentAtTheSameTime() throws {
        let video = try makeVideo()
        try service.add(to: video, time: "1:00", title: "", note: "")

        #expect(throws: VideoMomentError.alreadyThere(time: "1:00")) { try service.add(to: video, time: "60", title: "", note: "") }
        #expect(try service.add(to: video, time: "1:01", title: "", note: "").offsetSeconds == 61)
    }

    @Test func editsTimeTitleAndNote() throws {
        let video = try makeVideo()
        let moment = try service.add(to: video, time: "1:00", title: "Intro", note: "")
        try service.add(to: video, time: "5:00", title: "", note: "")

        // Its own time doesn't count as taken.
        try service.update(moment, time: "1:00", title: "Wheel wells", note: "Mr. Surfacer 1500")
        #expect(moment.title == "Wheel wells")
        #expect(moment.note == "Mr. Surfacer 1500")

        try service.update(moment, time: "2:30", title: "", note: "")
        #expect(moment.offsetSeconds == 150)
        #expect(moment.title == nil)
        #expect(video.sortedVideoMoments.map(\.offsetSeconds) == [150, 300])

        #expect(throws: VideoMomentError.alreadyThere(time: "5:00")) {
            try service.update(moment, time: "5:00", title: "", note: "")
        }
        #expect(moment.offsetSeconds == 150)
    }

    @Test func deletesOnlyThatMoment() throws {
        let video = try makeVideo()
        let first = try service.add(to: video, time: "1:00", title: "", note: "")
        try service.add(to: video, time: "2:00", title: "", note: "")

        try service.delete(first)

        #expect(video.videoMoments.map(\.offsetSeconds) == [120])
        #expect(try context.fetchCount(FetchDescriptor<VideoMoment>()) == 1)
    }

    @Test func editsTouchTheProject() throws {
        let video = try makeVideo()
        let before = try #require(video.project?.updatedAt)

        try service.add(to: video, time: "1:00", title: "", note: "")

        #expect(try #require(video.project?.updatedAt) > before)
    }
}
