import BenchBookModel
import Foundation
import SwiftData

/// Moves or copies References to another Project.
public struct ReferenceTransfer {
    public enum Mode {
        case move, copy
    }

    public struct Result: Equatable, Sendable {
        /// The moved References, or the new copies.
        public var transferred: [Reference] = []
        /// Files the target Project already has, left where they were.
        public var duplicates: [Reference] = []

        public init(transferred: [Reference] = [], duplicates: [Reference] = []) {
            self.transferred = transferred
            self.duplicates = duplicates
        }
    }

    public let context: ModelContext
    public let library: AssetLibrary

    public init(context: ModelContext, library: AssetLibrary) {
        self.context = context
        self.library = library
    }

    /// A copy keeps everything: title, note, tags, image notes, video
    /// moments and link details. It shares the original's stored file
    /// rather than duplicating it on disk.
    @discardableResult
    public func transfer(_ references: [Reference], to project: Project, mode: Mode) throws -> Result {
        var result = Result()
        var targetHashes = Set(project.references.compactMap(\.asset?.sha256))
        var posters: [(from: URL, to: URL)] = []

        for reference in references where reference.project?.id != project.id {
            // Same rule as capture: a Project holds each file once.
            if let hash = reference.asset?.sha256 {
                guard !targetHashes.contains(hash) else {
                    result.duplicates.append(reference)
                    continue
                }
                targetHashes.insert(hash)
            }
            switch mode {
            case .move:
                // A moved project photo stops being one, as with build photos.
                if let source = reference.project, source.projectPhotoID == reference.id {
                    source.projectPhotoID = nil
                }
                reference.project = project
                // It joins the end of the new project's custom order (#116).
                reference.sortIndex = nil
                reference.updatedAt = .now
                result.transferred.append(reference)
            case .copy:
                let copy = makeCopy(of: reference, in: project)
                posters.append((library.posterURL(referenceID: reference.id), library.posterURL(referenceID: copy.id)))
                result.transferred.append(copy)
            }
        }
        guard !result.transferred.isEmpty else { return result }

        try context.saveOrRollback()
        // Posters are named by Reference, so each copy gets its own.
        for poster in posters where FileManager.default.fileExists(atPath: poster.from.path) {
            try? FileManager.default.copyItem(at: poster.from, to: poster.to)
        }
        return result
    }

    private func makeCopy(of original: Reference, in project: Project) -> Reference {
        let copy = Reference(
            project: project,
            kind: original.kind ?? .note,
            title: original.title,
            note: original.note,
            text: original.text,
            sourcePageURL: original.sourcePageURL,
            originalResourceURL: original.originalResourceURL,
            capturedAt: original.capturedAt
        )
        copy.kindRaw = original.kindRaw  // keeps kinds this version doesn't know
        copy.updatedAt = .now
        copy.videoChannel = original.videoChannel
        copy.videoChannelURL = original.videoChannelURL
        copy.videoDurationSeconds = original.videoDurationSeconds
        copy.videoPublishedAt = original.videoPublishedAt
        copy.videoDescription = original.videoDescription
        copy.videoInfoFetchedAt = original.videoInfoFetchedAt
        copy.linkSiteName = original.linkSiteName
        copy.linkDescription = original.linkDescription
        copy.linkPreviewFetchedAt = original.linkPreviewFetchedAt
        context.insert(copy)
        copy.asset = original.asset

        for link in original.tagLinks {
            if let tag = link.tag { context.insert(ReferenceTag(reference: copy, tag: tag)) }
        }
        for moment in original.videoMoments {
            context.insert(VideoMoment(
                reference: copy, offsetSeconds: moment.offsetSeconds,
                title: moment.title, note: moment.note, createdAt: moment.createdAt
            ))
        }
        for markup in original.markups {
            context.insert(Markup(
                reference: copy, pageIndex: markup.pageIndex, kindRaw: markup.kindRaw, colorName: markup.colorName,
                x: markup.x, y: markup.y, width: markup.width, height: markup.height,
                points: markup.points, text: markup.text, createdAt: markup.createdAt
            ))
        }
        return copy
    }
}
