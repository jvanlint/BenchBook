import Foundation

/// The records of `library.json` in a format 2 file, as spec/library-format.md
/// describes them, so the Mac and Windows apps read each other's files.
///
/// Every table is optional when reading (missing means none), and fields
/// this version doesn't know are ignored. Optional fields are left out when
/// empty. Ids are uppercase UUIDs, dates ISO 8601 UTC with milliseconds,
/// amounts of money strings like "18.50".
public nonisolated struct LibraryRecords: Codable, Equatable, Sendable {
    public var schemaVersion: String
    public var projects: [ProjectRecord] = []
    public var references: [ReferenceRecord] = []
    public var assets: [AssetRecord] = []
    public var tags: [TagRecord] = []
    public var referenceTags: [ReferenceTagRecord] = []
    public var videoMoments: [VideoMomentRecord] = []
    public var markups: [MarkupRecord] = []
    public var paints: [PaintRecord] = []
    public var ownedPaints: [OwnedPaintRecord] = []
    public var paintMixParts: [PaintMixPartRecord] = []
    public var projectPaints: [ProjectPaintRecord] = []
    public var aftermarketItems: [AftermarketItemRecord] = []
    public var buildPhotos: [BuildPhotoRecord] = []
    public var buildPhotoTags: [BuildPhotoTagRecord] = []
    public var kits: [KitRecord] = []
    public var entrySheets: [EntrySheetRecord] = []
    public var entrySheetItems: [EntrySheetItemRecord] = []
    /// Schema 11 (#120).
    public var checklistItems: [ChecklistItemRecord] = []

    public init(schemaVersion: String) {
        self.schemaVersion = schemaVersion
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func table<T: Decodable>(_ key: CodingKeys) throws -> [T] { try c.decodeIfPresent([T].self, forKey: key) ?? [] }
        schemaVersion = try c.decode(String.self, forKey: .schemaVersion)
        projects = try table(.projects)
        references = try table(.references)
        assets = try table(.assets)
        tags = try table(.tags)
        referenceTags = try table(.referenceTags)
        videoMoments = try table(.videoMoments)
        markups = try table(.markups)
        paints = try table(.paints)
        ownedPaints = try table(.ownedPaints)
        paintMixParts = try table(.paintMixParts)
        projectPaints = try table(.projectPaints)
        aftermarketItems = try table(.aftermarketItems)
        buildPhotos = try table(.buildPhotos)
        buildPhotoTags = try table(.buildPhotoTags)
        kits = try table(.kits)
        entrySheets = try table(.entrySheets)
        entrySheetItems = try table(.entrySheetItems)
        checklistItems = try table(.checklistItems)
    }

    public static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(Self.dateText(date))
        }
        return encoder
    }

    public static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            // Milliseconds are written, but accept dates without them too.
            if let date = try? Date(text, strategy: Self.dateFormat) { return date }
            if let date = try? Date(text, strategy: .iso8601) { return date }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "“\(text)” isn't an ISO 8601 date.")
        }
        return decoder
    }

    public static let dateFormat = Date.ISO8601FormatStyle(includingFractionalSeconds: true, timeZone: .gmt)

    /// "2026-11-13T09:41:07.250Z", rounded to the millisecond, so reading a
    /// date and writing it again gives the same text.
    public static func dateText(_ date: Date) -> String {
        let milliseconds = Int64((date.timeIntervalSince1970 * 1000).rounded())
        let seconds = milliseconds.quotientAndRemainder(dividingBy: 1000)
        let whole = seconds.remainder < 0 ? seconds.quotient - 1 : seconds.quotient
        let fraction = (seconds.remainder + 1000) % 1000
        let base = Date(timeIntervalSince1970: TimeInterval(whole))
            .formatted(Date.ISO8601FormatStyle(timeZone: .gmt))
        return String(base.dropLast()) + String(format: ".%03lldZ", fraction)
    }

    /// "18.50" for an amount of money; nil for no amount.
    public static func decimalText(_ value: Decimal?) -> String? {
        value.map { NSDecimalNumber(decimal: $0).description(withLocale: Locale(identifier: "en_US_POSIX")) }
    }

    public static func decimal(_ text: String?) -> Decimal? {
        text.flatMap { Decimal(string: $0, locale: Locale(identifier: "en_US_POSIX")) }
    }
}

/// Text that's empty is left out, as the format says.
public nonisolated func nonEmpty(_ text: String?) -> String? {
    guard let text, !text.isEmpty else { return nil }
    return text
}

