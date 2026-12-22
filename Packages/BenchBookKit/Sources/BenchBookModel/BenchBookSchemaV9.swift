import Foundation
import SwiftData

/// Schema 9: favourite projects (issue #106). A Project can be marked as a
/// favourite, shown in a Favourites section at the top of the sidebar. The
/// upgrade only adds a field, so it's lightweight: every project starts as
/// not a favourite.
///
/// Schema 9 rules (favourites, #106):
/// - A favourite is personal, like paint ownership: it's kept in backups but
///   never written to a project file, and an imported project isn't one.
///   Replacing a project on import keeps whether it was a favourite.
///
/// Schema 8: competition entry sheets (issue #56). A Project can have one
/// EntrySheet: the cover details, work done and finish notes for a show,
/// with the build photos and reference images chosen for it, each with a
/// position and caption. The upgrade only adds, so it's lightweight.
///
/// Schema 8 also indexes `Paint.identityKey`, which every paint, Scalemates
/// and project import looks up once per paint, and `Reference.kindRaw`,
/// which finds links still missing their details at launch (#74). Indexes
/// don't change the library format.
///
/// Schema 8 rules (entry sheets, #56):
/// - Deleting a Project deletes its EntrySheet, and deleting a sheet
///   deletes its items, never the photos or references they show.
/// - Deleting a BuildPhoto or Reference deletes the sheet items showing it,
///   so it drops off the sheet.
/// - An item shows exactly one build photo or one image reference of the
///   sheet's own project.
///
/// Schema 7: an aftermarket item's material is kept apart from what the part
/// is (issue #50), so a part can be resin wheels. `AftermarketItem` gains
/// `materialRaw`; the upgrade turns the old material-style types (resin,
/// photo-etch, 3D printed, metal) into part Other with that material.
///
/// Schema 7 rules (aftermarket materials, #50):
/// - `typeRaw` is what the part is and `materialRaw` what it's made of, or
///   nil. See `AftermarketType.normalised` for reading older values.
///
/// Schema 6: custom mixes (issue #42). A Paint can be a mix, with a recipe
/// of other catalogue paints, each with a number of parts.
///
/// Schema 6 rules:
/// - Deleting a mix deletes its recipe parts, never the paints in them.
/// - A Paint can't be deleted while a recipe uses it. PaintService enforces
///   this, as for projects.
/// - A recipe's paints aren't mixes, and each appears once.
///
/// Schema 5: a paint's colour standard is split into a system and a code,
/// and paints gain a match and a type (issue #42). A project paint's guide
/// standard gets the same split. The upgrade parses the old text into the
/// system and code (`PaintStandardParser`).
///
/// Schema 5 rules (paint standards, #42):
/// - A paint with no standard system has an empty standard code and match.
///
/// Schema 4 rules (kits in projects, #44):
/// - A Kit belongs to at most one Project. Deleting a Project never deletes
///   its Kits; they go back to the catalogue, unallocated.
///
/// Schema 3 rules (kits, #41):
/// - Each Kit is one physical kit: two boxes of the same kit are two Kits.
/// - Deleting a Kit never deletes its picture's ManagedAsset directly;
///   unused assets are removed by the service that deleted the Kit.
///
/// Schema 2 rules (build photos, #43):
/// - Deleting a Project deletes its BuildPhotos.
/// - Deleting a BuildPhoto deletes its tag links and box notes, but never its
///   ManagedAsset directly; `BuildPhotoService` removes unused assets.
/// - Deleting a Tag deletes its build photo links, never the BuildPhotos.
///
/// Schema 1 rules:
/// - Deleting a Project deletes its References.
/// - Deleting a Reference deletes its tag links and video moments, but never
///   its ManagedAsset directly; `ReferenceService` removes unused assets.
/// - Deleting a Tag deletes its links, never the References.
/// - Deleting a Reference deletes its markups.
/// - Deleting a Project deletes its ProjectPaints, never the Paints.
/// - Deleting a Project deletes its AftermarketItems. Deleting an item
///   never deletes its image's ManagedAsset directly; AftermarketService
///   removes unused assets.
/// - A Paint can't be deleted while a ProjectPaint uses it. PaintService
///   enforces this (SwiftData doesn't enforce a .deny rule); deleting a
///   Paint deletes its ownership record.
public enum BenchBookSchemaV9: VersionedSchema {
    public static let versionIdentifier = Schema.Version(9, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [
            Project.self, Reference.self, ManagedAsset.self, Tag.self, ReferenceTag.self, VideoMoment.self,
            Paint.self, OwnedPaint.self, ProjectPaint.self, AftermarketItem.self, Markup.self,
            BuildPhoto.self, BuildPhotoTag.self, Kit.self, PaintMixPart.self, EntrySheet.self, EntrySheetItem.self,
        ]
    }

