import BenchBookCore
import BenchBookModel
import BenchBookServices
import CryptoKit
import Foundation
import SwiftData
import Testing

/// Moving bytes into and out of the store, the Originals cache, and the
/// duplicates sync makes (#112).
@MainActor
@Suite(.issue(112))
struct SyncStorageTests {
    let folder: TemporaryFolder
    let library: AssetLibrary
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init() throws {
        folder = try TemporaryFolder()
        library = AssetLibrary(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
        container = try Fixtures.makeInMemoryContainer()
    }

    private static func sha(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// An asset with its file in Originals.
    @discardableResult
    private func addAsset(_ bytes: Data, sha256: String? = nil, writesFile: Bool = true) throws -> ManagedAsset {
        let id = UUID()
        let path = AssetLibrary.originalRelativePath(assetID: id, fileExtension: "jpg")
        if writesFile {
            try FileManager.default.createDirectory(at: library.originalsURL, withIntermediateDirectories: true)
            try bytes.write(to: library.url(forRelativePath: path))
        }
        let asset = ManagedAsset(id: id, originalRelativePath: path, originalFilename: nil, mimeType: "image/jpeg",
                                 byteCount: Int64(bytes.count), sha256: sha256 ?? Self.sha(bytes))
        context.insert(asset)
        try context.save()
        return asset
    }

    private func reload(_ asset: ManagedAsset) throws -> ManagedAsset {
        let id = asset.id
        return try #require(try ModelContext(container).fetch(FetchDescriptor<ManagedAsset>(predicate: #Predicate { $0.id == id })).first)
    }

    private func bytes(_ n: Int, _ seed: UInt8 = 1) -> Data { Data((0..<n).map { UInt8(truncatingIfNeeded: $0) &+ seed }) }

    // MARK: Into the store

    @Test func fillingPutsEveryFileInTheStore() async throws {
        let a = try addAsset(bytes(300_000, 1))
        let b = try addAsset(bytes(10, 2))
        let missing = try addAsset(bytes(10, 3), writesFile: false)
        let changed = try addAsset(bytes(10, 4), sha256: "0000")
        var steps: [Int] = []
        var mover = AssetBytes(container: container, library: library)
        mover.batchCount = 2
        let outcome = try await mover.fill { done, total in
            steps.append(done)
            #expect(total == 4)
        }
        #expect(outcome == .init(moved: 3, skipped: 1, mismatched: 1))
        #expect(steps.last == 4)
        #expect(try reload(a).data == bytes(300_000, 1))
        #expect(try reload(b).data == bytes(10, 2))
        #expect(try reload(changed).data == bytes(10, 4))
        #expect(try reload(missing).data == nil)
        // Only the missing one is left, and running again changes nothing else.
        #expect(try mover.assetsToFill().count == 1)
        #expect(try await mover.fill() == .init(moved: 0, skipped: 1))
    }

    @Test func fillingCarriesOnWhereItStopped() async throws {
        let first = try addAsset(bytes(10, 1))
        let second = try addAsset(bytes(10, 2))
        first.data = bytes(10, 1)
        try context.save()
        let outcome = try await AssetBytes(container: container, library: library).fill()
        #expect(outcome.moved == 1)
        #expect(try reload(second).data == bytes(10, 2))
    }

    // MARK: Back to files

    @Test func writingBackRestoresEveryFileThenEmptiesTheStore() async throws {
        let kept = try addAsset(bytes(200, 1))
        let lost = try addAsset(bytes(300_000, 2))
        let mover = AssetBytes(container: container, library: library)
        _ = try await mover.fill()
        try FileManager.default.removeItem(at: library.url(forRelativePath: lost.originalRelativePath))
        #expect(try mover.bytesToWriteBack() == 300_000)
        #expect(try mover.hasRoomToWriteBack())

        let outcome = try await mover.writeBack()
        #expect(outcome == .init(moved: 2))
        #expect(try Data(contentsOf: library.url(forRelativePath: lost.originalRelativePath)) == bytes(300_000, 2))
        #expect(try Data(contentsOf: library.url(forRelativePath: kept.originalRelativePath)) == bytes(200, 1))
        #expect(try reload(lost).data == nil && reload(kept).data == nil)
        #expect(try mover.assetsToWriteBack().isEmpty)
        #expect(try await mover.writeBack() == .init())
    }

    /// A file that's there but not the right size isn't trusted: the bytes
    /// stay in the store.
    @Test func writingBackKeepsBytesItCouldNotCheck() async throws {
        let asset = try addAsset(bytes(100, 1))
        let mover = AssetBytes(container: container, library: library)
        _ = try await mover.fill()
        try Data("short".utf8).write(to: library.url(forRelativePath: asset.originalRelativePath))
        #expect(try await mover.writeBack() == .init(moved: 0, skipped: 1))
        #expect(try reload(asset).data == bytes(100, 1))
    }

    // MARK: The cache

    @Test func theCacheRemovesTheLeastRecentlyUsedFilesWhoseBytesAreKept() async throws {
        var syncing = library
        syncing.keepsBytesInStore = true
        let old = try addAsset(bytes(1_000, 1))
        let recent = try addAsset(bytes(1_000, 2))
        let notInStore = try addAsset(bytes(1_000, 3))
        _ = try await AssetBytes(container: container, library: library).fill()
        let unfilled = try reload(notInStore)
        unfilled.data = nil
        try unfilled.modelContext?.save()
        func touch(_ asset: ManagedAsset, _ date: Date) throws {
            var url = library.url(forRelativePath: asset.originalRelativePath)
            var values = URLResourceValues()
            values.contentAccessDate = date
            try url.setResourceValues(values)
        }
        try touch(old, .now.addingTimeInterval(-3_600))
        try touch(notInStore, .now.addingTimeInterval(-7_200))
        try touch(recent, .now)

        // Without sync, nothing is ever removed.
        #expect(try OriginalsCache(container: container, library: library, limit: 0).trim() == 0)

        // 3,000 bytes over a 2,500 limit: the oldest that's in the store goes.
        let removed = try OriginalsCache(container: container, library: syncing, limit: 2_500).trim()
        #expect(removed == 1)
        func exists(_ asset: ManagedAsset) -> Bool {
            FileManager.default.fileExists(atPath: library.url(forRelativePath: asset.originalRelativePath).path)
        }
        #expect(!exists(old) && exists(recent) && exists(notInStore))
        // It comes back when it's next shown.
        let url = syncing.ensureOriginal(for: try reload(old))
        #expect(try Data(contentsOf: url) == bytes(1_000, 1))
        // Under the limit, nothing goes.
        #expect(try OriginalsCache(container: container, library: syncing, limit: 1_000_000).trim() == 0)
    }

    // MARK: Imports and clean-up

    @Test func importsKeepBytesInTheStoreOnlyWhileSyncing() async throws {
        let project = Fixtures.makeProject("F-16", in: context)
        let image = try Fixtures.writePNG(to: folder.file("a.png"), width: 20, height: 10)
        var syncing = library
        syncing.keepsBytesInStore = true
        for (lib, keeps) in [(library, false), (syncing, true)] {
            let outcomes = await ReferenceImporter(context: context, library: lib)
                .importItems([.file(url: image, originalFilename: "a.png", resourceURL: nil)], into: Fixtures.makeProject("P\(keeps)", in: context))
            guard case .added(let reference) = try #require(outcomes.first), let asset = reference.asset else {
                Issue.record("Import failed: \(outcomes)")
                return
            }
            #expect((asset.data != nil) == keeps)
            if keeps { #expect(asset.data == (try Data(contentsOf: image))) }
        }
        _ = project
    }

    /// An asset can arrive from iCloud before what uses it, so while syncing
    /// the launch clean-up keeps it.
    @Test func cleanUpKeepsUnusedRecordsWhileSyncing() throws {
        let asset = try addAsset(bytes(10, 1))
        var syncing = library
        syncing.keepsBytesInStore = true
        try AssetCleanup(context: context, library: syncing).reconcileLibrary()
        #expect(try context.fetchCount(FetchDescriptor<ManagedAsset>()) == 1)
        try AssetCleanup(context: context, library: library).reconcileLibrary()
        #expect(try context.fetchCount(FetchDescriptor<ManagedAsset>()) == 0)
        _ = asset
    }

    @Test func changesFromICloudReachLibraryObservers() {
        var saves: [LibrarySaveObserver.Save] = []
        let observer = LibrarySaveObserver(container: container) { saves.append($0) }
        NotificationCenter.default.post(name: LibrarySaveObserver.remoteChanges, object: container)
        let other = try? Fixtures.makeInMemoryContainer()
        NotificationCenter.default.post(name: LibrarySaveObserver.remoteChanges, object: other)
        #expect(saves.count == 1 && saves.first?.saysWhatChanged == false)
        _ = observer
    }
}

@MainActor
@Suite(.issue(112))
struct SyncDuplicatesTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try Fixtures.makeInMemoryContainer()
    }

