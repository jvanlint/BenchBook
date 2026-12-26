import Foundation
import SwiftData

/// Schema 13: the aftermarket catalogue (issue #119). An AftermarketItem
/// is one physical part in the library's catalogue, like a Kit, in at most
/// one Project. It gains a kit's fields: scale, Owned, a `KitStatus`, a
/// rating, price paid, For Sale and sale price. "Scale or kit" becomes
/// `fits`, with any scale at its start moved to `scale`. Deleting a Project
/// keeps its parts, unallocated.
///
/// The upgrade is lightweight; the values are converted after it, each time
/// a library opens (`AftermarketUpgrade`), so a part with an old status,
/// such as "considering", is converted wherever it came from.
///
/// Schema 13 rules (aftermarket catalogue, #119):
/// - `statusRaw` is a `KitStatus` raw value. Old project statuses
///   (considering, ordered, inStash, using, used, notUsing) are converted
///   and never written again.
///
/// Schema 12: checklists (issue #120). A Project can have a checklist:
/// ChecklistItems with text, a tick and a place in the list. The upgrade
/// only adds a model, so it's lightweight: every project starts with an
/// empty checklist.
///
/// Schema 12 rules (checklists, #120):
/// - Deleting a Project deletes its ChecklistItems.
/// - Items are listed by `sortIndex`, then `createdAt`; a new item goes at
///   the end. Rearranging renumbers them 0, 1, 2….
///
/// Schema 11: sorting a project's references (issue #116). A Project keeps
/// how its References tab is sorted, and each Reference its place in the
/// project's custom order. The upgrade only adds optional attributes, so
/// it's lightweight: every project sorts by date added, newest first, as
/// before.
///
/// Schema 11 rules (reference sorting, #116):
/// - `Project.referenceSortRaw` is a `ReferenceSort` raw value; nil means
///   Date Added. `referenceSortAscending` nil means the sort's own
///   direction: Name A to Z, Date Added newest first.
/// - `Reference.sortIndex` is its place in the custom order. References
///   without one come after those with one, oldest added first, so a new
///   reference joins the end. Rearranging changes no `updatedAt`.
/// - A reference moved to another project loses its place.
///
/// Schema 10: ready for iCloud sync (issues #109, #111). CloudKit needs
/// every attribute to have a default or be optional, and every relationship
/// to be optional. Each attribute gets the value the app already treats as
/// empty or unknown, and each to-many list is stored optional under a new
/// name (`storedKits` for `kits`, renamed with `originalName`), with a
/// non-optional accessor under the old name. ManagedAsset gains `data`,
/// nil until sync is on. The upgrade changes no values, so it's lightweight.
///
/// Schema 10 rules (iCloud, #109):
/// - Every attribute has a default or is optional; every relationship is
///   optional; no unique constraints; no `.deny` delete rules.
/// - Initialisers still set `id`, `createdAt` and `updatedAt` explicitly:
///   SwiftData stores `UUID()` and `Date.now` defaults as one fixed value.
/// - Code reads and writes the non-optional accessors (`kits`), never the
///   stored lists (`storedKits`), except in a `#Predicate` or sort.
/// - `ManagedAsset.data` is set only while sync is on; with sync off,
///   `Library/Originals` holds every file, as before.
/// - Once the CloudKit schema is deployed to production (#114), schema
///   changes may only add things: new models, and new attributes with a
///   default or optional. Never rename (not even with `originalName`),
///   remove, or change the type of a model, attribute or relationship, and
///   never make an optional one required: Macs on older versions keep
///   syncing the same records. Each new schema is pushed to the development
///   environment (`-BenchBookInitializeCloudKitSchema YES`), then deployed to
///   production in the CloudKit Console before the release that uses it.
///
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
public enum BenchBookSchemaV13: VersionedSchema {
    public static let versionIdentifier = Schema.Version(13, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [
            Project.self, Reference.self, ManagedAsset.self, Tag.self, ReferenceTag.self, VideoMoment.self,
            Paint.self, OwnedPaint.self, ProjectPaint.self, AftermarketItem.self, Markup.self,
            BuildPhoto.self, BuildPhotoTag.self, Kit.self, PaintMixPart.self, EntrySheet.self, EntrySheetItem.self,
            ChecklistItem.self,
        ]
    }

