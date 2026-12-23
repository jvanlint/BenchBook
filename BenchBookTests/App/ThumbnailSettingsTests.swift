import BenchBookCore
import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData
import Testing
@testable import BenchBook

/// Settings › Storage's Clear Thumbnails. The thumbnail store uses AppKit, so
/// this stays in the app's tests; the other settings tests are in the package.
@MainActor
struct ThumbnailSettingsTests {
    @Test func clearingThumbnailsKeepsOriginals() async throws {
        let folder = try TemporaryFolder()
        let library = AssetLibrary(rootURL: folder.url)
        let container = try Fixtures.makeInMemoryContainer()
        let project = Fixtures.makeProject("F-16", in: container.mainContext)
        let image = try Fixtures.writePNG(to: folder.file("a.png"), width: 40, height: 30)
        let outcomes = await ReferenceImporter(context: container.mainContext, library: library)
            .importItems([.file(url: image, originalFilename: "a.png", resourceURL: nil)], into: project)
        guard case .added(let reference) = try #require(outcomes.first), let asset = reference.asset else {
            Issue.record("Import failed: \(outcomes)")
            return
        }
        let store = ThumbnailStore(library: library)
        #expect(await store.thumbnail(for: asset) != nil)
        #expect(FileManager.default.fileExists(atPath: library.thumbnailURL(assetID: asset.id).path))

        store.clearThumbnails()
        #expect(FileManager.default.fileExists(atPath: library.thumbnailURL(assetID: asset.id).path) == false)
        #expect(FileManager.default.fileExists(atPath: library.url(forRelativePath: asset.originalRelativePath).path))
        // Made again when next shown.
        #expect(await store.thumbnail(for: asset) != nil)
    }

    /// While the library syncs, Originals is a cache (#111): a thumbnail
    /// whose original is gone is made from the store's copy, which is
    /// written back first.
    @Test func aMissingOriginalIsWrittenFromTheStore() async throws {
        let folder = try TemporaryFolder()
        let library = AssetLibrary(rootURL: folder.url)
        let container = try Fixtures.makeInMemoryContainer()
        let project = Fixtures.makeProject("F-16", in: container.mainContext)
        let image = try Fixtures.writePNG(to: folder.file("a.png"), width: 40, height: 30)
        let outcomes = await ReferenceImporter(context: container.mainContext, library: library)
            .importItems([.file(url: image, originalFilename: "a.png", resourceURL: nil)], into: project)
        guard case .added(let reference) = try #require(outcomes.first), let asset = reference.asset else {
            Issue.record("Import failed: \(outcomes)")
            return
        }
        let original = library.url(forRelativePath: asset.originalRelativePath)
        let bytes = try Data(contentsOf: original)
        asset.data = bytes
        try FileManager.default.removeItem(at: original)

        #expect(await ThumbnailStore(library: library).thumbnail(for: asset) != nil)
        #expect(try Data(contentsOf: original) == bytes)
    }
}