    private static let early = Date(timeIntervalSince1970: 1_700_000_000)
    private static let late = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func mergesPaintsMadeOnTwoMacs() throws {
        let project = Fixtures.makeProject("Spitfire", in: context)
        let keeper = Paint(brand: "Tamiya", code: "XF-1", identityKey: "tamiya|xf-1", createdAt: Self.early)
        let copy = Paint(brand: "Tamiya", code: "XF-1", swatchHex: "#111111", identityKey: "tamiya|xf-1", createdAt: Self.late)
        let other = Paint(brand: "Tamiya", code: "XF-2", identityKey: "tamiya|xf-2")
        let mix = Paint(brand: "Mine", code: "", name: "Grey", identityKey: "mix|mine|grey")
        [keeper, copy, other, mix].forEach(context.insert)
        context.insert(OwnedPaint(paint: copy))
        let selection = ProjectPaint(project: project, paint: copy)
        context.insert(selection)
        let part = PaintMixPart(mix: mix, paint: copy, parts: 2, position: 0)
        context.insert(part)
        try context.save()

        let outcome = try SyncDuplicates(context: context).mergeAll()
        #expect(outcome == .init(paints: 1))
        let paints = try context.fetch(FetchDescriptor<Paint>())
        #expect(paints.count == 3 && paints.contains { $0.id == keeper.id } && !paints.contains { $0.id == copy.id })
        #expect(selection.selectedPaint?.id == keeper.id)
        #expect(part.paint?.id == keeper.id && part.mix?.id == mix.id)
        #expect(keeper.isOwned && keeper.swatchHex == "#111111")
        #expect(try context.fetchCount(FetchDescriptor<OwnedPaint>()) == 1)
        #expect(try SyncDuplicates(context: context).mergeAll().isEmpty)
    }

