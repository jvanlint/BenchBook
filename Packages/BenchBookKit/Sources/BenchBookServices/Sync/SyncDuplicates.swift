import BenchBookCore
import BenchBookModel
import Foundation
import OSLog
import SwiftData

/// Merges the duplicates that sync makes (#112). The same paint or tag made
/// on two Macs has two ids, so iCloud keeps both. Paints are merged by
/// identity and tags by name; the links between tags and references or
/// build photos, which two Macs merging at once can both make, are merged
/// too. The one kept is the oldest, then the lowest id, so two Macs merging
/// at once keep the same one. Projects, kits, references and build photos
/// are never merged: two with the same name are allowed.
public struct SyncDuplicates {
    public let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    public struct Outcome: Equatable, Sendable {
        public var paints = 0
        public var tags = 0
        public var links = 0
        public var isEmpty: Bool { paints == 0 && tags == 0 && links == 0 }

        public init(paints: Int = 0, tags: Int = 0, links: Int = 0) {
            self.paints = paints
            self.tags = tags
            self.links = links
        }
    }

    /// Merges every duplicate and saves. Running it again changes nothing.
    @discardableResult
    public func mergeAll() throws -> Outcome {
        var outcome = Outcome()
        outcome.paints = try mergePaints()
        outcome.tags = try mergeTags()
        outcome.links = try mergeLinks()
        if context.hasChanges { try context.saveOrRollback() }
        if !outcome.isEmpty {
            Logger.sync.notice("Merged duplicates: \(outcome.paints, privacy: .public) paints, \(outcome.tags, privacy: .public) tags, \(outcome.links, privacy: .public) tag links")
        }
        return outcome
    }

    public static func keeps<T>(_ lhs: T, before rhs: T, created: (T) -> Date, id: (T) -> UUID) -> Bool {
        (created(lhs), id(lhs).uuidString) < (created(rhs), id(rhs).uuidString)
    }

    /// Groups of two or more, the one to keep first.
    private func groups<T>(_ items: [T], by key: (T) -> String?, created: (T) -> Date, id: (T) -> UUID) -> [[T]] {
        Dictionary(grouping: items.compactMap { item in key(item).map { ($0, item) } }, by: \.0)
            .values
            .filter { $0.count > 1 }
            .map { $0.map(\.1).sorted { Self.keeps($0, before: $1, created: created, id: id) } }
    }

    // MARK: Paints

    private func mergePaints() throws -> Int {
        var merged = 0
        let paints = try context.fetch(FetchDescriptor<Paint>())
        for group in groups(paints, by: { $0.identityKey.isEmpty ? nil : $0.identityKey },
                            created: \.createdAt, id: \.id) {
            let keeper = group[0]
            for duplicate in group.dropFirst() {
                merge(duplicate, into: keeper)
                merged += 1
            }
        }
        return merged
    }

    private func merge(_ duplicate: Paint, into keeper: Paint) {
        for selection in duplicate.projectSelections {
            selection.selectedPaint = keeper
        }
        for part in duplicate.mixParts {
            part.paint = keeper
        }
        // A mix's recipe: the keeper's own, unless it has none.
        if keeper.recipe.isEmpty {
            for part in duplicate.recipe { part.mix = keeper }
        }
        // Owned on either Mac is owned.
        if let ownership = duplicate.ownership {
            if keeper.ownership == nil {
                ownership.paint = keeper
                keeper.ownership = ownership
            } else {
                context.delete(ownership)
            }
            duplicate.ownership = nil
        }
        if keeper.swatchHex == nil { keeper.swatchHex = duplicate.swatchHex }
        if keeper.notes?.trimmedOrNil == nil { keeper.notes = duplicate.notes }
        context.delete(duplicate)
    }

    // MARK: Tags

    private func mergeTags() throws -> Int {
        var merged = 0
        let tags = try context.fetch(FetchDescriptor<Tag>())
        for group in groups(tags, by: { $0.normalizedName.isEmpty ? nil : $0.normalizedName },
                            created: \.createdAt, id: \.id) {
            let keeper = group[0]
            for duplicate in group.dropFirst() {
                for link in duplicate.referenceLinks { link.tag = keeper }
                for link in duplicate.buildPhotoLinks { link.tag = keeper }
                if keeper.colorName == nil { keeper.colorName = duplicate.colorName }
                context.delete(duplicate)
                merged += 1
            }
        }
        return merged
    }

    /// The same tag on the same reference or build photo twice.
    private func mergeLinks() throws -> Int {
        var merged = 0
        let referenceLinks = try context.fetch(FetchDescriptor<ReferenceTag>())
        for group in groups(referenceLinks, by: { link in
            guard let reference = link.reference, let tag = link.tag else { return nil }
            return "\(reference.id)|\(tag.id)"
        }, created: \.createdAt, id: \.id) {
            for duplicate in group.dropFirst() {
                context.delete(duplicate)
                merged += 1
            }
        }
        let photoLinks = try context.fetch(FetchDescriptor<BuildPhotoTag>())
        for group in groups(photoLinks, by: { link in
            guard let photo = link.photo, let tag = link.tag else { return nil }
            return "\(photo.id)|\(tag.id)"
        }, created: \.createdAt, id: \.id) {
            for duplicate in group.dropFirst() {
                context.delete(duplicate)
                merged += 1
            }
        }
        return merged
    }
}
