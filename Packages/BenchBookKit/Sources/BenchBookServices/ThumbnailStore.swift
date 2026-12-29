import BenchBookCore
import BenchBookModel
import Foundation
import ImageIO
import QuickLookThumbnailing
import UniformTypeIdentifiers
#if canImport(AppKit)
import AppKit
/// The platform's image type: `NSImage` on the Mac, `UIImage` on iPhone and iPad.
public typealias PlatformImage = NSImage
#elseif canImport(UIKit)
import UIKit
/// The platform's image type: `NSImage` on the Mac, `UIImage` on iPhone and iPad.
public typealias PlatformImage = UIImage
#endif

extension PlatformImage {
    /// An image the size of `cgImage`, in points equal to its pixels.
    convenience init(platformCGImage cgImage: CGImage) {
        #if canImport(AppKit)
        self.init(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        #else
        self.init(cgImage: cgImage)
        #endif
    }
}

/// Loads gallery thumbnails, generating them from originals when missing.
/// Thumbnails are derived data: if generation fails, the tile shows a type
/// icon and the original is untouched.
public final class ThumbnailStore {
    public static let pixelSize = CGSize(width: 480, height: 480)

    private let library: AssetLibrary
    private let cache = NSCache<NSUUID, PlatformImage>()
    private let posterCache = NSCache<NSString, PlatformImage>()

    public init(library: AssetLibrary) {
        self.library = library
    }

    public func thumbnail(for asset: ManagedAsset) async -> PlatformImage? {
        let assetID = asset.id
        if let cached = cache.object(forKey: assetID as NSUUID) {
            return cached
        }
        let library = library
        let thumbnailURL = library.thumbnailURL(assetID: assetID)

        if let data = await BlockingWork.run({ try? Data(contentsOf: thumbnailURL) }),
           let image = PlatformImage(data: data) {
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
        let image = PlatformImage(platformCGImage: cgImage)
        cache.setObject(image, forKey: assetID as NSUUID)

        let unsafeImage = UncheckedSendable(cgImage)
        await BlockingWork.run {
            try? FileManager.default.createDirectory(at: library.thumbnailsURL, withIntermediateDirectories: true)
            guard let destination = CGImageDestinationCreateWithURL(
                thumbnailURL as CFURL, UTType.png.identifier as CFString, 1, nil
            ) else { return }
            CGImageDestinationAddImage(destination, unsafeImage.value, nil)
            CGImageDestinationFinalize(destination)
        }
        return image
    }

    /// Deletes every stored thumbnail. Each is made again from its original
    /// the next time it's shown.
    public func clearThumbnails() {
        cache.removeAllObjects()
        try? FileManager.default.removeItem(at: library.thumbnailsURL)
    }

    /// A video's poster or a webpage's preview, or nil if none has been
    /// fetched. `version` changes when it's refetched, so the cache doesn't
    /// go stale.
    public func poster(referenceID: UUID, version: Date?) async -> PlatformImage? {
        let key = "\(referenceID.uuidString)-\(version?.timeIntervalSinceReferenceDate ?? 0)" as NSString
        if let cached = posterCache.object(forKey: key) {
            return cached
        }
        let url = library.posterURL(referenceID: referenceID)
        guard let data = await BlockingWork.run({ try? Data(contentsOf: url) }),
              let image = PlatformImage(data: data)
        else { return nil }
        posterCache.setObject(image, forKey: key)
        return image
    }
}
