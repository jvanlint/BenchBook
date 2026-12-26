import BenchBookCore
import BenchBookModel
import Foundation
import OSLog
import SwiftData

/// Adds a project file's project to the library, merging with what's there:
/// paints are matched by identity key and tags by name, and neither is
/// changed. Files already in the library (same asset id and checksum) are
/// shared, not copied again.
public struct ProjectImporter {
    public enum Mode: Equatable {
        /// The project isn't in the library.
        case add
        /// Replace the library's project that has the same id.
        case replace
        /// Keep the library's project and add this one beside it, with new ids
        /// and "Copy" after its name.
        case keepBoth
    }

    public struct Summary: Equatable, Sendable {
        public var projectID: UUID
        public var projectName: String
        public var paintsAdded = 0
        public var paintsMatched = 0
        public var tagsAdded = 0
        public var kitsAdded = 0
        /// Kits already in the library that now belong to the imported project.
        public var kitsMatched = 0
        /// Kits already in the library in another project, left there.
        public var kitsInOtherProjects: [String] = []
        /// Aftermarket parts, counted as kits are (#119).
        public var partsAdded = 0
        public var partsMatched = 0
        public var partsInOtherProjects: [String] = []

        public init(projectID: UUID, projectName: String, paintsAdded: Int = 0, paintsMatched: Int = 0, tagsAdded: Int = 0, kitsAdded: Int = 0, kitsMatched: Int = 0, kitsInOtherProjects: [String] = []) {
            self.projectID = projectID
            self.projectName = projectName
            self.paintsAdded = paintsAdded
            self.paintsMatched = paintsMatched
            self.tagsAdded = tagsAdded
            self.kitsAdded = kitsAdded
            self.kitsMatched = kitsMatched
            self.kitsInOtherProjects = kitsInOtherProjects
        }
    }

    public let context: ModelContext
    public let library: AssetLibrary

    public init(context: ModelContext, library: AssetLibrary) {
        self.context = context
        self.library = library
    }