public nonisolated struct ProjectRecord: Codable, Equatable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var name: String
    public var subject: String
    public var markingsScheme: String?
    public var notes: String?
    public var status: String?
    public var projectPhotoId: UUID?
    /// Schema 9. In backups only: project files leave it out, as a favourite
    /// is personal. Missing means false.
    public var favorite: Bool?
    /// Schema 11 (#116): `name`, `dateAdded` or `custom`. Missing means `dateAdded`.
    public var referenceSort: String?
    /// Schema 11. Missing means the sort's own direction.
    public var referenceSortAscending: Bool?

    public init(id: UUID, createdAt: Date, updatedAt: Date, name: String, subject: String, markingsScheme: String? = nil, notes: String? = nil, status: String? = nil, projectPhotoId: UUID? = nil, favorite: Bool? = nil, referenceSort: String? = nil, referenceSortAscending: Bool? = nil) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.name = name
        self.subject = subject
        self.markingsScheme = markingsScheme
        self.notes = notes
        self.status = status
        self.projectPhotoId = projectPhotoId
        self.favorite = favorite
        self.referenceSort = referenceSort
        self.referenceSortAscending = referenceSortAscending
    }
}

public nonisolated struct ReferenceRecord: Codable, Equatable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var projectId: UUID
    public var kind: String
    public var title: String?
    public var note: String?
    public var text: String?
    public var sourcePageUrl: String?
    public var originalResourceUrl: String?
    public var capturedAt: Date
    public var assetId: UUID?
    public var videoChannel: String?
    public var videoChannelUrl: String?
    public var videoDurationSeconds: Double?
    public var videoPublishedAt: Date?
    public var videoDescription: String?
    public var videoInfoFetchedAt: Date?
    public var linkSiteName: String?
    public var linkDescription: String?
    public var linkPreviewFetchedAt: Date?
    /// Schema 11 (#116): its place in the project's custom order.
    public var sortIndex: Int?

    public init(id: UUID, createdAt: Date, updatedAt: Date, projectId: UUID, kind: String, title: String? = nil, note: String? = nil, text: String? = nil, sourcePageUrl: String? = nil, originalResourceUrl: String? = nil, capturedAt: Date, assetId: UUID? = nil, videoChannel: String? = nil, videoChannelUrl: String? = nil, videoDurationSeconds: Double? = nil, videoPublishedAt: Date? = nil, videoDescription: String? = nil, videoInfoFetchedAt: Date? = nil, linkSiteName: String? = nil, linkDescription: String? = nil, linkPreviewFetchedAt: Date? = nil, sortIndex: Int? = nil) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.projectId = projectId
        self.kind = kind
        self.title = title
        self.note = note
        self.text = text
        self.sourcePageUrl = sourcePageUrl
        self.originalResourceUrl = originalResourceUrl
        self.capturedAt = capturedAt
        self.assetId = assetId
        self.videoChannel = videoChannel
        self.videoChannelUrl = videoChannelUrl
        self.videoDurationSeconds = videoDurationSeconds
        self.videoPublishedAt = videoPublishedAt
        self.videoDescription = videoDescription
        self.videoInfoFetchedAt = videoInfoFetchedAt
        self.linkSiteName = linkSiteName
        self.linkDescription = linkDescription
        self.linkPreviewFetchedAt = linkPreviewFetchedAt
        self.sortIndex = sortIndex
    }
}

public nonisolated struct AssetRecord: Codable, Equatable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var originalRelativePath: String
    public var originalFilename: String?
    public var mimeType: String
    public var byteCount: Int64
    public var sha256: String
    public var pixelWidth: Int?
    public var pixelHeight: Int?

    public init(id: UUID, createdAt: Date, updatedAt: Date, originalRelativePath: String, originalFilename: String? = nil, mimeType: String, byteCount: Int64, sha256: String, pixelWidth: Int? = nil, pixelHeight: Int? = nil) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.originalRelativePath = originalRelativePath
        self.originalFilename = originalFilename
        self.mimeType = mimeType
        self.byteCount = byteCount
        self.sha256 = sha256
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
    }
}

public nonisolated struct TagRecord: Codable, Equatable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var name: String
    public var normalizedName: String
    public var color: String?

    public init(id: UUID, createdAt: Date, updatedAt: Date, name: String, normalizedName: String, color: String? = nil) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.name = name
        self.normalizedName = normalizedName
        self.color = color
    }
}

public nonisolated struct ReferenceTagRecord: Codable, Equatable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var referenceId: UUID
    public var tagId: UUID

    public init(id: UUID, createdAt: Date, updatedAt: Date, referenceId: UUID, tagId: UUID) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.referenceId = referenceId
        self.tagId = tagId
    }
}

public nonisolated struct BuildPhotoTagRecord: Codable, Equatable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var buildPhotoId: UUID
    public var tagId: UUID

    public init(id: UUID, createdAt: Date, updatedAt: Date, buildPhotoId: UUID, tagId: UUID) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.buildPhotoId = buildPhotoId
        self.tagId = tagId
    }
}

