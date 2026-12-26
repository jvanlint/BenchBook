import BenchBookCore
import BenchBookModel
import CryptoKit
import Foundation
import OSLog
import SwiftData

/// Exports one project as a .benchbookproject file: manifest.json,
/// library.json (format 2 records) and the project's files.
public struct ProjectExporter {
    /// The records and the files to put beside them, gathered on the main actor.
    public struct Package: Sendable {
        public var manifest: ProjectFileManifest
        public var records: LibraryRecords
        /// Paths in the file, e.g. "Library/Originals/<id>.jpg", and where to read them.
        public var files: [(path: String, source: URL)]

        public init(manifest: ProjectFileManifest, records: LibraryRecords, files: [(path: String, source: URL)]) {
            self.manifest = manifest
            self.records = records
            self.files = files
        }
    }

    public let library: AssetLibrary

    public init(library: AssetLibrary) {
        self.library = library
    }

    /// Kit prices and paint ownership are left out unless `includePersonalDetails`.
    public func package(_ project: Project, includePersonalDetails: Bool, appVersion: String, schemaVersion: String) throws -> Package {
        try LoggedOperation.run("Gather project for export", .transfer, details: { "\($0.files.count) files besides the records, \($0.manifest.logDescription)" }) {
            try gather(project, includePersonalDetails: includePersonalDetails, appVersion: appVersion, schemaVersion: schemaVersion)
        }
    }

    private func gather(_ project: Project, includePersonalDetails: Bool, appVersion: String, schemaVersion: String) throws -> Package {
        let run = ExportRun(project: project, library: library, includePersonalDetails: includePersonalDetails,
                            schemaVersion: schemaVersion)
        run.addProject()
        run.addReferences()
        run.addBuildPhotos()
        run.addPaints()
        run.addAftermarketItems()
        run.addKits()
        run.addEntrySheet()
        run.addChecklist()
        run.addTags()
        try run.addFiles()
        return Package(manifest: run.manifest(appVersion: appVersion), records: run.records, files: run.files)
    }

    /// Writes the file. Off the main actor: it reads every file twice.
    public nonisolated static func write(_ package: Package, to destination: URL) throws {
        try LoggedOperation.run("Write project file", .transfer, details: { _ in "\(package.files.count + 1) files" }) {
            try writeFile(package, to: destination)
        }
    }

