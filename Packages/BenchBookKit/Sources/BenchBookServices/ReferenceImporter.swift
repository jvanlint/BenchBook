import BenchBookCore
import BenchBookModel
import Foundation
import SwiftData

/// The result of importing one captured item.
public enum CaptureOutcome {
    case added(Reference)
    /// The same file, or the same link, is already in this Project.
    case duplicate(existing: Reference, item: CapturedItem)
    /// A timestamped link to a video already in this Project: a moment at
    /// `seconds` was added to it, or `isNew` is false when it already had one.
    case moment(video: Reference, seconds: Double, isNew: Bool)
    case failed(item: CapturedItem, error: Error)
}

/// The single import path for drops, pastes, file panels and the Share
/// extension. Each item is validated, its file copied into the library, and
/// its Reference saved, before it counts as added.
public struct ReferenceImporter {
    public static let maxTextLength = ReferenceLimits.maxTextLength

    public let context: ModelContext
    public let library: AssetLibrary

    public init(context: ModelContext, library: AssetLibrary) {
        self.context = context
        self.library = library
    }

    public func importItems(
        _ items: [CapturedItem],
        into project: Project,
        tags: [String] = [],
        note: String? = nil,
        pageURL: URL? = nil
    ) async -> [CaptureOutcome] {
        var outcomes: [CaptureOutcome] = []
        for item in items {
            do {
                outcomes.append(try await importItem(item, into: project, tags: tags, note: note, pageURL: pageURL))
            } catch {
                outcomes.append(.failed(item: item, error: error))
            }
        }
        return outcomes
    }

    /// `pageURL` is the page a file came from, such as the page an image was on.
    private func importItem(_ item: CapturedItem, into project: Project, tags: [String], note: String?,
                            pageURL: URL?) async throws -> CaptureOutcome {
        switch item {
        case .file(let url, let originalFilename, let resourceURL):
            return try await importFile(url, originalFilename: originalFilename, resourceURL: resourceURL, pageURL: pageURL,
                                        item: item, project: project, tags: tags, note: note)

        case .link(let url, let title):
            guard let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme), url.host() != nil else {
                throw CaptureError.invalidLink(url.absoluteString)
            }
            let video = VideoLink.parse(url)
            if let video, let existing = Self.existingVideo(video, url: url, in: project) {
                guard let start = video.startSeconds else { return .duplicate(existing: existing, item: item) }
                return try addMoment(at: start, to: existing, tags: tags, note: note)
            }
            if let existing = project.references.first(where: {
                $0.asset == nil && $0.sourcePageURL == url && ($0.kind == .webpage || $0.kind == .videoLink)
            }) {
                return .duplicate(existing: existing, item: item)
            }
            let reference = Reference(
                project: project,
                kind: video == nil ? .webpage : .videoLink,
                title: title?.trimmedOrNil,
                note: note?.trimmedOrNil,
                sourcePageURL: url
            )
            context.insert(reference)
            if let start = video?.startSeconds {
                context.insert(VideoMoment(reference: reference, offsetSeconds: start))
            }
            try saveReference(reference, tags: tags)
            return .added(reference)

        case .text(let text, let sourceURL, let title):
            guard let trimmed = text.trimmedOrNil else { throw CaptureError.emptyText }
            let reference = Reference(
                project: project,
                kind: .textSnippet,
                title: title?.trimmedOrNil,
                note: note?.trimmedOrNil,
                text: String(trimmed.prefix(Self.maxTextLength)),
                sourcePageURL: sourceURL
            )
            context.insert(reference)
            try saveReference(reference, tags: tags)
            return .added(reference)
        }
    }

    private func importFile(
        _ url: URL, originalFilename: String?, resourceURL: URL?, pageURL: URL?,
        item: CapturedItem, project: Project, tags: [String], note: String?
    ) async throws -> CaptureOutcome {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        let inspected = try await BlockingWork.run {
            try FileInspector.inspect(url)
        }

        if let existing = project.references.first(where: { $0.asset?.sha256 == inspected.sha256 }) {
            return .duplicate(existing: existing, item: item)
        }

        let assetID = UUID()
        let relativePath = AssetLibrary.originalRelativePath(assetID: assetID, fileExtension: inspected.fileExtension)
        let library = library
        let bytes = try await BlockingWork.run {
            try library.copyOriginal(from: url, toRelativePath: relativePath)
            return library.bytesForStore(atRelativePath: relativePath)
        }

        let asset = ManagedAsset(
            id: assetID,
            originalRelativePath: relativePath,
            originalFilename: originalFilename?.trimmedOrNil,
            mimeType: inspected.mimeType,
            byteCount: inspected.byteCount,
            sha256: inspected.sha256,
            pixelWidth: inspected.pixelWidth,
            pixelHeight: inspected.pixelHeight
        )
        asset.data = bytes
        let reference = Reference(
            project: project,
            kind: inspected.kind,
            note: note?.trimmedOrNil,
            sourcePageURL: pageURL,
            originalResourceURL: resourceURL
        )
        context.insert(asset)
        context.insert(reference)
        reference.asset = asset

        do {
            try saveReference(reference, tags: tags)
        } catch {
            library.removeFiles(assetID: assetID, originalRelativePath: relativePath)
            throw error
        }
        return .added(reference)
    }

    /// The project's video with the same site and id as `video`, whatever
    /// form its address takes. One saved with exactly this address comes first.
    public static func existingVideo(_ video: VideoLink.Parsed, url: URL, in project: Project) -> Reference? {
        let videos = project.references.filter { $0.kind == .videoLink && $0.asset == nil }
        if let exact = videos.first(where: { $0.sourcePageURL == url }) { return exact }
        return videos.first { reference in
            guard let saved = reference.sourcePageURL.flatMap(VideoLink.parse) else { return false }
            return saved.provider == video.provider && saved.videoID == video.videoID
        }
    }

    /// The project already has this YouTube video, in any form of address.
    public static func hasYouTubeVideo(_ videoID: String, in project: Project) -> Bool {
        let video = VideoLink.Parsed(provider: .youtube, videoID: videoID)
        return existingVideo(video, url: URL(string: "https://www.youtube.com/watch?v=\(videoID)")!, in: project) != nil
    }

    /// Adds a moment at `seconds` to a saved video, unless it has one within
    /// a second of it. The capture's tags go on the video and its note on the moment.
    private func addMoment(at seconds: Double, to video: Reference, tags: [String], note: String?) throws -> CaptureOutcome {
        if VideoMomentService.moment(near: seconds, on: video) != nil {
            return .moment(video: video, seconds: seconds, isNew: false)
        }
        context.insert(VideoMoment(reference: video, offsetSeconds: seconds, note: note?.trimmedOrNil))
        video.updatedAt = .now
        do {
            if !tags.isEmpty {
                try ReferenceService(context: context, library: library).setTags(video.tags.map(\.name) + tags, on: video)
            }
        } catch {
            context.rollbackKeepingTyping()
            throw error
        }
        try context.saveOrRollback()
        return .moment(video: video, seconds: seconds, isNew: true)
    }

    /// Adds tags and saves. On failure the unsaved Reference is discarded.
    private func saveReference(_ reference: Reference, tags: [String]) throws {
        do {
            try ReferenceService(context: context, library: library).setTags(tags, on: reference)
        } catch {
            context.rollbackKeepingTyping()
            throw error
        }
        try context.saveOrRollback()
    }
}