public nonisolated struct VideoMomentRecord: Codable, Equatable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var referenceId: UUID
    public var offsetSeconds: Double
    public var title: String?
    public var note: String?

    public init(id: UUID, createdAt: Date, updatedAt: Date, referenceId: UUID, offsetSeconds: Double, title: String? = nil, note: String? = nil) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.referenceId = referenceId
        self.offsetSeconds = offsetSeconds
        self.title = title
        self.note = note
    }
}

public nonisolated struct MarkupRecord: Codable, Equatable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var referenceId: UUID?
    public var buildPhotoId: UUID?
    public var pageIndex: Int
    public var kind: String
    public var color: String
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
    public var points: [Double]
    public var text: String

    public init(id: UUID, createdAt: Date, updatedAt: Date, referenceId: UUID? = nil, buildPhotoId: UUID? = nil, pageIndex: Int, kind: String, color: String, x: Double, y: Double, width: Double, height: Double, points: [Double], text: String) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.referenceId = referenceId
        self.buildPhotoId = buildPhotoId
        self.pageIndex = pageIndex
        self.kind = kind
        self.color = color
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.points = points
        self.text = text
    }
}

public nonisolated struct PaintRecord: Codable, Equatable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var brand: String
    public var range: String
    public var code: String
    public var name: String
    public var notes: String?
    public var swatchHex: String?
    public var standardSystem: String
    public var standardCode: String
    public var match: String
    public var type: String
    public var isMix: Bool
    public var identityKey: String

    public init(id: UUID, createdAt: Date, updatedAt: Date, brand: String, range: String, code: String, name: String, notes: String? = nil, swatchHex: String? = nil, standardSystem: String, standardCode: String, match: String, type: String, isMix: Bool, identityKey: String) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.brand = brand
        self.range = range
        self.code = code
        self.name = name
        self.notes = notes
        self.swatchHex = swatchHex
        self.standardSystem = standardSystem
        self.standardCode = standardCode
        self.match = match
        self.type = type
        self.isMix = isMix
        self.identityKey = identityKey
    }
}

public nonisolated struct OwnedPaintRecord: Codable, Equatable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var paintId: UUID

    public init(id: UUID, createdAt: Date, updatedAt: Date, paintId: UUID) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.paintId = paintId
    }
}

public nonisolated struct PaintMixPartRecord: Codable, Equatable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var mixId: UUID
    public var paintId: UUID
    public var parts: Double
    public var position: Int

    public init(id: UUID, createdAt: Date, updatedAt: Date, mixId: UUID, paintId: UUID, parts: Double, position: Int) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.mixId = mixId
        self.paintId = paintId
        self.parts = parts
        self.position = position
    }
}

public nonisolated struct ProjectPaintRecord: Codable, Equatable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var projectId: UUID
    public var paintId: UUID?
    public var standardSystem: String
    public var standard: String?
    public var usedFor: String?
    public var notes: String?

    public init(id: UUID, createdAt: Date, updatedAt: Date, projectId: UUID, paintId: UUID? = nil, standardSystem: String, standard: String? = nil, usedFor: String? = nil, notes: String? = nil) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.projectId = projectId
        self.paintId = paintId
        self.standardSystem = standardSystem
        self.standard = standard
        self.usedFor = usedFor
        self.notes = notes
    }
}

/// An aftermarket part. From schema 13 (#119) it's in the catalogue, like a
/// kit: `projectId` is optional, and it has a kit's fields. Older records
/// have an old status ("considering"…) and `scaleCompatibility` in place of
/// `scale` and `fits`; readers convert them (`AftermarketUpgrade`).
public nonisolated struct AftermarketItemRecord: Codable, Equatable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var projectId: UUID?
    public var productName: String
    public var manufacturer: String
    public var productNumber: String?
    public var type: String
    public var material: String?
    public var status: String
    public var scale: String?
    public var fits: String?
    /// Nil in records from before schema 13.
    public var owned: Bool?
    public var rating: Int?
    public var productUrl: String?
    public var pricePaid: String?
    /// Nil in records from before schema 13.
    public var forSale: Bool?
    public var salePrice: String?
    public var notes: String?
    public var imageAssetId: UUID?
    /// Only in records from before schema 13: "Scale or kit".
    public var scaleCompatibility: String?

    public init(id: UUID, createdAt: Date, updatedAt: Date, projectId: UUID? = nil, productName: String, manufacturer: String, productNumber: String? = nil, type: String, material: String? = nil, status: String, scale: String? = nil, fits: String? = nil, owned: Bool? = nil, rating: Int? = nil, productUrl: String? = nil, pricePaid: String? = nil, forSale: Bool? = nil, salePrice: String? = nil, notes: String? = nil, imageAssetId: UUID? = nil, scaleCompatibility: String? = nil) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.projectId = projectId
        self.productName = productName
        self.manufacturer = manufacturer
        self.productNumber = productNumber
        self.type = type
        self.material = material
        self.status = status
        self.scale = scale
        self.fits = fits
        self.owned = owned
        self.rating = rating
        self.productUrl = productUrl
        self.pricePaid = pricePaid
        self.forSale = forSale
        self.salePrice = salePrice
        self.notes = notes
        self.imageAssetId = imageAssetId
        self.scaleCompatibility = scaleCompatibility
    }
}

