import BenchBookCore
import BenchBookModel
import Foundation
import SwiftData

public enum VideoMomentError: LocalizedError, Equatable {
    /// The time typed isn't one BenchBook reads.
    case invalidTime(String)
    /// The time is after the end of the video, whose length is given.
    case pastEnd(length: String)
    /// The video already has a moment less than a second from it.
    case alreadyThere(time: String)

    public var errorDescription: String? {
        switch self {
        case .invalidTime(let text):
            text.isEmpty
                ? String(localized: "Enter a time, such as 1:23 or 1:02:03.", bundle: #bundle)
                : String(localized: "“\(text)” isn't a time. Enter one such as 1:23 or 1:02:03.", bundle: #bundle)
        case .pastEnd(let length):
            String(localized: "The video is only \(length) long.", bundle: #bundle,
                   comment: "A moment's time is after the end of the video. The length is like 12:03.")
        case .alreadyThere(let time):
            String(localized: "This video already has a moment at \(time).", bundle: #bundle,
                   comment: "The time is like 12:34.")
        }
    }
}

/// Owns adding, editing and deleting a video's moments: points of interest,
/// in whole seconds from the start, each with an optional title and note.
public struct VideoMomentService {
    /// Moments closer together than this count as the same moment.
    public static let tolerance: Double = 1

    public let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    /// The video's moment less than `tolerance` from `seconds`, other than `excluding`.
    public static func moment(near seconds: Double, on video: Reference, excluding: VideoMoment? = nil) -> VideoMoment? {
        video.videoMoments.first { $0.id != excluding?.id && abs($0.offsetSeconds - seconds) < tolerance }
    }

    /// Reads a typed time (`83`, `83s`, `1m23s`, `1:23`, `1:02:03`) and
    /// checks it against the video, as whole seconds.
    public static func validatedTime(_ text: String, on video: Reference, excluding: VideoMoment? = nil) throws -> Double {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parsed = VideoLink.parseTimestamp(trimmed), parsed.isFinite else {
            throw VideoMomentError.invalidTime(trimmed)
        }
        let seconds = parsed.rounded(.down)
        if let length = video.videoDurationSeconds, length > 0, seconds > length {
            throw VideoMomentError.pastEnd(length: VideoLink.format(seconds: length))
        }
        if moment(near: seconds, on: video, excluding: excluding) != nil {
            throw VideoMomentError.alreadyThere(time: VideoLink.format(seconds: seconds))
        }
        return seconds
    }

    @discardableResult
    public func add(to video: Reference, time: String, title: String, note: String) throws -> VideoMoment {
        let seconds = try Self.validatedTime(time, on: video)
        let moment = VideoMoment(reference: video, offsetSeconds: seconds, title: title.trimmedOrNil, note: note.trimmedOrNil)
        context.insert(moment)
        video.updatedAt = .now
        try context.saveOrRollback()
        return moment
    }

    public func update(_ moment: VideoMoment, time: String, title: String, note: String) throws {
        guard let video = moment.reference else { return }
        let seconds = try Self.validatedTime(time, on: video, excluding: moment)
        moment.offsetSeconds = seconds
        moment.title = title.trimmedOrNil
        moment.note = note.trimmedOrNil
        moment.updatedAt = .now
        video.updatedAt = .now
        try context.saveOrRollback()
    }

    /// The chapters in the video's description that would make new moments:
    /// not the one at 0:00, where the video starts anyway, none past its
    /// end, and none less than a second from a moment it has.
    public static func newChapters(for video: Reference) -> [VideoChapters.Chapter] {
        guard video.kind == .videoLink, let description = video.videoDescription else { return [] }
        let length = video.videoDurationSeconds.flatMap { $0 > 0 ? $0 : nil }
        return VideoChapters.parse(description).filter { chapter in
            chapter.seconds > 0
                && length.map { chapter.seconds <= $0 } ?? true
                && moment(near: chapter.seconds, on: video) == nil
        }
    }

    /// Adds a moment, titled, for each of `newChapters(for:)`. Returns how many.
    @discardableResult
    public func addChapters(to video: Reference) throws -> Int {
        let chapters = Self.newChapters(for: video)
        guard !chapters.isEmpty else { return 0 }
        for chapter in chapters {
            context.insert(VideoMoment(reference: video, offsetSeconds: chapter.seconds, title: chapter.title))
        }
        video.updatedAt = .now
        try context.saveOrRollback()
        return chapters.count
    }

    public func delete(_ moment: VideoMoment) throws {
        moment.reference?.updatedAt = .now
        context.delete(moment)
        try context.saveOrRollback()
    }
}