    @Model
    public final class Project {
        public var id: UUID = UUID()
        public var createdAt: Date = Date.now
        public var updatedAt: Date = Date.now

        public var name: String = ""
        /// What the model shows, e.g. "F-16CJ Block 50".
        public var subject: String = ""
        public var markingsScheme: String?
        public var notes: String?
        /// A `ProjectStatus` raw value. Nil, as in libraries from before
        /// schema 10, means Researching.
        public var statusRaw: String?

        /// The kits this project builds. Nullify: deleting the project keeps them.
        @Relationship(deleteRule: .nullify, originalName: "kits", inverse: \Kit.project)
        public var storedKits: [Kit]? = []
        /// `storedKits`, never nil. Read and write this, not the stored list.
        public var kits: [Kit] {
            get { storedKits ?? [] }
            set { storedKits = newValue }
        }

        @Relationship(deleteRule: .cascade, originalName: "references", inverse: \Reference.project)
        public var storedReferences: [Reference]? = []
        /// `storedReferences`, never nil. Read and write this, not the stored list.
        public var references: [Reference] {
            get { storedReferences ?? [] }
            set { storedReferences = newValue }
        }

        @Relationship(deleteRule: .cascade, originalName: "paintRequirements", inverse: \ProjectPaint.project)
        public var storedPaintRequirements: [ProjectPaint]? = []
        /// `storedPaintRequirements`, never nil. Read and write this, not the stored list.
        public var paintRequirements: [ProjectPaint] {
            get { storedPaintRequirements ?? [] }
            set { storedPaintRequirements = newValue }
        }

        /// Nullify: deleting the project keeps them in the catalogue (#119).
        @Relationship(deleteRule: .nullify, originalName: "aftermarketItems", inverse: \AftermarketItem.project)
        public var storedAftermarketItems: [AftermarketItem]? = []
        /// `storedAftermarketItems`, never nil. Read and write this, not the stored list.
        public var aftermarketItems: [AftermarketItem] {
            get { storedAftermarketItems ?? [] }
            set { storedAftermarketItems = newValue }
        }

        @Relationship(deleteRule: .cascade, originalName: "buildPhotos", inverse: \BuildPhoto.project)
        public var storedBuildPhotos: [BuildPhoto]? = []
        /// `storedBuildPhotos`, never nil. Read and write this, not the stored list.
        public var buildPhotos: [BuildPhoto] {
            get { storedBuildPhotos ?? [] }
            set { storedBuildPhotos = newValue }
        }
        /// The build photo shown in the project's header, usually the
        /// completed model. Nil, or the ID of a deleted photo, shows none.
        public var projectPhotoID: UUID?

        /// The project's competition entry sheet, if one has been started.
        @Relationship(deleteRule: .cascade, inverse: \EntrySheet.project)
        public var entrySheet: EntrySheet?

        /// The project's checklist (#120), in any order: see `sortedChecklist`.
        @Relationship(deleteRule: .cascade, inverse: \ChecklistItem.project)
        public var storedChecklistItems: [ChecklistItem]? = []
        /// `storedChecklistItems`, never nil. Read and write this, not the stored list.
        public var checklistItems: [ChecklistItem] {
            get { storedChecklistItems ?? [] }
            set { storedChecklistItems = newValue }
        }

        /// Shown in the sidebar's Favourites section. Personal: never written
        /// to a project file.
        public var isFavorite: Bool = false

        /// How the References tab is sorted: a `ReferenceSort` raw value.
        /// Nil means Date Added (#116).
        public var referenceSortRaw: String?
        /// Nil means the sort's own direction: Name A to Z, Date Added newest first.
        public var referenceSortAscending: Bool?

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

        public var id: UUID = UUID()
        public var createdAt: Date = Date.now
        public var updatedAt: Date = Date.now

        /// Required by the domain; optional only because SwiftData to-one
        /// relationships must be.
        public var project: Project?
        public var kindRaw: String = ""

        public var title: String?
        public var note: String?
        /// The captured text, for text snippets only.
        public var text: String?