public nonisolated struct BuildPhotoRecord: Codable, Equatable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var projectId: UUID
    public var assetId: UUID
    public var notes: String?
    public var takenAt: Date
    public var stage: String

    public init(id: UUID, createdAt: Date, updatedAt: Date, projectId: UUID, assetId: UUID, notes: String? = nil, takenAt: Date, stage: String) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.projectId = projectId
        self.assetId = assetId
        self.notes = notes
        self.takenAt = takenAt
        self.stage = stage
    }
}

public nonisolated struct KitRecord: Codable, Equatable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var brand: String
    public var name: String
    public var scale: String?
    public var number: String?
    public var owned: Bool
    public var status: String
    public var rating: Int?
    public var link: String?
    public var pricePaid: String?
    public var forSale: Bool
    public var salePrice: String?
    public var notes: String?
    public var pictureAssetId: UUID?
    public var projectId: UUID?

    public init(id: UUID, createdAt: Date, updatedAt: Date, brand: String, name: String, scale: String? = nil, number: String? = nil, owned: Bool, status: String, rating: Int? = nil, link: String? = nil, pricePaid: String? = nil, forSale: Bool, salePrice: String? = nil, notes: String? = nil, pictureAssetId: UUID? = nil, projectId: UUID? = nil) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.brand = brand
        self.name = name
        self.scale = scale
        self.number = number
        self.owned = owned
        self.status = status
        self.rating = rating
        self.link = link
        self.pricePaid = pricePaid
        self.forSale = forSale
        self.salePrice = salePrice
        self.notes = notes
        self.pictureAssetId = pictureAssetId
        self.projectId = projectId
    }
}

/// A project's competition entry sheet. Schema 8.
public nonisolated struct EntrySheetRecord: Codable, Equatable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var projectId: UUID
    public var modelName: String?
    public var entryClass: String
    public var category: String?
    public var entryNumber: String?
    public var entrantName: String?
    public var history: String?
    /// Missing until the user edits it. Empty is kept: they cleared it.
    public var workDone: String?
    public var builtOutOfBox: Bool
    public var finishNotes: String?
    public var showsProjectPhoto: Bool
    public var mentionsInstructions: Bool

    public init(id: UUID, createdAt: Date, updatedAt: Date, projectId: UUID, modelName: String? = nil, entryClass: String, category: String? = nil, entryNumber: String? = nil, entrantName: String? = nil, history: String? = nil, workDone: String? = nil, builtOutOfBox: Bool, finishNotes: String? = nil, showsProjectPhoto: Bool, mentionsInstructions: Bool) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.projectId = projectId
        self.modelName = modelName
        self.entryClass = entryClass
        self.category = category
        self.entryNumber = entryNumber
        self.entrantName = entrantName
        self.history = history
        self.workDone = workDone
        self.builtOutOfBox = builtOutOfBox
        self.finishNotes = finishNotes
        self.showsProjectPhoto = showsProjectPhoto
        self.mentionsInstructions = mentionsInstructions
    }
}

/// A build photo or reference image on an entry sheet. Schema 8.
public nonisolated struct EntrySheetItemRecord: Codable, Equatable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var entrySheetId: UUID
    public var buildPhotoId: UUID?
    public var referenceId: UUID?
    public var position: Int
    public var caption: String?

    public init(id: UUID, createdAt: Date, updatedAt: Date, entrySheetId: UUID, buildPhotoId: UUID? = nil, referenceId: UUID? = nil, position: Int, caption: String? = nil) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.entrySheetId = entrySheetId
        self.buildPhotoId = buildPhotoId
        self.referenceId = referenceId
        self.position = position
        self.caption = caption
    }
}

/// Schema 11 (#120): one line of a project's checklist.
public nonisolated struct ChecklistItemRecord: Codable, Equatable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var projectId: UUID
    public var text: String
    public var done: Bool
    /// Its place in the list, from 0.
    public var sortIndex: Int

    public init(id: UUID, createdAt: Date, updatedAt: Date, projectId: UUID, text: String, done: Bool, sortIndex: Int) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.projectId = projectId
        self.text = text
        self.done = done
        self.sortIndex = sortIndex
    }
}
