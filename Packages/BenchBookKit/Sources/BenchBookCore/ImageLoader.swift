import Foundation
import ImageIO

/// Facts about an original image, read from the file's own metadata.
public nonisolated struct ImageMetadata: Equatable, Sendable {
    /// Upright size of the original, after applying its orientation.
    public var pixelWidth: Int
    public var pixelHeight: Int
    public var colorModel: String?
    public var colorProfile: String?
    public var bitsPerComponent: Int?
    public var dpi: Int?
    public var hasAlpha = false
    public var cameraMake: String?
    public var cameraModel: String?
    public var lensModel: String?
    public var dateTaken: Date?

    public init(pixelWidth: Int, pixelHeight: Int, colorModel: String? = nil, colorProfile: String? = nil,
                bitsPerComponent: Int? = nil, dpi: Int? = nil, hasAlpha: Bool = false, cameraMake: String? = nil,
                cameraModel: String? = nil, lensModel: String? = nil, dateTaken: Date? = nil) {
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.colorModel = colorModel
        self.colorProfile = colorProfile
        self.bitsPerComponent = bitsPerComponent
        self.dpi = dpi
        self.hasAlpha = hasAlpha
        self.cameraMake = cameraMake
        self.cameraModel = cameraModel
        self.lensModel = lensModel
        self.dateTaken = dateTaken
    }

    public var megapixels: Double {
        Double(pixelWidth * pixelHeight) / 1_000_000
    }

    /// e.g. "Canon EOS R5"; avoids repeating the make when the model includes it.
    public var camera: String? {
        switch (cameraMake?.trimmingCharacters(in: .whitespaces), cameraModel?.trimmingCharacters(in: .whitespaces)) {
        case let (make?, model?) where model.lowercased().hasPrefix(make.lowercased()): model
        case let (make?, model?): "\(make) \(model)"
        case let (make?, nil): make
        case let (nil, model?): model
        case (nil, nil): nil
        }
    }

    /// Reads ImageIO properties for one image.
    public init?(properties: [CFString: Any]) {
        guard let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }

        // Orientations 5–8 are rotated a quarter turn, so width and height swap.
        let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        let swapped = (5...8).contains(orientation)
        pixelWidth = swapped ? height : width
        pixelHeight = swapped ? width : height

        colorModel = properties[kCGImagePropertyColorModel] as? String
        colorProfile = properties[kCGImagePropertyProfileName] as? String
        bitsPerComponent = properties[kCGImagePropertyDepth] as? Int
        dpi = (properties[kCGImagePropertyDPIWidth] as? Double).map { Int($0.rounded()) }
        hasAlpha = properties[kCGImagePropertyHasAlpha] as? Bool ?? false

        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        cameraMake = (tiff[kCGImagePropertyTIFFMake] as? String)?.trimmedOrNil
        cameraModel = (tiff[kCGImagePropertyTIFFModel] as? String)?.trimmedOrNil
        lensModel = (exif[kCGImagePropertyExifLensModel] as? String)?.trimmedOrNil
        dateTaken = (exif[kCGImagePropertyExifDateTimeOriginal] as? String).flatMap(Self.parseExifDate)
    }

    /// EXIF dates look like "2015:07:18 14:32:05" with no time zone.
    public static func parseExifDate(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.date(from: text)
    }
}

/// Decodes an original image for the viewer, upright according to its
/// orientation metadata. The file on disk is never changed.
public nonisolated enum ImageLoader {
    /// The largest side a GPU texture reliably supports. Bigger images are
    /// shown scaled to this; notes are stored as fractions, so they still line up.
    public static let maxDisplaySide = 16_384

    /// ImageIO decodes on its own threads at default priority, so images
    /// are decoded at that priority too. Higher, and the thread waiting on
    /// ImageIO's is a priority inversion, which Xcode reports.
    public static let decodePriority = TaskPriority.medium

    public struct Loaded: Sendable {
        public let image: CGImage
        public let metadata: ImageMetadata

        public init(image: CGImage, metadata: ImageMetadata) {
            self.image = image
            self.metadata = metadata
        }

        /// True when the image is shown smaller than the original.
        public var isDownscaled: Bool {
            image.width < metadata.pixelWidth || image.height < metadata.pixelHeight
        }
    }

    public enum LoadError: LocalizedError {
        case unreadable

        public var errorDescription: String? {
            String(localized: "This image couldn't be opened. The saved copy may be damaged.", bundle: #bundle)
        }
    }

    public static func load(_ url: URL) throws -> Loaded {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let metadata = ImageMetadata(properties: properties)
        else { throw LoadError.unreadable }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: min(max(metadata.pixelWidth, metadata.pixelHeight), maxDisplaySide),
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw LoadError.unreadable
        }
        return Loaded(image: image, metadata: metadata)
    }
}