        /// The page the item came from. Required for webpage and video links.
        public var sourcePageURL: URL?
        /// The direct image/PDF URL, when known.
        public var originalResourceURL: URL?
        public var capturedAt: Date = Date.now
        /// Its place in the project's custom order (#116). Nil comes after
        /// every placed reference, oldest added first.
        public var sortIndex: Int?

        /// The stored original, for images, PDFs and Markdown files.
        @Relationship(deleteRule: .nullify, inverse: \ManagedAsset.storedReferences)
        public var asset: ManagedAsset?

        @Relationship(deleteRule: .cascade, originalName: "tagLinks", inverse: \ReferenceTag.reference)
        public var storedTagLinks: [ReferenceTag]? = []
        /// `storedTagLinks`, never nil. Read and write this, not the stored list.
        public var tagLinks: [ReferenceTag] {
            get { storedTagLinks ?? [] }
            set { storedTagLinks = newValue }
        }

        @Relationship(deleteRule: .cascade, originalName: "videoMoments", inverse: \VideoMoment.reference)
        public var storedVideoMoments: [VideoMoment]? = []
        /// `storedVideoMoments`, never nil. Read and write this, not the stored list.
        public var videoMoments: [VideoMoment] {
            get { storedVideoMoments ?? [] }
            set { storedVideoMoments = newValue }
        }

        /// Notes, highlights and arrows drawn on a PDF, or notes on an image.
        /// Empty for other kinds.
        @Relationship(deleteRule: .cascade, originalName: "markups", inverse: \Markup.reference)
        public var storedMarkups: [Markup]? = []
        /// `storedMarkups`, never nil. Read and write this, not the stored list.
        public var markups: [Markup] {
            get { storedMarkups ?? [] }
            set { storedMarkups = newValue }
        }

        /// Entry sheet places showing this image; they go when it does.
        @Relationship(deleteRule: .cascade, originalName: "entrySheetItems", inverse: \EntrySheetItem.reference)
        public var storedEntrySheetItems: [EntrySheetItem]? = []
        /// `storedEntrySheetItems`, never nil. Read and write this, not the stored list.
        public var entrySheetItems: [EntrySheetItem] {
            get { storedEntrySheetItems ?? [] }
            set { storedEntrySheetItems = newValue }
        }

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
        public var id: UUID = UUID()
        public var createdAt: Date = Date.now
        public var updatedAt: Date = Date.now

        /// Relative to the asset library root. Never an absolute path.
        public var originalRelativePath: String = ""
        public var originalFilename: String?
        public var mimeType: String = ""
        public var byteCount: Int64 = 0
        public var sha256: String = ""
        /// The file's bytes, only while the library syncs with iCloud (#112);
        /// nil otherwise, when `originalRelativePath` is the only copy. Large
        /// values are kept beside the store and sync as CloudKit assets.
        @Attribute(.externalStorage) public var data: Data?
        public var pixelWidth: Int?
        public var pixelHeight: Int?

        @Relationship(originalName: "references")
        public var storedReferences: [Reference]? = []
        /// `storedReferences`, never nil. Read and write this, not the stored list.
        public var references: [Reference] {
            get { storedReferences ?? [] }
            set { storedReferences = newValue }
        }
        /// Aftermarket items using this file as their picture.
        @Relationship(originalName: "aftermarketItems")
        public var storedAftermarketItems: [AftermarketItem]? = []
        /// `storedAftermarketItems`, never nil. Read and write this, not the stored list.
        public var aftermarketItems: [AftermarketItem] {
            get { storedAftermarketItems ?? [] }
            set { storedAftermarketItems = newValue }
        }
        @Relationship(originalName: "buildPhotos")
        public var storedBuildPhotos: [BuildPhoto]? = []
        /// `storedBuildPhotos`, never nil. Read and write this, not the stored list.
        public var buildPhotos: [BuildPhoto] {
            get { storedBuildPhotos ?? [] }
            set { storedBuildPhotos = newValue }
        }
        /// Kits using this file as their box art. Copies of a kit share one file.
        @Relationship(originalName: "kits")
        public var storedKits: [Kit]? = []
        /// `storedKits`, never nil. Read and write this, not the stored list.
        public var kits: [Kit] {
            get { storedKits ?? [] }
            set { storedKits = newValue }
        }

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
        public var id: UUID = UUID()
        public var createdAt: Date = Date.now
        public var updatedAt: Date = Date.now