    @Model
    public final class Project {
        public var id: UUID
        public var createdAt: Date
        public var updatedAt: Date

        public var name: String
        /// What the model shows, e.g. "F-16CJ Block 50".
        public var subject: String
        public var markingsScheme: String?
        public var notes: String?
        /// A `ProjectStatus` raw value. Nil, as in libraries from before
        /// schema 10, means Researching.
        public var statusRaw: String?

        /// The kits this project builds. Nullify: deleting the project keeps them.
        @Relationship(deleteRule: .nullify, inverse: \Kit.project)
        public var kits: [Kit] = []

        @Relationship(deleteRule: .cascade, inverse: \Reference.project)
        public var references: [Reference] = []

        @Relationship(deleteRule: .cascade, inverse: \ProjectPaint.project)
        public var paintRequirements: [ProjectPaint] = []

        @Relationship(deleteRule: .cascade, inverse: \AftermarketItem.project)
        public var aftermarketItems: [AftermarketItem] = []

        @Relationship(deleteRule: .cascade, inverse: \BuildPhoto.project)
        public var buildPhotos: [BuildPhoto] = []
        /// The build photo shown in the project's header, usually the
        /// completed model. Nil, or the ID of a deleted photo, shows none.
        public var projectPhotoID: UUID?

        /// The project's competition entry sheet, if one has been started.
        @Relationship(deleteRule: .cascade, inverse: \EntrySheet.project)
        public var entrySheet: EntrySheet?

        /// Shown in the sidebar's Favourites section. Personal: never written
        /// to a project file.
        public var isFavorite: Bool = false

        public init(
            id: UUID = UUID(),
            name: String,
            subject: String = "",
            markingsScheme: String? = nil,
            notes: String? = nil,
            createdAt: Date = .now
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.name = name
            self.subject = subject
            self.markingsScheme = markingsScheme
            self.notes = notes
        }
    }

    /// One saved object in a Project. See `ReferenceKind` for the kinds.
    @Model
    public final class Reference {
        #Index<Reference>([\.kindRaw])

        public var id: UUID
        public var createdAt: Date
        public var updatedAt: Date

        /// Required by the domain; optional only because SwiftData to-one
        /// relationships must be.
        public var project: Project?
        public var kindRaw: String

        public var title: String?
        public var note: String?
        /// The captured text, for text snippets only.
        public var text: String?

        /// The page the item came from. Required for webpage and video links.
        public var sourcePageURL: URL?
        /// The direct image/PDF URL, when known.
        public var originalResourceURL: URL?
        public var capturedAt: Date

        /// The stored original, for images, PDFs and Markdown files.
        @Relationship(deleteRule: .nullify, inverse: \ManagedAsset.references)
        public var asset: ManagedAsset?

        @Relationship(deleteRule: .cascade, inverse: \ReferenceTag.reference)
        public var tagLinks: [ReferenceTag] = []

        @Relationship(deleteRule: .cascade, inverse: \VideoMoment.reference)
        public var videoMoments: [VideoMoment] = []

