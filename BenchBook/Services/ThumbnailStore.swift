import AppKit
import BenchBookCore
import BenchBookModel
import BenchBookServices
import Foundation
import QuickLookThumbnailing

/// Loads gallery thumbnails, generating them from originals when missing.
/// Thumbnails are derived data: if generation fails, the tile shows a type
/// icon and the original is untouched.
final class ThumbnailStore {
    static let pixelSize = CGSize(width: 480, height: 480)

    private let library: AssetLibrary
    private let cache = NSCache<NSUUID, NSImage>()
    private let posterCache = NSCache<NSString, NSImage>()

    init(library: AssetLibrary) {
        self.library = library
    }

    func thumbnail(for asset: ManagedAsset) async -> NSImage? {
        let assetID = asset.id
        if let cached = cache.object(forKey: assetID as NSUUID) {
            return cached
        }
        let library = library
        let thumbnailURL = library.thumbnailURL(assetID: assetID)

        if let data = await BlockingWork.run({ try? Data(contentsOf: thumbnailURL) }),
           let image = NSImage(data: data) {
            cache.setObject(image, forKey: assetID as NSUUID)
            return image
        }

        let originalURL = library.ensureOriginal(for: asset)
        let request = QLThumbnailGenerator.Request(
            fileAt: originalURL,
            size: Self.pixelSize,
            scale: 1,
            representationTypes: .thumbnail
        )
        guard let representation = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request) else {
            return nil
        }
        let cgImage = representation.cgImage
        let image = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        cache.setObject(image, forKey: assetID as NSUUID)

        await BlockingWork.run {
            let rep = NSBitmapImageRep(cgImage: cgImage)
            guard let png = rep.representation(using: .png, properties: [:]) else { return }
            try? FileManager.default.createDirectory(at: library.thumbnailsURL, withIntermediateDirectories: true)
            try? png.write(to: thumbnailURL, options: .atomic)
        }
        return image
    }

    /// Deletes every stored thumbnail. Each is made again from its original
    /// the next time it's shown.
    func clearThumbnails() {
        cache.removeAllObjects()
        try? FileManager.default.removeItem(at: library.thumbnailsURL)
    }

    /// A video's poster or a webpage's preview, or nil if none has been
    /// fetched. `version` changes when it's refetched, so the cache doesn't
    /// go stale.
    func poster(referenceID: UUID, version: Date?) async -> NSImage? {
        let key = "\(referenceID.uuidString)-\(version?.timeIntervalSinceReferenceDate ?? 0)" as NSString
        if let cached = posterCache.object(forKey: key) {
            return cached
        }
        let url = library.posterURL(referenceID: referenceID)
        guard let data = await BlockingWork.run({ try? Data(contentsOf: url) }),
              let image = NSImage(data: data)
        else { return nil }
        posterCache.setObject(image, forKey: key)
        return image
    }
}