        /// As the user first typed it, e.g. "Wheel Well".
        public var name: String = ""
        /// Lowercased, single-spaced form used for duplicate checks.
        public var normalizedName: String = ""
        /// A `TagColor` raw value such as "blue", or nil for the default tint.
        public var colorName: String?

        @Relationship(deleteRule: .cascade, originalName: "referenceLinks", inverse: \ReferenceTag.tag)
        public var storedReferenceLinks: [ReferenceTag]? = []
        /// `storedReferenceLinks`, never nil. Read and write this, not the stored list.
        public var referenceLinks: [ReferenceTag] {
            get { storedReferenceLinks ?? [] }
            set { storedReferenceLinks = newValue }
        }

        @Relationship(deleteRule: .cascade, originalName: "buildPhotoLinks", inverse: \BuildPhotoTag.tag)
        public var storedBuildPhotoLinks: [BuildPhotoTag]? = []
        /// `storedBuildPhotoLinks`, never nil. Read and write this, not the stored list.
        public var buildPhotoLinks: [BuildPhotoTag] {
            get { storedBuildPhotoLinks ?? [] }
            set { storedBuildPhotoLinks = newValue }
        }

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
        public var id: UUID = UUID()
        public var createdAt: Date = Date.now
        public var updatedAt: Date = Date.now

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
        public var id: UUID = UUID()
        public var createdAt: Date = Date.now
        public var updatedAt: Date = Date.now

        public var reference: Reference?
        public var offsetSeconds: Double = 0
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

        public var id: UUID = UUID()
        public var createdAt: Date = Date.now
        public var updatedAt: Date = Date.now

        public var brand: String = ""
        public var range: String = ""
        public var code: String = ""
        public var name: String = ""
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
        public var identityKey: String = ""

        /// Present when the user owns this paint.
        @Relationship(deleteRule: .cascade, inverse: \OwnedPaint.paint)
        public var ownership: OwnedPaint?

        /// Projects that use this paint. While any exist, PaintService refuses
        /// to delete the paint.
        @Relationship(deleteRule: .nullify, originalName: "projectSelections", inverse: \ProjectPaint.selectedPaint)
        public var storedProjectSelections: [ProjectPaint]? = []
        /// `storedProjectSelections`, never nil. Read and write this, not the stored list.
        public var projectSelections: [ProjectPaint] {
            get { storedProjectSelections ?? [] }
            set { storedProjectSelections = newValue }
        }

        /// A mix's recipe. Empty for other paints.
        @Relationship(deleteRule: .cascade, originalName: "recipe", inverse: \PaintMixPart.mix)
        public var storedRecipe: [PaintMixPart]? = []
        /// `storedRecipe`, never nil. Read and write this, not the stored list.
        public var recipe: [PaintMixPart] {
            get { storedRecipe ?? [] }
            set { storedRecipe = newValue }
        }

        /// Recipes this paint is in. While any exist, PaintService refuses to
        /// delete the paint.
        @Relationship(deleteRule: .nullify, originalName: "mixParts", inverse: \PaintMixPart.paint)
        public var storedMixParts: [PaintMixPart]? = []
        /// `storedMixParts`, never nil. Read and write this, not the stored list.
        public var mixParts: [PaintMixPart] {
            get { storedMixParts ?? [] }
            set { storedMixParts = newValue }
        }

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
        public var id: UUID = UUID()
        public var createdAt: Date = Date.now
        public var updatedAt: Date = Date.now

        public var mix: Paint?
        public var paint: Paint?
        /// More than zero, e.g. 3 or 1.5.
        public var parts: Double = 1
        /// The line's place in the recipe, from 0.
        public var position: Int = 0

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
        public var id: UUID = UUID()
        public var createdAt: Date = Date.now
        public var updatedAt: Date = Date.now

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
        public var id: UUID = UUID()
        public var createdAt: Date = Date.now
        public var updatedAt: Date = Date.now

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