    private nonisolated static func writeFile(_ package: Package, to destination: URL) throws {
        let json = try LibraryRecords.encoder().encode(package.records)
        var manifest = package.manifest
        manifest.files = [BackupManifest.File(path: "library.json", size: Int64(json.count), sha256: sha256(json))]
        for file in package.files {
            manifest.files.append(BackupManifest.File(
                path: file.path, size: try LibraryBackup.fileSize(file.source), sha256: try LibraryBackup.sha256(of: file.source)
            ))
        }
        let manifestJSON = try LibraryRecords.encoder().encode(manifest)
        do {
            let writer = try ZipArchive.Writer(creating: destination)
            try writer.add("manifest.json", data: manifestJSON)
            try writer.add("library.json", data: json)
            for file in package.files {
                try writer.add(file.path, contentsOf: file.source)
            }
            try writer.finish()
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }

    /// "F-16C Viper.benchbookproject", without characters Windows or the Mac won't take.
    public static func suggestedFilename(for project: Project) -> String {
        let cleaned = project.name.map { "/\\:*?\"<>|".contains($0) || $0.isNewline ? "-" : $0 }
        let name = String(cleaned).trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        return name.isEmpty ? String(localized: "Project", bundle: #bundle) : name
    }

    /// Oldest first, then by id, so the same project always writes the same file.
    fileprivate static func inOrder<T: PersistentModel>(_ lhs: T, _ rhs: T) -> Bool where T: Identifiable, T.ID == UUID {
        // To the millisecond, as the file stores dates.
        func time(_ value: T) -> Int64 {
            Int64((((value as? any Dated)?.createdAt ?? .distantPast).timeIntervalSince1970 * 1000).rounded())
        }
        let a = time(lhs), b = time(rhs)
        return a != b ? a < b : lhs.id.uuidString < rhs.id.uuidString
    }

    fileprivate static func record(_ markup: Markup, referenceID: UUID?, buildPhotoID: UUID?) -> MarkupRecord {
        MarkupRecord(
            id: markup.id, createdAt: markup.createdAt, updatedAt: markup.updatedAt, referenceId: referenceID,
            buildPhotoId: buildPhotoID, pageIndex: markup.pageIndex, kind: markup.kindRaw, color: markup.colorName,
            x: markup.x, y: markup.y, width: markup.width, height: markup.height, points: markup.points, text: markup.text
        )
    }

    private nonisolated static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

/// One export, a step at a time: the records gathered so far, and the tags
/// and files they use.
private final class ExportRun {
    let project: Project
    let library: AssetLibrary
    let includePersonalDetails: Bool
    private(set) var records: LibraryRecords
    /// Paths in the file and where to read them.
    private(set) var files: [(path: String, source: URL)] = []
    /// Files the records use, written once each.
    private var assets: [UUID: ManagedAsset] = [:]
    /// Tags the records use.
    private var tags: [UUID: Tag] = [:]

    init(project: Project, library: AssetLibrary, includePersonalDetails: Bool, schemaVersion: String) {
        self.project = project
        self.library = library
        self.includePersonalDetails = includePersonalDetails
        records = LibraryRecords(schemaVersion: schemaVersion)
    }

    func addProject() {
        records.projects = [ProjectRecord(
            id: project.id, createdAt: project.createdAt, updatedAt: project.updatedAt,
            name: project.name, subject: project.subject, markingsScheme: nonEmpty(project.markingsScheme),
            notes: nonEmpty(project.notes), status: nonEmpty(project.statusRaw),
            projectPhotoId: project.projectPhoto?.id,
            referenceSort: project.referenceSortRaw, referenceSortAscending: project.referenceSortAscending
            // `favorite` is left out: it's personal, and a project file is
            // for sharing.
        )]
    }

    /// References with their tags, video moments, markups and posters.
    func addReferences() {
        for reference in project.references.sorted(by: { ProjectExporter.inOrder($0, $1) }) {
            if let asset = reference.asset { assets[asset.id] = asset }
            records.references.append(ReferenceRecord(
                id: reference.id, createdAt: reference.createdAt, updatedAt: reference.updatedAt,
                projectId: project.id, kind: reference.kindRaw, title: nonEmpty(reference.title),
                note: nonEmpty(reference.note), text: nonEmpty(reference.text),
                sourcePageUrl: reference.sourcePageURL?.absoluteString,
                originalResourceUrl: reference.originalResourceURL?.absoluteString,
                capturedAt: reference.capturedAt, assetId: reference.asset?.id,
                videoChannel: nonEmpty(reference.videoChannel), videoChannelUrl: reference.videoChannelURL?.absoluteString,
                videoDurationSeconds: reference.videoDurationSeconds, videoPublishedAt: reference.videoPublishedAt,
                videoDescription: nonEmpty(reference.videoDescription), videoInfoFetchedAt: reference.videoInfoFetchedAt,
                linkSiteName: nonEmpty(reference.linkSiteName), linkDescription: nonEmpty(reference.linkDescription),
                linkPreviewFetchedAt: reference.linkPreviewFetchedAt, sortIndex: reference.sortIndex
            ))
            for link in reference.tagLinks.sorted(by: { ProjectExporter.inOrder($0, $1) }) {
                guard let tag = link.tag else { continue }
                tags[tag.id] = tag
                records.referenceTags.append(ReferenceTagRecord(
                    id: link.id, createdAt: link.createdAt, updatedAt: link.updatedAt, referenceId: reference.id, tagId: tag.id
                ))
            }
            for moment in reference.videoMoments.sorted(by: { ProjectExporter.inOrder($0, $1) }) {
                records.videoMoments.append(VideoMomentRecord(
                    id: moment.id, createdAt: moment.createdAt, updatedAt: moment.updatedAt, referenceId: reference.id,
                    offsetSeconds: moment.offsetSeconds, title: nonEmpty(moment.title), note: nonEmpty(moment.note)
                ))
            }
            records.markups += reference.markups.sorted(by: { ProjectExporter.inOrder($0, $1) }).map { ProjectExporter.record($0, referenceID: reference.id, buildPhotoID: nil) }
            let poster = library.posterURL(referenceID: reference.id)
            if FileManager.default.fileExists(atPath: poster.path) {
                files.append((path: "Library/Posters/\(reference.id.uuidString).jpg", source: poster))
            }
        }
    }

    /// Build photos with their tags and boxes. One without a file is left out.
    func addBuildPhotos() {
        for photo in project.buildPhotos.sorted(by: { ProjectExporter.inOrder($0, $1) }) {
            guard let asset = photo.asset else { continue }
            assets[asset.id] = asset
            records.buildPhotos.append(BuildPhotoRecord(
                id: photo.id, createdAt: photo.createdAt, updatedAt: photo.updatedAt, projectId: project.id,
                assetId: asset.id, notes: nonEmpty(photo.notes), takenAt: photo.takenAt, stage: photo.stageRaw
            ))
            for link in photo.tagLinks.sorted(by: { ProjectExporter.inOrder($0, $1) }) {
                guard let tag = link.tag else { continue }
                tags[tag.id] = tag
                records.buildPhotoTags.append(BuildPhotoTagRecord(
                    id: link.id, createdAt: link.createdAt, updatedAt: link.updatedAt, buildPhotoId: photo.id, tagId: tag.id
                ))
            }
            records.markups += photo.markups.sorted(by: { ProjectExporter.inOrder($0, $1) }).map { ProjectExporter.record($0, referenceID: nil, buildPhotoID: photo.id) }
        }
    }

    /// The paint list: the paints chosen, and for mixes the paints in their
    /// recipes. Ownership only with personal details.
    func addPaints() {
        var paints: [UUID: Paint] = [:]
        for row in project.paintRequirements.sorted(by: { ProjectExporter.inOrder($0, $1) }) {
            if let paint = row.selectedPaint {
                paints[paint.id] = paint
                for part in paint.recipe { if let ingredient = part.paint { paints[ingredient.id] = ingredient } }
            }
            records.projectPaints.append(ProjectPaintRecord(
                id: row.id, createdAt: row.createdAt, updatedAt: row.updatedAt, projectId: project.id,
                paintId: row.selectedPaint?.id, standardSystem: row.standardSystemRaw,
                standard: row.standardSystemRaw.isEmpty ? nil : nonEmpty(row.standard),
                usedFor: nonEmpty(row.usedFor), notes: nonEmpty(row.notes)
            ))
        }
        for paint in paints.values.sorted(by: { $0.identityKey < $1.identityKey }) {
            records.paints.append(PaintRecord(
                id: paint.id, createdAt: paint.createdAt, updatedAt: paint.updatedAt, brand: paint.brand,
                range: paint.range, code: paint.code, name: paint.name, notes: nonEmpty(paint.notes),
                swatchHex: paint.swatchHex, standardSystem: paint.standardSystemRaw, standardCode: paint.standardCode,
                match: paint.matchRaw, type: paint.typeRaw, isMix: paint.isMix, identityKey: paint.identityKey
            ))
            if includePersonalDetails, let owned = paint.ownership, !paint.isMix {
                records.ownedPaints.append(OwnedPaintRecord(
                    id: owned.id, createdAt: owned.createdAt, updatedAt: owned.updatedAt, paintId: paint.id
                ))
            }
            for part in paint.recipe.sorted(by: { ($0.position, $0.id.uuidString) < ($1.position, $1.id.uuidString) }) {
                guard let ingredient = part.paint else { continue }
                records.paintMixParts.append(PaintMixPartRecord(
                    id: part.id, createdAt: part.createdAt, updatedAt: part.updatedAt, mixId: paint.id,
                    paintId: ingredient.id, parts: part.parts, position: part.position
                ))
            }
        }
    }

    /// Prices only with personal details, as for kits.
    func addAftermarketItems() {
        for item in project.aftermarketItems.sorted(by: { ProjectExporter.inOrder($0, $1) }) {
            if let asset = item.imageAsset { assets[asset.id] = asset }
            records.aftermarketItems.append(AftermarketItemRecord(
                id: item.id, createdAt: item.createdAt, updatedAt: item.updatedAt, projectId: project.id,
                productName: item.productName, manufacturer: item.manufacturer, productNumber: nonEmpty(item.productNumber),
                type: item.typeRaw, material: item.materialRaw, status: item.statusRaw,
                scale: nonEmpty(item.scale), fits: nonEmpty(item.fits), owned: item.isOwned, rating: item.rating,
                productUrl: item.productURL?.absoluteString,
                pricePaid: includePersonalDetails ? LibraryRecords.decimalText(item.pricePaid) : nil,
                forSale: includePersonalDetails && item.isForSale,
                salePrice: includePersonalDetails ? LibraryRecords.decimalText(item.salePrice) : nil,
                notes: nonEmpty(item.notes), imageAssetId: item.imageAsset?.id
            ))
        }
    }

    /// Prices only with personal details.
    func addKits() {
        for kit in project.kits.sorted(by: { ProjectExporter.inOrder($0, $1) }) {
            if let asset = kit.picture { assets[asset.id] = asset }
            records.kits.append(KitRecord(
                id: kit.id, createdAt: kit.createdAt, updatedAt: kit.updatedAt, brand: kit.brand, name: kit.name,
                scale: nonEmpty(kit.scale), number: nonEmpty(kit.number), owned: kit.isOwned, status: kit.statusRaw,
                rating: kit.rating, link: kit.link?.absoluteString,
                pricePaid: includePersonalDetails ? LibraryRecords.decimalText(kit.pricePaid) : nil,
                forSale: includePersonalDetails && kit.isForSale,
                salePrice: includePersonalDetails ? LibraryRecords.decimalText(kit.salePrice) : nil,
                notes: nonEmpty(kit.notes), pictureAssetId: kit.picture?.id, projectId: project.id
            ))
        }
    }

    /// The entrant's name only with personal details.
    /// The checklist, in its order (#120).
    func addChecklist() {
        records.checklistItems = project.sortedChecklist.map { item in
            ChecklistItemRecord(id: item.id, createdAt: item.createdAt, updatedAt: item.updatedAt, projectId: project.id,
                                text: item.text, done: item.isDone, sortIndex: item.sortIndex)
        }
    }

    func addEntrySheet() {
        if let sheet = project.entrySheet {
            let photos = Set(records.buildPhotos.map(\.id))
            let references = Set(records.references.map(\.id))
            records.entrySheets = [EntrySheetRecord(
                id: sheet.id, createdAt: sheet.createdAt, updatedAt: sheet.updatedAt, projectId: project.id,
                modelName: nonEmpty(sheet.modelName), entryClass: sheet.entryClassRaw, category: nonEmpty(sheet.category),
                entryNumber: nonEmpty(sheet.entryNumber),
                entrantName: includePersonalDetails ? nonEmpty(sheet.entrantName) : nil,
                history: nonEmpty(sheet.history), workDone: sheet.workDone, builtOutOfBox: sheet.isBuiltOutOfBox,
                finishNotes: nonEmpty(sheet.finishNotes), showsProjectPhoto: sheet.showsProjectPhoto,
                mentionsInstructions: sheet.mentionsInstructions
            )]
            for item in sheet.items.sorted(by: { ProjectExporter.inOrder($0, $1) }) {
                // Only what's in the file: a photo or image of this project.
                guard item.buildPhoto.map({ photos.contains($0.id) }) ?? item.reference.map({ references.contains($0.id) }) ?? false
                else { continue }
                records.entrySheetItems.append(EntrySheetItemRecord(
                    id: item.id, createdAt: item.createdAt, updatedAt: item.updatedAt, entrySheetId: sheet.id,
                    buildPhotoId: item.buildPhoto?.id, referenceId: item.buildPhoto == nil ? item.reference?.id : nil,
                    position: item.position, caption: nonEmpty(item.caption)
                ))
            }
        }
    }

    func addTags() {
        records.tags = tags.values.sorted { $0.normalizedName < $1.normalizedName }.map { tag in
            TagRecord(id: tag.id, createdAt: tag.createdAt, updatedAt: tag.updatedAt, name: tag.name,
                      normalizedName: tag.normalizedName, color: tag.colorName)
        }
    }

    /// The files the records use. Throws if one is missing from the library.
    func addFiles() throws {
        for asset in assets.values.sorted(by: { $0.originalRelativePath < $1.originalRelativePath }) {
            guard asset.originalRelativePath.hasPrefix("Originals/"),
                  ZipArchive.isSafeName(asset.originalRelativePath)
            else { throw ProjectFileError.missingFile(asset.originalFilename ?? asset.originalRelativePath) }
            let source = library.ensureOriginal(for: asset)
            guard FileManager.default.fileExists(atPath: source.path)
            else { throw ProjectFileError.missingFile(asset.originalFilename ?? asset.originalRelativePath) }
            records.assets.append(AssetRecord(
                id: asset.id, createdAt: asset.createdAt, updatedAt: asset.updatedAt,
                originalRelativePath: asset.originalRelativePath, originalFilename: nonEmpty(asset.originalFilename),
                mimeType: asset.mimeType, byteCount: asset.byteCount, sha256: asset.sha256,
                pixelWidth: asset.pixelWidth, pixelHeight: asset.pixelHeight
            ))
            files.append((path: "Library/\(asset.originalRelativePath)", source: source))
        }
    }

    func manifest(appVersion: String) -> ProjectFileManifest {
        let counts = ProjectFileManifest.Counts(
            references: records.references.count, buildPhotos: records.buildPhotos.count,
            paints: records.paints.count, aftermarketItems: records.aftermarketItems.count, kits: records.kits.count
        )
        return ProjectFileManifest(
            createdAt: .now, appVersion: appVersion, platform: "mac", schemaVersion: records.schemaVersion,
            includesPersonalDetails: includePersonalDetails, counts: counts, files: []
        )
    }
}