        /// Notes, highlights and arrows drawn on a PDF, or notes on an image.
        /// Empty for other kinds.
        @Relationship(deleteRule: .cascade, inverse: \Markup.reference)
        public var markups: [Markup] = []

        /// Entry sheet places showing this image; they go when it does.
        @Relationship(deleteRule: .cascade, inverse: \EntrySheetItem.reference)
        public var entrySheetItems: [EntrySheetItem] = []

        // Video details, for video links. Fetched after saving; nil until
        // then, or when the site doesn't say. The poster image is stored in
        // the asset library's Posters folder, named by this Reference's id.
        public var videoChannel: String?
        public var videoChannelURL: URL?
        public var videoDurationSeconds: Double?
        public var videoPublishedAt: Date?
        public var videoDescription: String?
        /// When details were last fetched. Nil means not yet, so they're
        /// fetched next time BenchBook can reach the site.
        public var videoInfoFetchedAt: Date?

        // Webpage preview details, for webpages. Fetched after saving; nil
        // until then, or when the page doesn't say. The preview image is
        // stored in the Posters folder, like a video's poster.
        public var linkSiteName: String?
        public var linkDescription: String?
        /// When the preview was last fetched. Nil means not yet.
        public var linkPreviewFetchedAt: Date?

        public init(
            id: UUID = UUID(),
            project: Project,
            kind: ReferenceKind,
            title: String? = nil,
            note: String? = nil,
            text: String? = nil,
            sourcePageURL: URL? = nil,
            originalResourceURL: URL? = nil,
            capturedAt: Date = .now
        ) {
            self.id = id
            self.createdAt = capturedAt
            self.updatedAt = capturedAt
            self.project = project
            self.kindRaw = kind.rawValue
            self.title = title
            self.note = note
            self.text = text
            self.sourcePageURL = sourcePageURL
            self.originalResourceURL = originalResourceURL
            self.capturedAt = capturedAt
        }
    }

    /// Metadata for one app-managed original file. The bytes live on disk
    /// under the asset library's Originals folder, never in the store.
    @Model
    public final class ManagedAsset {
        /// Also the file name of the original, e.g. Originals/<id>.jpg.
        public var id: UUID
        public var createdAt: Date
        public var updatedAt: Date

        /// Relative to the asset library root. Never an absolute path.
        public var originalRelativePath: String
        public var originalFilename: String?
        public var mimeType: String
        public var byteCount: Int64
        public var sha256: String
        public var pixelWidth: Int?
        public var pixelHeight: Int?

        public var references: [Reference] = []
        /// Aftermarket items using this file as their picture.
        public var aftermarketItems: [AftermarketItem] = []
        public var buildPhotos: [BuildPhoto] = []
        /// Kits using this file as their box art. Copies of a kit share one file.
        public var kits: [Kit] = []

        public init(
            id: UUID,
            originalRelativePath: String,
            originalFilename: String?,
            mimeType: String,
            byteCount: Int64,
            sha256: String,
            pixelWidth: Int? = nil,
            pixelHeight: Int? = nil,
            createdAt: Date = .now
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.originalRelativePath = originalRelativePath
            self.originalFilename = originalFilename
            self.mimeType = mimeType
            self.byteCount = byteCount
            self.sha256 = sha256
            self.pixelWidth = pixelWidth
            self.pixelHeight = pixelHeight
        }
    }

    /// A lightweight label shared across the library. Not a folder.
    @Model
    public final class Tag {
        public var id: UUID
        public var createdAt: Date
        public var updatedAt: Date

        /// As the user first typed it, e.g. "Wheel Well".
        public var name: String
        /// Lowercased, single-spaced form used for duplicate checks.
        public var normalizedName: String
        /// A `TagColor` raw value such as "blue", or nil for the default tint.
        public var colorName: String?

        @Relationship(deleteRule: .cascade, inverse: \ReferenceTag.tag)
        public var referenceLinks: [ReferenceTag] = []