    /// One physical aftermarket part in the library's catalogue, such as
    /// decals, a resin cockpit or a 3D-printed FOD cover, owned or wanted,
    /// like a Kit. A project can use it. Decals are a type, not a separate
    /// kind of record.
    @Model
    public final class AftermarketItem {
        public var id: UUID = UUID()
        public var createdAt: Date = Date.now
        public var updatedAt: Date = Date.now

        /// The project using this part, or nil when it's unallocated.
        public var project: Project?

        /// e.g. "50th Anniversary 2015". Required.
        public var productName: String = ""
        /// e.g. "Galaxy Models". Empty if unknown.
        public var manufacturer: String = ""
        /// The maker's catalogue number, e.g. "G48-012".
        public var productNumber: String?
        /// What the part is, stored as `AftermarketType.rawValue`.
        public var typeRaw: String = ""
        /// What it's made of, stored as `AftermarketMaterial.rawValue`.
        /// Nil for none, as for decals and masks.
        public var materialRaw: String?
        /// A `KitStatus` raw value: "bnib", "opened", "wip" or "built".
        /// Before schema 13, an `AftermarketStatus` raw value, which
        /// `AftermarketUpgrade` converts.
        public var statusRaw: String = "bnib"
        /// e.g. "1:48".
        public var scale: String?
        /// The kit or subject it fits, e.g. "Tamiya F-16C". Before schema 13,
        /// "Scale or kit", e.g. "1:48, Tamiya F-16C".
        @Attribute(originalName: "scaleCompatibility")
        public var fits: String?
        /// False for a part the user wants but hasn't got yet.
        public var isOwned: Bool = true
        /// 1 to 5 stars, or nil for no rating.
        public var rating: Int?
        public var productURL: URL?
        /// In the library's one currency, which isn't stored.
        public var pricePaid: Decimal?
        public var isForSale: Bool = false
        /// Kept when For Sale is turned off.
        public var salePrice: Decimal?
        public var notes: String?

        /// An optional picture of the part. Not a Reference.
        @Relationship(deleteRule: .nullify, inverse: \ManagedAsset.storedAftermarketItems)
        public var imageAsset: ManagedAsset?