    @Test func ownedOnBothMacsStaysOneOwnership() throws {
        let a = Paint(brand: "Tamiya", code: "XF-1", identityKey: "k", createdAt: Self.early)
        let b = Paint(brand: "Tamiya", code: "XF-1", identityKey: "k", createdAt: Self.late)
        [a, b].forEach(context.insert)
        context.insert(OwnedPaint(paint: a))
        context.insert(OwnedPaint(paint: b))
        try context.save()
        try SyncDuplicates(context: context).mergeAll()
        #expect(try context.fetchCount(FetchDescriptor<Paint>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<OwnedPaint>()) == 1)
        #expect(a.isOwned)
    }

    @Test func mergesTagsAndTheirLinks() throws {
        let project = Fixtures.makeProject("Spitfire", in: context)
        let reference = Reference(project: project, kind: .image, title: "Cockpit")
        context.insert(reference)
        let keeper = BenchBookModel.Tag(name: "Cockpit", normalizedName: "cockpit", createdAt: Self.early)
        let copy = BenchBookModel.Tag(name: "cockpit", normalizedName: "cockpit", createdAt: Self.late)
        copy.colorName = "blue"
        [keeper, copy].forEach(context.insert)
        context.insert(ReferenceTag(reference: reference, tag: keeper, createdAt: Self.early))
        context.insert(ReferenceTag(reference: reference, tag: copy, createdAt: Self.late))
        try context.save()

        let outcome = try SyncDuplicates(context: context).mergeAll()
        #expect(outcome == .init(tags: 1, links: 1))
        let tags = try context.fetch(FetchDescriptor<BenchBookModel.Tag>())
        #expect(tags.map(\.id) == [keeper.id] && keeper.colorName == "blue")
        #expect(reference.tags.map(\.id) == [keeper.id])
        #expect(try SyncDuplicates(context: context).mergeAll().isEmpty)
    }

    /// Two Macs merging at once keep the same paint: the oldest, then the
    /// lowest id.
    @Test func keepsTheSameOneOnEveryMac() {
        let a = UUID(uuidString: "00000000-0000-4000-8000-000000000001")!
        let b = UUID(uuidString: "00000000-0000-4000-8000-000000000002")!
        let keeps = { (lhs: (Date, UUID), rhs: (Date, UUID)) in
            SyncDuplicates.keeps(lhs, before: rhs, created: \.0, id: \.1)
        }
        #expect(keeps((Self.early, b), (Self.late, a)))
        #expect(keeps((Self.early, a), (Self.early, b)))
        #expect(!keeps((Self.early, b), (Self.early, a)))
    }
}
