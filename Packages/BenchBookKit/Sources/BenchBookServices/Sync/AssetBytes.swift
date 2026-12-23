import BenchBookCore
import BenchBookModel
import CryptoKit
import Foundation
import OSLog
import SwiftData

/// Moves files' bytes between `Originals` and the store (#112). While the
/// library syncs with iCloud, each asset's bytes are in `ManagedAsset.data`,
/// which iCloud uploads, and `Originals` is a cache. With sync off, the files
/// are in `Originals` only and `data` is empty, as in a library that never
/// synced. Both directions work in small batches, each saved in a context of
/// its own so the bytes don't stay in memory, and can stop at any point:
/// running again carries on with what's left.
public struct AssetBytes {
    public let container: ModelContainer
    public let library: AssetLibrary
    /// Saved after this many assets, or this many bytes, whichever is first.
    public var batchCount = 20
    public var batchBytes = 64 * 1_024 * 1_024

    public init(container: ModelContainer, library: AssetLibrary) {
        self.container = container
        self.library = library
    }

    public struct Outcome: Equatable, Sendable {
        /// Assets whose bytes moved.
        public var moved = 0
        /// Assets whose file is missing (filling), or whose bytes couldn't be
        /// written as a file (writing back). They're left as they were.
        public var skipped = 0
        /// Files filled in whose checksum didn't match the record. They're
        /// still filled in: the file is what the user has.
        public var mismatched = 0

        public init(moved: Int = 0, skipped: Int = 0, mismatched: Int = 0) {
            self.moved = moved
            self.skipped = skipped
            self.mismatched = mismatched
        }
    }

    // MARK: Into the store

    /// Assets whose bytes aren't in the store yet.
    public func assetsToFill() throws -> [PersistentIdentifier] {
        try ModelContext(container).fetchIdentifiers(FetchDescriptor<ManagedAsset>(predicate: #Predicate { $0.data == nil }))
    }

    /// Puts every file's bytes in the store, for iCloud. `progress` gets the
    /// number done and the total.
    public func fill(progress: (Int, Int) -> Void = { _, _ in }) async throws -> Outcome {
        let operation = LoggedOperation("Put files in the library for iCloud", .sync)
        let ids = try assetsToFill()
        var outcome = Outcome()
        var context = ModelContext(container)
        var pending = 0, pendingBytes = 0
        progress(0, ids.count)
        do {
            for (index, id) in ids.enumerated() {
                guard let asset = context.model(for: id) as? ManagedAsset, asset.data == nil else { continue }
                let url = library.url(forRelativePath: asset.originalRelativePath)
                let expected = asset.sha256
                let read = try await BlockingWork.run { () -> (Data, Bool)? in
                    guard let bytes = try? Data(contentsOf: url) else { return nil }
                    let hash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
                    return (bytes, expected.isEmpty || hash == expected)
                }
                if let (bytes, matches) = read {
                    asset.data = bytes
                    outcome.moved += 1
                    if !matches { outcome.mismatched += 1 }
                    pending += 1
                    pendingBytes += bytes.count
                } else {
                    outcome.skipped += 1
                }
                if pending >= batchCount || pendingBytes >= batchBytes {
                    try context.save()
                    context = ModelContext(container)
                    pending = 0
                    pendingBytes = 0
                }
                progress(index + 1, ids.count)
            }
            if pending > 0 { try context.save() }
        } catch {
            operation.fail(error)
            throw error
        }
        operation.finish("\(outcome.moved) filled, \(outcome.skipped) missing, \(outcome.mismatched) checksums differ")
        return outcome
    }

    // MARK: Back to files

    /// Assets whose bytes are in the store.
    public func assetsToWriteBack() throws -> [PersistentIdentifier] {
        try ModelContext(container).fetchIdentifiers(FetchDescriptor<ManagedAsset>(predicate: #Predicate { $0.data != nil }))
    }

    /// The bytes that writing back would add to the disk: the sizes of the
    /// files missing from `Originals` whose bytes are in the store.
    public func bytesToWriteBack() throws -> Int64 {
        let context = ModelContext(container)
        var total: Int64 = 0
        for id in try assetsToWriteBack() {
            guard let asset = context.model(for: id) as? ManagedAsset else { continue }
            if !FileManager.default.fileExists(atPath: library.url(forRelativePath: asset.originalRelativePath).path) {
                total += Int64(asset.byteCount)
            }
        }
        return total
    }

    /// Whether the library's disk has room to write back, with 500 MB to spare.
    public func hasRoomToWriteBack() throws -> Bool {
        let needed = try bytesToWriteBack()
        guard needed > 0 else { return true }
        let values = try library.rootURL.deletingLastPathComponent()
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        guard let available = values.volumeAvailableCapacityForImportantUsage else { return true }
        return available >= needed + 500 * 1_024 * 1_024
    }

    /// Writes every missing file from the store, then empties `data`, so the
    /// library is as if it never synced. An asset's `data` is only emptied
    /// once its file is there with the right size.
    public func writeBack(progress: (Int, Int) -> Void = { _, _ in }) async throws -> Outcome {
        let operation = LoggedOperation("Write the library's files back from the store", .sync)
        let ids = try assetsToWriteBack()
        var outcome = Outcome()
        var context = ModelContext(container)
        var pending = 0
        progress(0, ids.count)
        do {
            for (index, id) in ids.enumerated() {
                guard let asset = context.model(for: id) as? ManagedAsset, let bytes = asset.data else { continue }
                let url = library.ensureOriginal(atRelativePath: asset.originalRelativePath) { bytes }
                let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? -1
                if size == bytes.count {
                    asset.data = nil
                    outcome.moved += 1
                    pending += 1
                } else {
                    outcome.skipped += 1
                }
                if pending >= batchCount {
                    try context.save()
                    context = ModelContext(container)
                    pending = 0
                }
                progress(index + 1, ids.count)
            }
            if pending > 0 { try context.save() }
        } catch {
            operation.fail(error)
            throw error
        }
        operation.finish("\(outcome.moved) written back, \(outcome.skipped) left in the store")
        return outcome
    }
}