        public init(
            id: UUID = UUID(),
            project: Project? = nil,
            productName: String,
            manufacturer: String = "",
            typeRaw: String,
            materialRaw: String? = nil,
            statusRaw: String = "bnib",
            isOwned: Bool = true,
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
            self.isOwned = isOwned
            self.isForSale = false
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
        public var id: UUID = UUID()
        public var createdAt: Date = Date.now
        public var updatedAt: Date = Date.now

        /// Set for markups on a Reference; nil for notes on a build photo.
        public var reference: Reference?
        /// Set for box notes on a build photo; nil for markups on a Reference.
        public var buildPhoto: BuildPhoto?
        /// Zero-based page index.
        public var pageIndex: Int = 0
        /// A `MarkupKind` raw value: "note", "highlight" or "arrow".
        public var kindRaw: String = "note"
        /// A `MarkupColor` raw value.
        public var colorName: String = ""

        /// The area it covers.
        public var x: Double = 0
        public var y: Double = 0
        public var width: Double = 0
        public var height: Double = 0
        /// Stroke points as x, y pairs: the path of a highlight, or the
        /// start and end of an arrow. Empty for notes.
        public var points: [Double] = []

        public var text: String = ""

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
        public var id: UUID = UUID()
        public var createdAt: Date = Date.now
        public var updatedAt: Date = Date.now

        /// Required by the domain; optional only because SwiftData to-one
        /// relationships must be.
        public var project: Project?
        /// The stored original, kept byte for byte.
        @Relationship(deleteRule: .nullify, inverse: \ManagedAsset.storedBuildPhotos)
        public var asset: ManagedAsset?

        /// Optional. The first line shows under the photo.
        public var notes: String?
        /// From the photo's EXIF date, or when it was added if it has none.
        /// The user can change it.
        public var takenAt: Date = Date.now
        /// A `BuildPhotoStage` raw value: "wip" or "completed".
        public var stageRaw: String = "wip"

        @Relationship(deleteRule: .cascade, originalName: "tagLinks", inverse: \BuildPhotoTag.photo)
        public var storedTagLinks: [BuildPhotoTag]? = []
        /// `storedTagLinks`, never nil. Read and write this, not the stored list.
        public var tagLinks: [BuildPhotoTag] {
            get { storedTagLinks ?? [] }
            set { storedTagLinks = newValue }
        }

        /// Note boxes drawn on the photo, as on reference images.
        @Relationship(deleteRule: .cascade, originalName: "markups", inverse: \Markup.buildPhoto)
        public var storedMarkups: [Markup]? = []
        /// `storedMarkups`, never nil. Read and write this, not the stored list.
        public var markups: [Markup] {
            get { storedMarkups ?? [] }
            set { storedMarkups = newValue }
        }

        /// Entry sheet places showing this photo; they go when it does.
        @Relationship(deleteRule: .cascade, originalName: "entrySheetItems", inverse: \EntrySheetItem.buildPhoto)
        public var storedEntrySheetItems: [EntrySheetItem]? = []
        /// `storedEntrySheetItems`, never nil. Read and write this, not the stored list.
        public var entrySheetItems: [EntrySheetItem] {
            get { storedEntrySheetItems ?? [] }
            set { storedEntrySheetItems = newValue }
        }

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
        public var id: UUID = UUID()
        public var createdAt: Date = Date.now
        public var updatedAt: Date = Date.now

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
        public var id: UUID = UUID()
        public var createdAt: Date = Date.now
        public var updatedAt: Date = Date.now

        /// e.g. "Italeri". Required.
        public var brand: String = ""
        /// The product's name as on the box, e.g. "Super Cobra". Required.
        public var name: String = ""
        /// e.g. "1:72".
        public var scale: String?
        /// The maker's number, kept as text: "07109" keeps its zero.
        public var number: String?

        /// False for a kit the user wants but hasn't got yet.
        public var isOwned: Bool = true
        /// A `KitStatus` raw value: "bnib", "opened", "wip" or "built".
        public var statusRaw: String = "bnib"
        /// 1 to 5 stars, or nil for no rating.
        public var rating: Int?

        /// Scalemates, a shop or the maker.
        public var link: URL?
        /// In the library's one currency, which isn't stored.
        public var pricePaid: Decimal?
        public var isForSale: Bool = false
        /// Kept when For Sale is turned off.
        public var salePrice: Decimal?
        public var notes: String?

        /// Box art. Not a Reference.
        @Relationship(deleteRule: .nullify, inverse: \ManagedAsset.storedKits)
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
        public var id: UUID = UUID()
        public var createdAt: Date = Date.now
        public var updatedAt: Date = Date.now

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

        @Relationship(deleteRule: .cascade, originalName: "items", inverse: \EntrySheetItem.sheet)
        public var storedItems: [EntrySheetItem]? = []
        /// `storedItems`, never nil. Read and write this, not the stored list.
        public var items: [EntrySheetItem] {
            get { storedItems ?? [] }
            set { storedItems = newValue }
        }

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
        public var id: UUID = UUID()
        public var createdAt: Date = Date.now
        public var updatedAt: Date = Date.now

        public var sheet: EntrySheet?
        /// Set for a build photo; nil for a reference.
        public var buildPhoto: BuildPhoto?
        /// Set for a reference image; nil for a build photo.
        public var reference: Reference?
        /// Order within its section, from 0.
        public var position: Int = 0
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

    /// One line of a project's checklist (#120): something to check or do,
    /// ticked off when done.
    @Model
    public final class ChecklistItem {
        public var id: UUID = UUID()
        public var createdAt: Date = Date.now
        public var updatedAt: Date = Date.now

        /// Required by the domain; optional only because SwiftData to-one
        /// relationships must be.
        public var project: Project?
        public var text: String = ""
        public var isDone: Bool = false
        /// Its place in the list, from 0.
        public var sortIndex: Int = 0

        public init(id: UUID = UUID(), project: Project, text: String, isDone: Bool = false, sortIndex: Int,
                    createdAt: Date = .now) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.project = project
            self.text = text
            self.isDone = isDone
            self.sortIndex = sortIndex
        }
    }
}
