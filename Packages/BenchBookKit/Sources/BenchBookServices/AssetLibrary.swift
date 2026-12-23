import BenchBookCore
import Foundation

/// The app-managed folder of original files and derived thumbnails:
///
///     <root>/Originals/<asset-id>.<ext>   durable user data
///     <root>/Thumbnails/<asset-id>.png    replaceable, regenerated on demand
///     <root>/Posters/<reference-id>.jpg   video posters and webpage previews, re-fetchable
///
/// Records store paths relative to the root, never absolute paths.
public nonisolated struct AssetLibrary: Sendable {
    public let rootURL: URL
    /// True while the library syncs with iCloud: new files' bytes go into
    /// the store too (`ManagedAsset.data`), and `Originals` is a cache.
    public var keepsBytesInStore = false

    public init(rootURL: URL, keepsBytesInStore: Bool = false) {
        self.rootURL = rootURL
        self.keepsBytesInStore = keepsBytesInStore
    }

    /// An original's bytes for the store, while the library syncs; nil
    /// otherwise, or if the file can't be read (it's filled in later).
    public func bytesForStore(atRelativePath relativePath: String) -> Data? {
        guard keepsBytesInStore else { return nil }
        return try? Data(contentsOf: url(forRelativePath: relativePath))
    }

    public var originalsURL: URL { rootURL.appending(path: "Originals", directoryHint: .isDirectory) }
    public var thumbnailsURL: URL { rootURL.appending(path: "Thumbnails", directoryHint: .isDirectory) }
    public var postersURL: URL { rootURL.appending(path: "Posters", directoryHint: .isDirectory) }

    public static func originalRelativePath(assetID: UUID, fileExtension: String) -> String {
        "Originals/\(assetID.uuidString).\(fileExtension)"
    }

    public func url(forRelativePath relativePath: String) -> URL {
        rootURL.appending(path: relativePath, directoryHint: .notDirectory)
    }

    public func thumbnailURL(assetID: UUID) -> URL {
        thumbnailsURL.appending(path: "\(assetID.uuidString).png", directoryHint: .notDirectory)
    }

    /// A video poster or webpage preview, named by its Reference's id.
    public func posterURL(referenceID: UUID) -> URL {
        postersURL.appending(path: "\(referenceID.uuidString).jpg", directoryHint: .notDirectory)
    }

    /// Posters whose Reference no longer exists.
    public func orphanedPosters(knownReferenceIDs: Set<UUID>) -> [URL] {
        let contents = (try? FileManager.default.contentsOfDirectory(at: postersURL, includingPropertiesForKeys: nil)) ?? []
        return contents.filter { file in
            guard let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent) else { return true }
            return !knownReferenceIDs.contains(id)
        }
    }

    /// Copies the source byte-for-byte. The file appears at its final path
    /// only once fully written.
    public func copyOriginal(from source: URL, toRelativePath relativePath: String) throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: originalsURL, withIntermediateDirectories: true)

        let destination = url(forRelativePath: relativePath)
        let partial = originalsURL.appending(path: ".partial-\(UUID().uuidString)", directoryHint: .notDirectory)
        do {
            try fileManager.copyItem(at: source, to: partial)
            try fileManager.moveItem(at: partial, to: destination)
        } catch {
            try? fileManager.removeItem(at: partial)
            throw error
        }
    }

    /// The original at `relativePath`, written first from `contents` if the
    /// file is missing (#111). `contents` is only asked for then: while the
    /// library syncs with iCloud, `Originals` is a cache that may lack a
    /// file the store holds. Returns the URL either way, so a file that can't
    /// be made is reported missing where it's opened, as before.
    public func ensureOriginal(atRelativePath relativePath: String, contents: () -> Data?) -> URL {
        let destination = url(forRelativePath: relativePath)
        // Only ever write inside Originals, whatever a record says.
        let parts = relativePath.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0] == "Originals", !parts[1].isEmpty, !parts[1].hasPrefix("."),
              !FileManager.default.fileExists(atPath: destination.path),
              let data = contents()
        else { return destination }
        do {
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try data.write(to: destination, options: .atomic)
        } catch {
            LoggedOperation("Write an original from the library", .library).fail(error)
        }
        return destination
    }

    /// Removes an original and its thumbnail. Missing files are not an error.
    public func removeFiles(assetID: UUID, originalRelativePath: String) {
        try? FileManager.default.removeItem(at: url(forRelativePath: originalRelativePath))
        try? FileManager.default.removeItem(at: thumbnailURL(assetID: assetID))
    }

    /// Files in Originals and Thumbnails whose asset ID isn't in `knownAssetIDs`,
    /// plus leftover partial copies. Used to clean up after interrupted imports.
    public func orphanedFiles(knownAssetIDs: Set<UUID>) -> [URL] {
        let fileManager = FileManager.default
        var orphans: [URL] = []
        for folder in [originalsURL, thumbnailsURL] {
            let contents = (try? fileManager.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: nil
            )) ?? []
            for file in contents {
                let name = file.deletingPathExtension().lastPathComponent
                if name.hasPrefix(".partial-") {
                    orphans.append(file)
                } else if let id = UUID(uuidString: name), !knownAssetIDs.contains(id) {
                    orphans.append(file)
                }
            }
        }
        return orphans
    }
}