        @Relationship(deleteRule: .cascade, inverse: \BuildPhotoTag.tag)
        public var buildPhotoLinks: [BuildPhotoTag] = []

        public init(id: UUID = UUID(), name: String, normalizedName: String, createdAt: Date = .now) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.name = name
            self.normalizedName = normalizedName
        }
    }

    /// One Reference–Tag link.
    @Model
    public final class ReferenceTag {
        public var id: UUID
        public var createdAt: Date
        public var updatedAt: Date

        public var reference: Reference?
        public var tag: Tag?

        public init(id: UUID = UUID(), reference: Reference, tag: Tag, createdAt: Date = .now) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.reference = reference
            self.tag = tag
        }
    }

    /// A point of interest in a linked video, in seconds from the start.
    @Model
    public final class VideoMoment {
        public var id: UUID
        public var createdAt: Date
        public var updatedAt: Date

        public var reference: Reference?
        public var offsetSeconds: Double
        public var title: String?
        public var note: String?

        public init(
            id: UUID = UUID(),
            reference: Reference,
            offsetSeconds: Double,
            title: String? = nil,
            note: String? = nil,
            createdAt: Date = .now
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.reference = reference
            self.offsetSeconds = offsetSeconds
            self.title = title
            self.note = note
        }
    }

    /// A commercial paint, e.g. Tamiya XF-54 Dark Sea Grey. Not a real-world
    /// colour standard such as FS 36270; those are modelled separately later.
    @Model
    public final class Paint {
        #Index<Paint>([\.identityKey])

        public var id: UUID
        public var createdAt: Date
        public var updatedAt: Date

        public var brand: String
        public var range: String
        public var code: String
        public var name: String
        public var notes: String?
        /// Approximate on-screen colour as "#RRGGBB" (sRGB), for recognition only.
        public var swatchHex: String?
        /// A `PaintStandardSystem` raw value, e.g. "fs595". Empty for none.
        public var standardSystemRaw: String = ""
        /// The code within the system, e.g. "36270" or "76". For Multiple and
        /// Custom, free text such as "FS 36375 / BS 637". Empty if unknown.
        public var standardCode: String = ""
        /// A `PaintMatch` raw value. Empty when not set.
        public var matchRaw: String = ""
        /// A `PaintType` raw value, e.g. "lacquer". Empty when not set.
        public var typeRaw: String = ""

        /// A custom mix of other paints, with a recipe. Its code is optional,
        /// and it's owned when every paint in the recipe is.
        public var isMix: Bool = false

        /// Normalized brand, range and code (brand and name for a mix), for
        /// duplicate checks. One per library.
        public var identityKey: String

        /// Present when the user owns this paint.
        @Relationship(deleteRule: .cascade, inverse: \OwnedPaint.paint)
        public var ownership: OwnedPaint?

        /// Projects that use this paint. While any exist, PaintService refuses
        /// to delete the paint.
        @Relationship(deleteRule: .nullify, inverse: \ProjectPaint.selectedPaint)
        public var projectSelections: [ProjectPaint] = []

        /// A mix's recipe. Empty for other paints.
        @Relationship(deleteRule: .cascade, inverse: \PaintMixPart.mix)
        public var recipe: [PaintMixPart] = []

        /// Recipes this paint is in. While any exist, PaintService refuses to
        /// delete the paint.
        @Relationship(deleteRule: .nullify, inverse: \PaintMixPart.paint)
        public var mixParts: [PaintMixPart] = []

        public init(
            id: UUID = UUID(),
            brand: String,
            range: String = "",
            code: String,
            name: String = "",
            notes: String? = nil,
            swatchHex: String? = nil,
            identityKey: String,
            createdAt: Date = .now
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.brand = brand
            self.range = range
            self.code = code
            self.name = name
            self.notes = notes
            self.swatchHex = swatchHex
            self.identityKey = identityKey
        }
    }

    /// One line of a mix's recipe, e.g. 3 parts XF-2 White.
    @Model
    public final class PaintMixPart {
        public var id: UUID
        public var createdAt: Date
        public var updatedAt: Date

        public var mix: Paint?
        public var paint: Paint?
        /// More than zero, e.g. 3 or 1.5.
        public var parts: Double
        /// The line's place in the recipe, from 0.
        public var position: Int

        public init(id: UUID = UUID(), mix: Paint, paint: Paint, parts: Double, position: Int, createdAt: Date = .now) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.mix = mix
            self.paint = paint
            self.parts = parts
            self.position = position
        }
    }

    /// The user owns a Paint. Removing ownership deletes only this record.
    @Model
    public final class OwnedPaint {
        public var id: UUID
        public var createdAt: Date
        public var updatedAt: Date

        public var paint: Paint?

        public init(id: UUID = UUID(), paint: Paint, createdAt: Date = .now) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.paint = paint
        }
    }

    /// A colour a Project needs and the paint chosen for it, independent of
    /// whether it's owned. Either can be missing: a colour with no paint
    /// chosen yet, or a paint with no standard (e.g. Flat Black).
    @Model
    public final class ProjectPaint {
        public var id: UUID
        public var createdAt: Date
        public var updatedAt: Date

        public var project: Project?
        public var selectedPaint: Paint?
        /// The guide standard's `PaintStandardSystem` raw value. Empty for none.
        public var standardSystemRaw: String = ""
        /// The guide standard's code, e.g. "36270", split as for a Paint.
        public var standard: String?
        /// e.g. "Upper surfaces, pylons".
        public var usedFor: String?
        public var notes: String?

        public init(
            id: UUID = UUID(),
            project: Project,
            paint: Paint? = nil,
            standard: String? = nil,
            usedFor: String? = nil,
            createdAt: Date = .now
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.project = project
            self.selectedPaint = paint
            self.standard = standard
            self.usedFor = usedFor
        }
    }

    /// A part bought or considered for one Project, such as decals, a resin
    /// cockpit or a 3D-printed FOD cover. Decals are a type, not a separate
    /// kind of record.
    @Model
    public final class AftermarketItem {
        public var id: UUID
        public var createdAt: Date
        public var updatedAt: Date

        public var project: Project?

        /// e.g. "50th Anniversary 2015". Required.
        public var productName: String
        /// e.g. "Galaxy Models". Empty if unknown.
        public var manufacturer: String
        /// The maker's catalogue number, e.g. "G48-012".
        public var productNumber: String?
        /// What the part is, stored as `AftermarketType.rawValue`.
        public var typeRaw: String
        /// What it's made of, stored as `AftermarketMaterial.rawValue`.
        /// Nil for none, as for decals and masks.
        public var materialRaw: String?
        /// Stored as `AftermarketStatus.rawValue`.
        public var statusRaw: String
        /// Scale or the kit it fits, e.g. "1:48, Tamiya F-16C".
        public var scaleCompatibility: String?
        public var productURL: URL?
        public var notes: String?

        /// An optional picture of the part. Not a Reference.
        @Relationship(deleteRule: .nullify, inverse: \ManagedAsset.aftermarketItems)
        public var imageAsset: ManagedAsset?

        public init(
            id: UUID = UUID(),
            project: Project,
            productName: String,
            manufacturer: String = "",
            typeRaw: String,
            materialRaw: String? = nil,
            statusRaw: String,
            createdAt: Date = .now
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.project = project
            self.productName = productName
            self.manufacturer = manufacturer
            self.typeRaw = typeRaw
            self.materialRaw = materialRaw
            self.statusRaw = statusRaw
        }
    }

    /// A note, highlight or arrow drawn on a PDF page, or a note box drawn
    /// on an image or a build photo. The file itself is never changed;
    /// markups are drawn over it.
    ///
    /// Positions depend on the Reference's kind, so they hold at any zoom:
    /// - PDF: the page's own coordinates (points, origin at the bottom left).
    /// - Image: fractions (0...1) of the image's width and height, from its
    ///   top-left corner. Images only have notes, all on page 0.
    @Model
    public final class Markup {
        public var id: UUID
        public var createdAt: Date
        public var updatedAt: Date

        /// Set for markups on a Reference; nil for notes on a build photo.
        public var reference: Reference?
        /// Set for box notes on a build photo; nil for markups on a Reference.
        public var buildPhoto: BuildPhoto?
        /// Zero-based page index.
        public var pageIndex: Int
        /// A `MarkupKind` raw value: "note", "highlight" or "arrow".
        public var kindRaw: String
        /// A `MarkupColor` raw value.
        public var colorName: String

        /// The area it covers.
        public var x: Double
        public var y: Double
        public var width: Double
        public var height: Double
        /// Stroke points as x, y pairs: the path of a highlight, or the
        /// start and end of an arrow. Empty for notes.
        public var points: [Double] = []

        public var text: String

        public init(
            id: UUID = UUID(),
            reference: Reference? = nil,
            buildPhoto: BuildPhoto? = nil,
            pageIndex: Int,
            kindRaw: String,
            colorName: String,
            x: Double,
            y: Double,
            width: Double,
            height: Double,
            points: [Double] = [],
            text: String = "",
            createdAt: Date = .now
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.reference = reference
            self.buildPhoto = buildPhoto
            self.pageIndex = pageIndex
            self.kindRaw = kindRaw
            self.colorName = colorName
            self.x = x
            self.y = y
            self.width = width
            self.height = height
            self.points = points
            self.text = text
        }
    }

    /// One of the user's own photos of a build: work in progress, or the
    /// completed model. Kept apart from References, which hold research.
    @Model
    public final class BuildPhoto {
        public var id: UUID
        public var createdAt: Date
        public var updatedAt: Date

        /// Required by the domain; optional only because SwiftData to-one
        /// relationships must be.
        public var project: Project?
        /// The stored original, kept byte for byte.
        @Relationship(deleteRule: .nullify, inverse: \ManagedAsset.buildPhotos)
        public var asset: ManagedAsset?

        /// Optional. The first line shows under the photo.
        public var notes: String?
        /// From the photo's EXIF date, or when it was added if it has none.
        /// The user can change it.
        public var takenAt: Date
        /// A `BuildPhotoStage` raw value: "wip" or "completed".
        public var stageRaw: String

        @Relationship(deleteRule: .cascade, inverse: \BuildPhotoTag.photo)
        public var tagLinks: [BuildPhotoTag] = []

        /// Note boxes drawn on the photo, as on reference images.
        @Relationship(deleteRule: .cascade, inverse: \Markup.buildPhoto)
        public var markups: [Markup] = []

        /// Entry sheet places showing this photo; they go when it does.
        @Relationship(deleteRule: .cascade, inverse: \EntrySheetItem.buildPhoto)
        public var entrySheetItems: [EntrySheetItem] = []

        public init(
            id: UUID = UUID(),
            project: Project,
            notes: String? = nil,
            takenAt: Date,
            stageRaw: String,
            createdAt: Date = .now
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.project = project
            self.notes = notes
            self.takenAt = takenAt
            self.stageRaw = stageRaw
        }
    }

    /// One BuildPhoto–Tag link.
    @Model
    public final class BuildPhotoTag {
        public var id: UUID
        public var createdAt: Date
        public var updatedAt: Date

        public var photo: BuildPhoto?
        public var tag: Tag?

        public init(id: UUID = UUID(), photo: BuildPhoto, tag: Tag, createdAt: Date = .now) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.photo = photo
            self.tag = tag
        }
    }

    /// One physical model kit the user owns or wants, in the library's
    /// catalogue. There's no quantity: each box is its own Kit, with its own
    /// status, price and notes. A project can use it.
    @Model
    public final class Kit {
        public var id: UUID
        public var createdAt: Date
        public var updatedAt: Date

        /// e.g. "Italeri". Required.
        public var brand: String
        /// The product's name as on the box, e.g. "Super Cobra". Required.
        public var name: String
        /// e.g. "1:72".
        public var scale: String?
        /// The maker's number, kept as text: "07109" keeps its zero.
        public var number: String?

        /// False for a kit the user wants but hasn't got yet.
        public var isOwned: Bool
        /// A `KitStatus` raw value: "bnib", "opened", "wip" or "built".
        public var statusRaw: String
        /// 1 to 5 stars, or nil for no rating.
        public var rating: Int?

        /// Scalemates, a shop or the maker.
        public var link: URL?
        /// In the library's one currency, which isn't stored.
        public var pricePaid: Decimal?
        public var isForSale: Bool
        /// Kept when For Sale is turned off.
        public var salePrice: Decimal?
        public var notes: String?

        /// Box art. Not a Reference.
        @Relationship(deleteRule: .nullify, inverse: \ManagedAsset.kits)
        public var picture: ManagedAsset?

        /// The project building this kit, or nil when it's unallocated.
        public var project: Project?

        public init(
            id: UUID = UUID(),
            brand: String,
            name: String,
            scale: String? = nil,
            number: String? = nil,
            isOwned: Bool = true,
            statusRaw: String = "bnib",
            createdAt: Date = .now
        ) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.brand = brand
            self.name = name
            self.scale = scale
            self.number = number
            self.isOwned = isOwned
            self.statusRaw = statusRaw
            self.isForSale = false
        }
    }

    /// A project's competition entry sheet: what goes in the PDF handed in
    /// with the model at a show. One per project.
    @Model
    public final class EntrySheet {
        public var id: UUID
        public var createdAt: Date
        public var updatedAt: Date

        public var project: Project?

        /// The name on the cover. Nil uses the project's name.
        public var modelName: String?
        /// An `EntryClass` raw value: "open" or "outOfBox".
        public var entryClassRaw: String = "open"
        /// The show's category code, e.g. "A12".
        public var category: String?
        public var entryNumber: String?
        /// Nil leaves the name off, for shows that judge entries anonymously.
        public var entrantName: String?
        /// Explanation or history of the subject, for the cover.
        public var history: String?
        /// The work done list. Nil until edited: until then the sheet lists
        /// the project's aftermarket parts and kits.
        public var workDone: String?
        /// Built from the kit with no changes or additions: the sheet says so
        /// in place of the work done list.
        public var isBuiltOutOfBox: Bool = false
        /// Why the model is finished as it is, before the colour references.
        public var finishNotes: String?
        /// Whether the project's photo is on the cover.
        public var showsProjectPhoto: Bool = true
        /// Whether the cover says the kit instructions are enclosed.
        public var mentionsInstructions: Bool = true

        @Relationship(deleteRule: .cascade, inverse: \EntrySheetItem.sheet)
        public var items: [EntrySheetItem] = []

        public init(id: UUID = UUID(), project: Project, createdAt: Date = .now) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.project = project
        }
    }

    /// A build photo or reference image chosen for an entry sheet, with its
    /// place and caption. Build photos go under work done, references under
    /// the colour scheme.
    @Model
    public final class EntrySheetItem {
        public var id: UUID
        public var createdAt: Date
        public var updatedAt: Date

        public var sheet: EntrySheet?
        /// Set for a build photo; nil for a reference.
        public var buildPhoto: BuildPhoto?
        /// Set for a reference image; nil for a build photo.
        public var reference: Reference?
        /// Order within its section, from 0.
        public var position: Int
        public var caption: String?

        public init(id: UUID = UUID(), sheet: EntrySheet, buildPhoto: BuildPhoto? = nil, reference: Reference? = nil,
             position: Int, caption: String? = nil, createdAt: Date = .now) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.sheet = sheet
            self.buildPhoto = buildPhoto
            self.reference = reference
            self.position = position
            self.caption = caption
        }
    }
}
