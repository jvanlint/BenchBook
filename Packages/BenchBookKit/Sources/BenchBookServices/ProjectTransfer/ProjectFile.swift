import BenchBookCore
import Foundation
import OSLog
import SwiftData

/// A project file unpacked and checked, ready to import.
public nonisolated struct ProjectFile: Sendable {
    /// The unpacked file. Removed with `discard()`.
    public let folder: URL
    public let manifest: ProjectFileManifest
    public let records: LibraryRecords

    public init(folder: URL, manifest: ProjectFileManifest, records: LibraryRecords) {
        self.folder = folder
        self.manifest = manifest
        self.records = records
    }
    public var project: ProjectRecord { records.projects[0] }

    /// Unpacks `url` into a new folder inside `staging` and checks it: every
    /// file is listed in the manifest with the right size and checksum, and
    /// every id the records use is in the file. Nothing in the library changes.
    public static func open(_ url: URL, staging: URL) throws -> ProjectFile {
        try LoggedOperation.run("Open project file", .transfer, details: { "\($0.manifest.files.count) files, \($0.manifest.logDescription)" }) {
            try unpack(url, staging: staging)
        }
    }

    private static func unpack(_ url: URL, staging: URL) throws -> ProjectFile {
        guard ZipArchive.looksLikeZip(url) else { throw ProjectFileError.notAProjectFile }
        let folder = staging.appending(path: "Import-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            let reader: ZipArchive.Reader
            do {
                reader = try ZipArchive.Reader(url)
                try reader.extractAll(to: folder)
            } catch let error as ZipArchive.ZipError {
                if case .damaged(let name) = error { throw ProjectFileError.damaged(name) }
                throw ProjectFileError.notAProjectFile
            }
            let decoder = LibraryRecords.decoder()
            struct Header: Decodable { var format: Int; var kind: String? }
            guard let manifestData = try? Data(contentsOf: folder.appending(path: LibraryBackup.manifestName)),
                  let header = try? decoder.decode(Header.self, from: manifestData)
            else { throw ProjectFileError.notAProjectFile }
            guard header.format <= 2 else { throw ProjectFileError.newerFormat }
            guard header.format == 2, header.kind == ProjectFileManifest.kind,
                  let manifest = try? decoder.decode(ProjectFileManifest.self, from: manifestData)
            else { throw ProjectFileError.notAProjectFile }

            // Exactly the files the manifest lists, each as it was exported.
            let listed = Set(manifest.files.map(\.path))
            let present = Set(reader.entries.filter { !$0.isDirectory }.map(\.name)).subtracting([LibraryBackup.manifestName])
            guard listed == present, listed.count == manifest.files.count, listed.contains("library.json") else {
                throw ProjectFileError.notAProjectFile
            }
            for file in manifest.files {
                let local = folder.appending(path: file.path)
                guard try LibraryBackup.fileSize(local) == file.size, try LibraryBackup.sha256(of: local) == file.sha256 else {
                    throw ProjectFileError.damaged(file.path)
                }
            }
            guard let records = try? decoder.decode(LibraryRecords.self, from: Data(contentsOf: folder.appending(path: "library.json"))),
                  Self.isComplete(records, files: listed)
            else { throw ProjectFileError.notAProjectFile }
            return ProjectFile(folder: folder, manifest: manifest, records: records)
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    public func discard() {
        try? FileManager.default.removeItem(at: folder)
    }

    /// One project, and every id a record points at is in the file.
    public static func isComplete(_ records: LibraryRecords, files: Set<String>) -> Bool {
        guard records.projects.count == 1, let project = records.projects.first,
              !project.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return false }
        let assets = Set(records.assets.map(\.id))
        let references = Set(records.references.map(\.id))
        let photos = Set(records.buildPhotos.map(\.id))
        let tags = Set(records.tags.map(\.id))
        let paints = Set(records.paints.map(\.id))
        let mixes = Set(records.paints.filter(\.isMix).map(\.id))
        let sheets = Set(records.entrySheets.map(\.id))
        func has(_ set: Set<UUID>, _ id: UUID?) -> Bool { id.map(set.contains) ?? true }

        return records.assets.allSatisfy { asset in
            let path = asset.originalRelativePath
            return path.hasPrefix("Originals/") && path.split(separator: "/").count == 2
                && ZipArchive.isSafeName(path) && files.contains("Library/\(path)")
        }
            && records.references.allSatisfy { $0.projectId == project.id && has(assets, $0.assetId) }
            && records.buildPhotos.allSatisfy { $0.projectId == project.id && assets.contains($0.assetId) }
            && records.aftermarketItems.allSatisfy { $0.projectId == project.id && has(assets, $0.imageAssetId) }
            && records.kits.allSatisfy { ($0.projectId == nil || $0.projectId == project.id) && has(assets, $0.pictureAssetId) }
            && records.projectPaints.allSatisfy { $0.projectId == project.id && has(paints, $0.paintId) }
            && records.referenceTags.allSatisfy { references.contains($0.referenceId) && tags.contains($0.tagId) }
            && records.buildPhotoTags.allSatisfy { photos.contains($0.buildPhotoId) && tags.contains($0.tagId) }
            && records.videoMoments.allSatisfy { references.contains($0.referenceId) }
            && records.markups.allSatisfy { markup in
                switch (markup.referenceId, markup.buildPhotoId) {
                case (let id?, nil): references.contains(id)
                case (nil, let id?): photos.contains(id)
                default: false
                }
            }
            && records.ownedPaints.allSatisfy { paints.contains($0.paintId) && !mixes.contains($0.paintId) }
            && records.paintMixParts.allSatisfy {
                mixes.contains($0.mixId) && paints.contains($0.paintId) && !mixes.contains($0.paintId) && $0.parts > 0
            }
            && records.paints.allSatisfy { !$0.brand.isEmpty && ($0.isMix ? !$0.name.isEmpty : !$0.code.isEmpty) }
            && records.tags.allSatisfy { !TagNames.normalize($0.name).isEmpty }
            && records.entrySheets.count <= 1
            && records.entrySheets.allSatisfy { $0.projectId == project.id }
            && records.entrySheetItems.allSatisfy { item in
                guard sheets.contains(item.entrySheetId) else { return false }
                switch (item.buildPhotoId, item.referenceId) {
                case (let id?, nil): return photos.contains(id)
                case (nil, let id?): return references.contains(id)
                default: return false
                }
            }
    }
}
