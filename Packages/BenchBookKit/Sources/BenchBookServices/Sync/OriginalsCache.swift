import BenchBookCore
import BenchBookModel
import Foundation
import OSLog
import SwiftData

/// While the library syncs with iCloud, `Originals` is a cache of the bytes
/// in the store (#112): files are written when first shown
/// (`AssetLibrary.ensureOriginal`) and the least recently used are removed
/// once the folder is over its limit. Only files whose bytes are in the
/// store are ever removed, so nothing is lost. Trim at launch, before any
/// viewer has a file open.
public struct OriginalsCache {
    public static let defaultLimit: Int64 = 2 * 1_024 * 1_024 * 1_024

    public let container: ModelContainer
    public let library: AssetLibrary
    public var limit: Int64

    public init(container: ModelContainer, library: AssetLibrary, limit: Int64 = OriginalsCache.defaultLimit) {
        self.container = container
        self.library = library
        self.limit = limit
    }

    /// Removes least recently used files until `Originals` fits the limit.
    /// Returns how many were removed.
    @discardableResult
    public func trim() throws -> Int {
        guard library.keepsBytesInStore else { return 0 }
        let context = ModelContext(container)
        let ids = try context.fetchIdentifiers(FetchDescriptor<ManagedAsset>(predicate: #Predicate { $0.data != nil }))
        let removable = Set(ids.compactMap { (context.model(for: $0) as? ManagedAsset)?.originalRelativePath })
        return try trim(removable: removable)
    }

    /// The same, given the relative paths whose bytes are in the store.
    public func trim(removable: Set<String>) throws -> Int {
        let keys: [URLResourceKey] = [.fileSizeKey, .contentAccessDateKey, .contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(
            at: library.originalsURL, includingPropertiesForKeys: keys, options: .skipsHiddenFiles
        )) ?? []
        struct File { var url: URL; var path: String; var size: Int64; var used: Date }
        let entries = files.compactMap { url -> File? in
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { return nil }
            return File(url: url, path: "Originals/\(url.lastPathComponent)", size: Int64(values.fileSize ?? 0),
                        used: values.contentAccessDate ?? values.contentModificationDate ?? .distantPast)
        }
        var total = entries.reduce(0) { $0 + $1.size }
        guard total > limit else { return 0 }
        var removed = 0
        for file in entries.sorted(by: { $0.used < $1.used }) where total > limit && removable.contains(file.path) {
            if (try? FileManager.default.removeItem(at: file.url)) != nil {
                total -= file.size
                removed += 1
            }
        }
        Logger.sync.notice("Trimmed \(removed, privacy: .public) originals from the cache")
        return removed
    }
}
