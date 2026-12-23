import BenchBookModel
import BenchBookServices
import Foundation
import Testing

/// `AssetLibrary.ensureOriginal` (#111): every original is opened through it,
/// so a file missing from `Originals` is written from the store's copy.
@MainActor
struct EnsureOriginalTests {
    private let library = AssetLibrary(rootURL: FileManager.default.temporaryDirectory
        .appending(path: "EnsureOriginal-\(UUID().uuidString)", directoryHint: .isDirectory))

    private func asset(_ path: String, data: Data?) -> ManagedAsset {
        let asset = ManagedAsset(id: UUID(), originalRelativePath: path, originalFilename: "wing.png",
                                 mimeType: "image/png", byteCount: Int64(data?.count ?? 0), sha256: "")
        asset.data = data
        return asset
    }

    @Test func leavesAnExistingFileAlone() throws {
        let path = "Originals/\(UUID().uuidString).png"
        let onDisk = Data("on disk".utf8)
        try FileManager.default.createDirectory(at: library.originalsURL, withIntermediateDirectories: true)
        try onDisk.write(to: library.url(forRelativePath: path))

        let url = library.ensureOriginal(for: asset(path, data: Data("in the store".utf8)))
        #expect(try Data(contentsOf: url) == onDisk)
    }

    @Test func writesAMissingFileFromTheStore() throws {
        let path = "Originals/\(UUID().uuidString).png"
        let bytes = Data((0..<100_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })

        let url = library.ensureOriginal(for: asset(path, data: bytes))
        #expect(url == library.url(forRelativePath: path))
        #expect(try Data(contentsOf: url) == bytes)
    }

    @Test func onlyAsksForTheStoreCopyWhenTheFileIsMissing() throws {
        let path = "Originals/\(UUID().uuidString).png"
        try FileManager.default.createDirectory(at: library.originalsURL, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: library.url(forRelativePath: path))
        var asked = false
        _ = library.ensureOriginal(atRelativePath: path) { asked = true; return nil }
        #expect(!asked)
    }

    @Test func aMissingFileWithNoStoreCopyStaysMissing() {
        let path = "Originals/\(UUID().uuidString).png"
        let url = library.ensureOriginal(for: asset(path, data: nil))
        #expect(url == library.url(forRelativePath: path))
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test(arguments: ["../escape.png", "Originals/../escape.png", "Thumbnails/x.png", "Originals/.partial-x", "Originals/a/b.png"])
    func neverWritesOutsideOriginals(path: String) {
        _ = library.ensureOriginal(for: asset(path, data: Data("x".utf8)))
        #expect(!FileManager.default.fileExists(atPath: library.url(forRelativePath: path).path))
    }
}