    /// The library's project with the file's project id, if any.
    public func existingProject(for file: ProjectFile) throws -> Project? {
        let id = file.project.id
        return try context.fetch(FetchDescriptor<Project>(predicate: #Predicate { $0.id == id })).first
    }

    public func importProject(_ file: ProjectFile, mode: Mode) throws -> Summary {
        try LoggedOperation.run("Import project", .transfer, details: { summary in
            "\(mode), \(summary.paintsAdded) paints added, \(summary.paintsMatched) matched, " +
                "\(summary.tagsAdded) tags added, \(summary.kitsAdded) kits added, \(summary.kitsMatched) matched, " +
                "\(summary.kitsInOtherProjects.count) in other projects, \(summary.partsAdded) parts added, " +
                "\(summary.partsMatched) matched, \(summary.partsInOtherProjects.count) in other projects"
        }) {
            let run = try ImportRun(importer: self, file: file, mode: mode)
            do {
                return try run.perform()
            } catch {
                context.rollbackKeepingTyping()
                run.removeCopiedFiles()
                throw error
            }
        }
    }

    /// Every id in use, so imported records never reuse one.
    fileprivate func allIDs() throws -> [UUID] {
        func ids<T: PersistentModel & Identifiable>(_ type: T.Type) throws -> [UUID] where T.ID == UUID {
            try context.fetch(FetchDescriptor<T>()).map(\.id)
        }
        return try ids(Project.self) + ids(Reference.self) + ids(ManagedAsset.self) + ids(Tag.self)
            + ids(ReferenceTag.self) + ids(VideoMoment.self) + ids(Markup.self) + ids(Paint.self)
            + ids(OwnedPaint.self) + ids(PaintMixPart.self) + ids(ProjectPaint.self) + ids(AftermarketItem.self)
            + ids(BuildPhoto.self) + ids(BuildPhotoTag.self) + ids(Kit.self) + ids(EntrySheet.self) + ids(EntrySheetItem.self)
    }

    /// The ids of a project's own records, freed when it's replaced.
    fileprivate static func ownedIDs(_ project: Project) -> Set<UUID> {
        var ids: Set<UUID> = [project.id]
        for reference in project.references {
            ids.insert(reference.id)
            ids.formUnion(reference.tagLinks.map(\.id))
            ids.formUnion(reference.videoMoments.map(\.id))
            ids.formUnion(reference.markups.map(\.id))
        }
        for photo in project.buildPhotos {
            ids.insert(photo.id)
            ids.formUnion(photo.tagLinks.map(\.id))
            ids.formUnion(photo.markups.map(\.id))
        }
        ids.formUnion(project.paintRequirements.map(\.id))
        if let sheet = project.entrySheet {
            ids.insert(sheet.id)
            ids.formUnion(sheet.items.map(\.id))
        }
        return ids
    }
}

/// One import, a step at a time. Holds what the steps share: the ids in
/// use, the files copied so far, and the records made so far by their ids
/// in the file.
private final class ImportRun {
    private let context: ModelContext
    private let library: AssetLibrary
    private let file: ProjectFile
    private let records: LibraryRecords
    private let mode: ProjectImporter.Mode
    /// The library's project this replaces, if any.
    private let replaced: Project?

    /// Ids in use. The replaced project's own ids are free to reuse.
    private var taken = Set<UUID>()
    /// Files copied into the library, removed if the import fails.
    private var copied: [URL] = []
    private var summary: ProjectImporter.Summary
    private var project: Project!
    private var assets: [UUID: ManagedAsset] = [:]
    private var tags: [UUID: Tag] = [:]
    private var paints: [UUID: Paint] = [:]
    private var references: [UUID: Reference] = [:]
    private var photos: [UUID: BuildPhoto] = [:]
    /// Whether the replaced project was a favourite, which the new one keeps.
    private var replacedWasFavorite = false
    /// The replaced project's kits, which go to the new project.
    private var kitsToRelink: [UUID: Kit] = [:]
    /// The replaced project's aftermarket parts, which go to the new project.
    private var partsToRelink: [UUID: AftermarketItem] = [:]
    /// The replaced project's files, removed afterwards if nothing uses them.
    private var oldAssets: [ManagedAsset] = []
    private var oldReferenceIDs: [UUID] = []

    init(importer: ProjectImporter, file: ProjectFile, mode: ProjectImporter.Mode) throws {
        context = importer.context
        library = importer.library
        self.file = file
        records = file.records
        self.mode = mode
        replaced = mode == .replace ? try importer.existingProject(for: file) : nil
        summary = ProjectImporter.Summary(projectID: UUID(), projectName: file.records.projects[0].name)
        // Records of the replaced project free their ids; nothing else's do.
        let replacedIDs = replaced.map { ProjectImporter.ownedIDs($0) } ?? []
        for id in try importer.allIDs() where !replacedIDs.contains(id) { taken.insert(id) }
    }

    func perform() throws -> ProjectImporter.Summary {
        removeReplacedProject()
        try importAssets()
        try mergeTags()
        try mergePaints()
        makeProject()
        importReferences()
        importBuildPhotos()
        importMarkups()
        importPaintList()
        try importAftermarketItems()
        try importKits()
        importEntrySheet()
        importChecklist()
        // One save for the whole project. The project keeps the dates it
        // was exported with, so no "last updated" touch.
        try context.save()
        copyPosters()
        removeUnusedOldFiles()
        return summary
    }

    func removeCopiedFiles() {
        for url in copied { try? FileManager.default.removeItem(at: url) }
    }

    // MARK: Ids

    /// The record's own id, unless it's in use or both copies are kept.
    private func newID(_ id: UUID) -> UUID {
        let id = mode == .keepBoth || taken.contains(id) ? UUID() : id
        taken.insert(id)
        return id
    }

    /// The record's own id unless it's in use. For records shared between
    /// projects, such as files, tags and paints, which keep their id when
    /// both copies are kept.
    private func freeID(_ id: UUID) -> UUID {
        let id = taken.contains(id) ? UUID() : id
        taken.insert(id)
        return id
    }

    // MARK: Steps

    private func removeReplacedProject() {
        guard let replaced else { return }
        oldAssets = replaced.references.compactMap(\.asset) + replaced.aftermarketItems.compactMap(\.imageAsset)
            + replaced.buildPhotos.compactMap(\.asset) + replaced.kits.compactMap(\.picture)
        oldReferenceIDs = replaced.references.map(\.id)
        for kit in replaced.kits { kitsToRelink[kit.id] = kit }
        for item in replaced.aftermarketItems { partsToRelink[item.id] = item }
        replacedWasFavorite = replaced.isFavorite
        context.delete(replaced)
    }

    /// Files: shared when the library already has the same one.
    private func importAssets() throws {
        for record in records.assets {
            let assetID = record.id
            if let existing = try context.fetch(FetchDescriptor<ManagedAsset>(predicate: #Predicate { $0.id == assetID })).first,
               existing.sha256 == record.sha256 {
                assets[record.id] = existing
                continue
            }
            let id = freeID(record.id)
            let ext = (record.originalRelativePath as NSString).pathExtension
            let path = AssetLibrary.originalRelativePath(assetID: id, fileExtension: ext)
            try library.copyOriginal(from: file.folder.appending(path: "Library/\(record.originalRelativePath)"), toRelativePath: path)
            copied.append(library.url(forRelativePath: path))
            let asset = ManagedAsset(
                id: id, originalRelativePath: path, originalFilename: record.originalFilename, mimeType: record.mimeType,
                byteCount: record.byteCount, sha256: record.sha256, pixelWidth: record.pixelWidth,
                pixelHeight: record.pixelHeight, createdAt: record.createdAt
            )
            asset.updatedAt = record.updatedAt
            asset.data = library.bytesForStore(atRelativePath: path)
            context.insert(asset)
            assets[record.id] = asset
        }
    }

    /// Tags by name, ignoring case and spacing; new ones keep their colour.
    private func mergeTags() throws {
        for record in records.tags {
            let normalized = TagNames.normalize(record.name)
            if let existing = try context.fetch(FetchDescriptor<Tag>(predicate: #Predicate { $0.normalizedName == normalized })).first {
                tags[record.id] = existing
                continue
            }
            let id = freeID(record.id)
            let tag = Tag(id: id, name: record.name, normalizedName: normalized, createdAt: record.createdAt)
            tag.colorName = record.color
            tag.updatedAt = record.updatedAt
            context.insert(tag)
            tags[record.id] = tag
            summary.tagsAdded += 1
        }
    }

    /// Paints by identity key. A paint already in the catalogue is used as it
    /// is; a new one is added, owned only if the file says so.
    private func mergePaints() throws {
        let owned = Dictionary(records.ownedPaints.map { ($0.paintId, $0) }, uniquingKeysWith: { first, _ in first })
        var added: [UUID: Paint] = [:]
        for record in records.paints {
            let key = record.isMix
                ? PaintIdentity.mixKey(brand: record.brand, name: record.name)
                : PaintIdentity.key(brand: record.brand, range: record.range, code: record.code)
            if let existing = try PaintService(context: context).existingPaint(identityKey: key)
                ?? paints.values.first(where: { $0.identityKey == key }) {
                paints[record.id] = existing
                summary.paintsMatched += 1
                continue
            }
            let id = freeID(record.id)
            let paint = Paint(id: id, brand: record.brand, range: record.range, code: record.code, name: record.name,
                              notes: record.notes, swatchHex: record.swatchHex.flatMap(SwatchColor.normalized),
                              identityKey: key, createdAt: record.createdAt)
            paint.standardSystemRaw = record.standardSystem
            paint.standardCode = record.standardSystem.isEmpty ? "" : record.standardCode
            paint.matchRaw = record.standardSystem.isEmpty ? "" : record.match
            paint.typeRaw = record.type
            paint.isMix = record.isMix
            paint.updatedAt = record.updatedAt
            context.insert(paint)
            if let ownership = owned[record.id], !record.isMix {
                let ownershipID = freeID(ownership.id)
                let owned = OwnedPaint(id: ownershipID, paint: paint, createdAt: ownership.createdAt)
                owned.updatedAt = ownership.updatedAt
                context.insert(owned)
            }
            paints[record.id] = paint
            added[record.id] = paint
            summary.paintsAdded += 1
        }
        // Recipes only for mixes this import added.
        for record in records.paintMixParts.sorted(by: { $0.position < $1.position }) {
            guard let mix = added[record.mixId], let ingredient = paints[record.paintId], !ingredient.isMix,
                  !mix.recipe.contains(where: { $0.paint === ingredient })
            else { continue }
            let id = freeID(record.id)
            context.insert(PaintMixPart(id: id, mix: mix, paint: ingredient, parts: record.parts,
                                        position: record.position, createdAt: record.createdAt))
        }
    }


    private func makeProject() {
        let source = records.projects[0]
        let name = mode == .keepBoth ? String(localized: "\(source.name) Copy", bundle: #bundle) : source.name
        project = Project(id: newID(source.id), name: name, subject: source.subject,
                          markingsScheme: source.markingsScheme, notes: source.notes, createdAt: source.createdAt)
        project.statusRaw = source.status
        // A favourite is personal: a file never makes one, and replacing a
        // project keeps whether it was.
        project.isFavorite = replacedWasFavorite
        project.referenceSortRaw = source.referenceSort
        project.referenceSortAscending = source.referenceSortAscending
        project.updatedAt = source.updatedAt
        context.insert(project)
        summary.projectID = project.id
        summary.projectName = name
    }

    /// References, their tags and their video moments.
    private func importReferences() {
        for record in records.references {
            let reference = Reference(
                id: newID(record.id), project: project, kind: ReferenceKind(rawValue: record.kind) ?? .note,
                title: record.title, note: record.note, text: record.text,
                sourcePageURL: record.sourcePageUrl.flatMap(URL.init(string:)),
                originalResourceURL: record.originalResourceUrl.flatMap(URL.init(string:)),
                capturedAt: record.capturedAt
            )
            reference.kindRaw = record.kind
            reference.createdAt = record.createdAt
            reference.updatedAt = record.updatedAt
            reference.sortIndex = record.sortIndex
            reference.asset = record.assetId.flatMap { assets[$0] }
            reference.videoChannel = record.videoChannel
            reference.videoChannelURL = record.videoChannelUrl.flatMap(URL.init(string:))
            reference.videoDurationSeconds = record.videoDurationSeconds
            reference.videoPublishedAt = record.videoPublishedAt
            reference.videoDescription = record.videoDescription
            reference.videoInfoFetchedAt = record.videoInfoFetchedAt
            reference.linkSiteName = record.linkSiteName
            reference.linkDescription = record.linkDescription
            reference.linkPreviewFetchedAt = record.linkPreviewFetchedAt
            context.insert(reference)
            references[record.id] = reference
        }
        for record in records.referenceTags {
            guard let reference = references[record.referenceId], let tag = tags[record.tagId],
                  !reference.tagLinks.contains(where: { $0.tag === tag })
            else { continue }
            context.insert(ReferenceTag(id: newID(record.id), reference: reference, tag: tag, createdAt: record.createdAt))
        }
        for record in records.videoMoments {
            guard let reference = references[record.referenceId] else { continue }
            let moment = VideoMoment(id: newID(record.id), reference: reference, offsetSeconds: record.offsetSeconds,
                                     title: record.title, note: record.note, createdAt: record.createdAt)
            moment.updatedAt = record.updatedAt
            context.insert(moment)
        }
    }

    /// Build photos, their tags, and which build photo or image reference
    /// is the project's photo. Runs after `importReferences`.
    private func importBuildPhotos() {
        for record in records.buildPhotos {
            let photo = BuildPhoto(id: newID(record.id), project: project, notes: record.notes, takenAt: record.takenAt,
                                   stageRaw: record.stage, createdAt: record.createdAt)
            photo.updatedAt = record.updatedAt
            photo.asset = assets[record.assetId]
            context.insert(photo)
            photos[record.id] = photo
        }
        project.projectPhotoID = records.projects[0].projectPhotoId.flatMap { photos[$0]?.id ?? references[$0]?.id }
        for record in records.buildPhotoTags {
            guard let photo = photos[record.buildPhotoId], let tag = tags[record.tagId],
                  !photo.tagLinks.contains(where: { $0.tag === tag })
            else { continue }
            context.insert(BuildPhotoTag(id: newID(record.id), photo: photo, tag: tag, createdAt: record.createdAt))
        }
    }

    /// Boxes and PDF markups, on references and build photos.
    private func importMarkups() {
        for record in records.markups {
            let markup = Markup(
                id: newID(record.id), reference: record.referenceId.flatMap { references[$0] },
                buildPhoto: record.buildPhotoId.flatMap { photos[$0] }, pageIndex: record.pageIndex,
                kindRaw: record.kind, colorName: record.color, x: record.x, y: record.y, width: record.width,
                height: record.height, points: record.points, text: record.text, createdAt: record.createdAt
            )
            markup.updatedAt = record.updatedAt
            context.insert(markup)
        }
    }

    private func importPaintList() {
        for record in records.projectPaints {
            let row = ProjectPaint(id: newID(record.id), project: project, paint: record.paintId.flatMap { paints[$0] },
                                   standard: record.standard, usedFor: record.usedFor, createdAt: record.createdAt)
            row.standardSystemRaw = record.standardSystem
            row.notes = record.notes
            row.updatedAt = record.updatedAt
            context.insert(row)
        }
    }

    /// A part is one physical thing, like a kit (#119): one already in the
    /// library isn't copied, and one in another project stays there.
    private func importAftermarketItems() throws {
        for record in records.aftermarketItems {
            let partID = record.id
            if let existing = try partsToRelink[partID]
                ?? context.fetch(FetchDescriptor<AftermarketItem>(predicate: #Predicate { $0.id == partID })).first {
                if let other = existing.project, other !== replaced {
                    summary.partsInOtherProjects.append(existing.displayName)
                } else {
                    existing.project = project
                    summary.partsMatched += 1
                }
                continue
            }
            // Files from before schema 7 can name a material as the type.
            let kind = AftermarketType.normalised(type: record.type, material: record.material)
            let item = AftermarketItem(id: newID(record.id), project: project, productName: record.productName,
                                       manufacturer: record.manufacturer, typeRaw: kind.type,
                                       materialRaw: kind.material, statusRaw: record.status,
                                       isOwned: record.owned ?? true, createdAt: record.createdAt)
            item.productNumber = record.productNumber
            item.scale = record.scale
            item.fits = record.fits ?? record.scaleCompatibility
            item.rating = record.rating.flatMap { (1...5).contains($0) ? $0 : nil }
            item.productURL = record.productUrl.flatMap(URL.init(string:))
            item.pricePaid = LibraryRecords.decimal(record.pricePaid)
            item.isForSale = record.forSale ?? false
            item.salePrice = LibraryRecords.decimal(record.salePrice)
            item.notes = record.notes
            item.imageAsset = record.imageAssetId.flatMap { assets[$0] }
            item.updatedAt = record.updatedAt
            context.insert(item)
            // A file from before the catalogue: its old status and "Scale
            // or kit" are converted, as in an upgraded library.
            AftermarketUpgrade.convert(item)
            summary.partsAdded += 1
        }
    }

    /// A kit is one physical box: it isn't copied, and a kit building
    /// another project stays there.
    private func importKits() throws {
        for record in records.kits {
            let kitID = record.id
            if let existing = try kitsToRelink[kitID]
                ?? context.fetch(FetchDescriptor<Kit>(predicate: #Predicate { $0.id == kitID })).first {
                // A kit is one physical box: it isn't copied, and a kit
                // building another project stays there.
                if let other = existing.project, other !== replaced {
                    summary.kitsInOtherProjects.append(existing.displayName)
                } else {
                    existing.project = project
                    summary.kitsMatched += 1
                }
                continue
            }
            let kit = Kit(id: newID(record.id), brand: record.brand, name: record.name, scale: record.scale,
                          number: record.number, isOwned: record.owned, statusRaw: record.status,
                          createdAt: record.createdAt)
            kit.rating = record.rating.flatMap { (1...5).contains($0) ? $0 : nil }
            kit.link = record.link.flatMap(URL.init(string:))
            kit.pricePaid = LibraryRecords.decimal(record.pricePaid)
            kit.isForSale = record.forSale
            kit.salePrice = LibraryRecords.decimal(record.salePrice)
            kit.notes = record.notes
            kit.picture = record.pictureAssetId.flatMap { assets[$0] }
            kit.project = project
            kit.updatedAt = record.updatedAt
            context.insert(kit)
            summary.kitsAdded += 1
        }
    }

    private func importEntrySheet() {
        if let record = records.entrySheets.first {
            let sheet = EntrySheet(id: newID(record.id), project: project, createdAt: record.createdAt)
            sheet.modelName = record.modelName
            sheet.entryClassRaw = record.entryClass
            sheet.category = record.category
            sheet.entryNumber = record.entryNumber
            sheet.entrantName = record.entrantName
            sheet.history = record.history
            sheet.workDone = record.workDone
            sheet.isBuiltOutOfBox = record.builtOutOfBox
            sheet.finishNotes = record.finishNotes
            sheet.showsProjectPhoto = record.showsProjectPhoto
            sheet.mentionsInstructions = record.mentionsInstructions
            sheet.updatedAt = record.updatedAt
            context.insert(sheet)
            project.entrySheet = sheet
            for item in records.entrySheetItems where item.entrySheetId == record.id {
                let photo = item.buildPhotoId.flatMap { photos[$0] }
                let reference = item.referenceId.flatMap { references[$0] }
                guard photo != nil || reference != nil else { continue }
                let added = EntrySheetItem(id: newID(item.id), sheet: sheet, buildPhoto: photo,
                                           reference: photo == nil ? reference : nil, position: item.position,
                                           caption: item.caption, createdAt: item.createdAt)
                added.updatedAt = item.updatedAt
                context.insert(added)
            }
        }
    }

    /// The checklist (#120). Blank items are skipped.
    private func importChecklist() {
        for record in records.checklistItems {
            guard let text = ChecklistService.cleaned(record.text) else { continue }
            let item = ChecklistItem(id: newID(record.id), project: project, text: text, isDone: record.done,
                                     sortIndex: record.sortIndex, createdAt: record.createdAt)
            item.updatedAt = record.updatedAt
            context.insert(item)
        }
    }

    /// Video posters and page previews, after the save.
    private func copyPosters() {
        for id in oldReferenceIDs {
            try? FileManager.default.removeItem(at: library.posterURL(referenceID: id))
        }
        for (oldID, reference) in references {
            let poster = file.folder.appending(path: "Library/Posters/\(oldID.uuidString).jpg")
            guard FileManager.default.fileExists(atPath: poster.path) else { continue }
            try? FileManager.default.createDirectory(at: library.postersURL, withIntermediateDirectories: true)
            let destination = library.posterURL(referenceID: reference.id)
            try? FileManager.default.removeItem(at: destination)
            try? FileManager.default.copyItem(at: poster, to: destination)
        }
    }

    /// The replaced project's files that nothing uses now.
    private func removeUnusedOldFiles() {
        let cleanup = AssetCleanup(context: context, library: library)
        for asset in Dictionary(oldAssets.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }).values {
            try? cleanup.removeIfUnused(asset)
        }
    }
}
