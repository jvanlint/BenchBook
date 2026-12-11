import BenchBookModel
import Foundation
import SwiftData

/// Owns when a stored file can go: an asset is deleted, with its files,
/// once no Reference, aftermarket item, build photo or kit uses it.
public struct AssetCleanup {
    public let context: ModelContext
    public let library: AssetLibrary

    public init(context: ModelContext, library: AssetLibrary) {
        self.context = context
        self.library = library
    }

    /// Deletes the asset and its files if nothing uses it.
    public func removeIfUnused(_ asset: ManagedAsset) throws {
        guard asset.isUnused else { return }
        let id = asset.id
        let path = asset.originalRelativePath
        context.delete(asset)
        try context.saveOrRollback()
        library.removeFiles(assetID: id, originalRelativePath: path)
    }

    /// Each asset once, however many of the records just deleted used it.
    public func removeIfUnused(_ assets: some Sequence<ManagedAsset>) throws {
        var seen = Set<UUID>()
        for asset in assets where seen.insert(asset.id).inserted {
            try removeIfUnused(asset)
        }
    }

    /// Removes leftovers from interrupted imports or deletes: assets nothing
    /// uses, files in the library with no asset record, and posters
    /// of deleted video links (e.g. from deleting a whole Project).
    /// Returns how many unused records and files were removed.
    @discardableResult
    public func reconcileLibrary() throws -> Int {
        var removed = 0
        for asset in try context.fetch(FetchDescriptor<ManagedAsset>()) where asset.isUnused {
            try removeIfUnused(asset)
            removed += 1
        }
        let knownIDs = Set(try context.fetch(FetchDescriptor<ManagedAsset>()).map(\.id))
        for file in library.orphanedFiles(knownAssetIDs: knownIDs) where (try? FileManager.default.removeItem(at: file)) != nil {
            removed += 1
        }
        let referenceIDs = Set(try context.fetch(FetchDescriptor<Reference>()).map(\.id))
        for file in library.orphanedPosters(knownReferenceIDs: referenceIDs) where (try? FileManager.default.removeItem(at: file)) != nil {
            removed += 1
        }
        return removed
    }
}

extension ManagedAsset {
    /// True when no Reference, aftermarket item, build photo or kit uses this file.
    public var isUnused: Bool { references.isEmpty && aftermarketItems.isEmpty && buildPhotos.isEmpty && kits.isEmpty }
}
