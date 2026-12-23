import AppleArchive
import BenchBookCore
import CryptoKit
import Foundation
import OSLog
import SQLite3
import System
import UniformTypeIdentifiers

extension UTType {
    /// A .benchbookbackup file: one Apple Archive holding a library.
    public nonisolated static let benchBookBackup = UTType(exportedAs: "com.jasonvanlint.benchbook.backup")
}

/// Where a library lives: the SwiftData store and the folder of files beside it.
public nonisolated struct LibraryLocation: Sendable {
    /// e.g. …/Application Support/BenchBook.store, with -wal and -shm files beside it.
    public let storeURL: URL
    /// e.g. …/Application Support/Library, holding Originals, Thumbnails and Posters.
    public let libraryURL: URL

    public init(storeURL: URL, libraryURL: URL) {
        self.storeURL = storeURL
        self.libraryURL = libraryURL
    }

    /// The store, the files SQLite keeps beside it, and SwiftData's support
    /// folder: everything that moves with the store.
    public var storeFiles: [URL] {
        LibraryBackup.storeSuffixes.map { URL(fileURLWithPath: storeURL.path + $0) } + [supportURL]
    }

    /// Where SwiftData keeps large `.externalStorage` values beside the
    /// store, e.g. ".BenchBook_SUPPORT" for "BenchBook.store" (#111).
    public var supportURL: URL { Self.supportURL(for: storeURL) }

    public static func supportURL(for storeURL: URL) -> URL {
        storeURL.deletingLastPathComponent()
            .appending(path: ".\(storeURL.deletingPathExtension().lastPathComponent)_SUPPORT", directoryHint: .isDirectory)
    }
}

/// What a backup holds, saved inside it as manifest.json.
public nonisolated struct BackupManifest: Codable, Equatable, Sendable {
    public struct Counts: Codable, Equatable, Sendable {
        public var projects = 0
        public var references = 0
        public var paints = 0

        public init(projects: Int = 0, references: Int = 0, paints: Int = 0) {
            self.projects = projects
            self.references = references
            self.paints = paints
        }
    }

    /// A file in the backup, relative to its root, e.g. "Library/Originals/<id>.jpg".
    public struct File: Codable, Equatable, Sendable {
        public var path: String
        public var size: Int64
        public var sha256: String

        public init(path: String, size: Int64, sha256: String) {
            self.path = path
            self.size = size
            self.sha256 = sha256
        }
    }

    public static let currentFormat = 1

    public var format = currentFormat
    public var createdAt: Date
    /// The BenchBook version that made it, e.g. "1.1.0".
    public var appVersion: String
    public var schemaVersion: String
    public var counts: Counts
    public var files: [File]

    public init(format: Int = BackupManifest.currentFormat, createdAt: Date, appVersion: String, schemaVersion: String, counts: Counts, files: [File]) {
        self.format = format
        self.createdAt = createdAt
        self.appVersion = appVersion
        self.schemaVersion = schemaVersion
        self.counts = counts
        self.files = files
    }

    /// Size of the files, store included.
    public var totalSize: Int64 { files.reduce(0) { $0 + $1.size } }
}

public nonisolated enum LibraryBackupError: LocalizedError, Equatable {
    case snapshotFailed(String)
    case archiveFailed
    case notABackup
    case newerFormat
    case damaged(String)

    public var errorDescription: String? {
        switch self {
        case .snapshotFailed(let detail):
            String(localized: "BenchBook couldn't copy its database (\(detail)).", bundle: #bundle)
        case .archiveFailed:
            String(localized: "The backup file couldn't be written. Check there's enough space where you're saving it.", bundle: #bundle)
        case .notABackup:
            String(localized: "This isn't a BenchBook backup, or it's damaged.", bundle: #bundle)
        case .newerFormat:
            String(localized: "This backup was made by a newer version of BenchBook. Update BenchBook, then restore it.", bundle: #bundle)
        case .damaged(let path):
            String(localized: "This backup is damaged: “\(path)” doesn't match what was backed up. Your library hasn't been changed.", bundle: #bundle)
        }
    }
}

/// Backs up a library to one file and unpacks and checks a backup, off the
/// main thread. Only the database, original files and posters are kept;
/// thumbnails are made again when shown.
public nonisolated enum LibraryBackup {
    public static let manifestName = "manifest.json"
    public static let storeName = "BenchBook.store"
    public static let libraryFolderName = "Library"
    /// Posters are kept because they can only be fetched again from the web.
    public static let folders = ["Originals", "Posters"]
    public static let storeSuffixes = ["", "-wal", "-shm"]
    /// Values SwiftData keeps outside the store (`ManagedAsset.data` while
    /// the library syncs, #111), inside its support folder.
    public static let externalDataFolder = "_EXTERNAL_DATA"

    // MARK: Back up

    /// Writes a backup of `location` to `destination`. `counts` describes
    /// the library for the restore summary.
    @discardableResult
    public static func backUp(
        _ location: LibraryLocation,
        to destination: URL,
        appVersion: String,
        schemaVersion: String,
        counts: BackupManifest.Counts,
        progress: @Sendable (Double) -> Void = { _ in }
    ) throws -> BackupManifest {
        try LoggedOperation.run("Back up", .backup, details: describe) {
            try writeBackup(location, to: destination, appVersion: appVersion, schemaVersion: schemaVersion,
                            counts: counts, progress: progress)
        }
    }

    /// Counts and versions for the log.
    public static func describe(_ manifest: BackupManifest) -> String {
        "\(manifest.files.count) files, \(manifest.totalSize) bytes, schema \(manifest.schemaVersion), " +
            "app \(manifest.appVersion), \(manifest.counts.projects) projects"
    }

    private static func writeBackup(
        _ location: LibraryLocation,
        to destination: URL,
        appVersion: String,
        schemaVersion: String,
        counts: BackupManifest.Counts,
        progress: @Sendable (Double) -> Void
    ) throws -> BackupManifest {
        let fileManager = FileManager.default
        let staging = fileManager.temporaryDirectory.appending(path: "BenchBook Backup \(UUID().uuidString)", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: staging) }

        // Files, then the database, then files added meanwhile, so every file
        // the database names is in the backup. Copies are clones on APFS.
        let stagedLibrary = staging.appending(path: libraryFolderName, directoryHint: .isDirectory)
        let stagedStore = staging.appending(path: storeName)
        try copyFolders(from: location.libraryURL, to: stagedLibrary)
        try copyExternalData(of: location, to: stagedStore)
        try snapshotStore(at: location.storeURL, to: stagedStore)
        try copyFolders(from: location.libraryURL, to: stagedLibrary)
        try copyExternalData(of: location, to: stagedStore)
        progress(0.1)

        let paths = try relativeFilePaths(in: staging)
        var files: [BackupManifest.File] = []
        for (index, path) in paths.enumerated() {
            let url = staging.appending(path: path)
            files.append(BackupManifest.File(path: path, size: try fileSize(url), sha256: try sha256(of: url)))
            progress(0.1 + 0.4 * Double(index + 1) / Double(max(paths.count, 1)))
        }
        let manifest = BackupManifest(
            createdAt: .now, appVersion: appVersion, schemaVersion: schemaVersion, counts: counts, files: files
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(manifest).write(to: staging.appending(path: manifestName))

        do {
            try writeArchive(of: staging, to: destination)
        } catch {
            try? fileManager.removeItem(at: destination)
            throw error
        }
        progress(1)
        return manifest
    }

    /// A consistent copy of the database even while the app has it open,
    /// including changes still in its write-ahead log.
    public static func snapshotStore(at storeURL: URL, to destination: URL) throws {
        var database: OpaquePointer?
        guard sqlite3_open_v2(storeURL.path, &database, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            let message = database.map { String(cString: sqlite3_errmsg($0)) } ?? "can't open"
            sqlite3_close(database)
            throw LibraryBackupError.snapshotFailed(message)
        }
        defer { sqlite3_close(database) }
        sqlite3_busy_timeout(database, 10_000)
        let quoted = destination.path.replacingOccurrences(of: "'", with: "''")
        guard sqlite3_exec(database, "VACUUM INTO '\(quoted)'", nil, nil, nil) == SQLITE_OK else {
            throw LibraryBackupError.snapshotFailed(String(cString: sqlite3_errmsg(database)))
        }
    }

    /// Copies the backed-up folders' files that aren't in `destination` yet.
    private static func copyFolders(from library: URL, to destination: URL) throws {
        let fileManager = FileManager.default
        for folder in folders {
            let source = library.appending(path: folder, directoryHint: .isDirectory)
            let target = destination.appending(path: folder, directoryHint: .isDirectory)
            try fileManager.createDirectory(at: target, withIntermediateDirectories: true)
            for path in try relativeFilePaths(in: source) {
                // Imports in progress write a hidden partial file first.
                guard !path.split(separator: "/").contains(where: { $0.hasPrefix(".") }) else { continue }
                let copy = target.appending(path: path)
                guard !fileManager.fileExists(atPath: copy.path) else { continue }
                try fileManager.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
                do {
                    try fileManager.copyItem(at: source.appending(path: path), to: copy)
                } catch CocoaError.fileReadNoSuchFile {
                    // Deleted while backing up.
                }
            }
        }
    }

    /// Copies the values SwiftData keeps outside the store that aren't in
    /// the staged store's support folder yet. Only while the library syncs
    /// are there any (#111).
    private static func copyExternalData(of location: LibraryLocation, to stagedStore: URL) throws {
        let fileManager = FileManager.default
        let source = location.supportURL.appending(path: externalDataFolder, directoryHint: .isDirectory)
        let target = LibraryLocation.supportURL(for: stagedStore).appending(path: externalDataFolder, directoryHint: .isDirectory)
        for path in try relativeFilePaths(in: source) {
            let copy = target.appending(path: path)
            guard !fileManager.fileExists(atPath: copy.path) else { continue }
            try fileManager.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
            do {
                try fileManager.copyItem(at: source.appending(path: path), to: copy)
            } catch CocoaError.fileReadNoSuchFile {
                // Deleted while backing up.
            }
        }
    }

    /// Internal for tests.
    public static func writeArchive(of folder: URL, to destination: URL) throws {
        guard let file = ArchiveByteStream.fileStream(
            path: FilePath(destination.path), mode: .writeOnly, options: [.create, .truncate],
            permissions: FilePermissions(rawValue: 0o644)
        ) else { throw LibraryBackupError.archiveFailed }
        defer { try? file.close() }
        guard let compressed = ArchiveByteStream.compressionStream(using: .lzfse, writingTo: file) else {
            throw LibraryBackupError.archiveFailed
        }
        defer { try? compressed.close() }
        guard let encoder = ArchiveStream.encodeStream(writingTo: compressed),
              let keys = ArchiveHeader.FieldKeySet("TYP,PAT,DAT,MOD,MTM")
        else { throw LibraryBackupError.archiveFailed }
        do {
            try encoder.writeDirectoryContents(archiveFrom: FilePath(folder.path), keySet: keys)
            try encoder.close()
        } catch {
            throw LibraryBackupError.archiveFailed
        }
    }

    /// Reads a finished backup back and checks every file against its
    /// manifest, without keeping anything. Throws as `unpack` does.
    @discardableResult
    public static func verify(_ archive: URL) throws -> BackupManifest {
        try LoggedOperation.run("Verify backup", .backup, details: describe) { try unpackAndDiscard(archive) }
    }

    private static func unpackAndDiscard(_ archive: URL) throws -> BackupManifest {
        let staging = FileManager.default.temporaryDirectory
            .appending(path: "BenchBook Verify \(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: staging) }
        return try unpack(archive, into: staging)
    }

    // MARK: Restore

    /// Unpacks a backup into the empty folder `staging` and checks every
    /// file against its manifest. Throws if anything is missing, extra or changed.
    public static func unpack(_ archive: URL, into staging: URL) throws -> BackupManifest {
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        try extractArchive(archive, to: staging)

        let manifestURL = staging.appending(path: manifestName)
        guard let data = try? Data(contentsOf: manifestURL) else { throw LibraryBackupError.notABackup }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        // A newer format may not decode, so check the number on its own first.
        struct Format: Decodable { var format: Int }
        guard let format = try? decoder.decode(Format.self, from: data) else { throw LibraryBackupError.notABackup }
        guard format.format <= BackupManifest.currentFormat else { throw LibraryBackupError.newerFormat }
        guard let manifest = try? decoder.decode(BackupManifest.self, from: data) else { throw LibraryBackupError.notABackup }
        guard manifest.files.contains(where: { $0.path == storeName }) else { throw LibraryBackupError.notABackup }
        // Every listed path must stay inside the backup.
        guard manifest.files.allSatisfy({ isSafeRelativePath($0.path) }) else { throw LibraryBackupError.notABackup }

        let expected = Set(manifest.files.map(\.path))
        let found = try relativeFilePaths(in: staging).filter { $0 != manifestName }
        if let extra = found.first(where: { !expected.contains($0) }) { throw LibraryBackupError.damaged(extra) }
        for file in manifest.files {
            let url = staging.appending(path: file.path)
            guard FileManager.default.fileExists(atPath: url.path),
                  (try? fileSize(url)) == file.size,
                  (try? sha256(of: url)) == file.sha256
            else { throw LibraryBackupError.damaged(file.path) }
        }
        return manifest
    }

    /// A path such as "Library/Originals/x.png": relative, with no empty,
    /// "." or ".." parts.
    public static func isSafeRelativePath(_ path: String) -> Bool {
        guard !path.isEmpty, !path.hasPrefix("/") else { return false }
        return path.split(separator: "/", omittingEmptySubsequences: false)
            .allSatisfy { !$0.isEmpty && $0 != "." && $0 != ".." }
    }

    /// Extracts only plain files and folders inside `folder`: no links, and
    /// no paths that climb out of it.
    private static func extractArchive(_ archive: URL, to folder: URL) throws {
        guard let file = ArchiveByteStream.fileStream(
            path: FilePath(archive.path), mode: .readOnly, options: [], permissions: FilePermissions(rawValue: 0o644)
        ) else { throw LibraryBackupError.notABackup }
        defer { try? file.close() }
        guard let decompressed = ArchiveByteStream.decompressionStream(readingFrom: file) else {
            throw LibraryBackupError.notABackup
        }
        defer { try? decompressed.close() }
        guard let decoder = ArchiveStream.decodeStream(readingFrom: decompressed) else { throw LibraryBackupError.notABackup }
        defer { try? decoder.close() }

        var rejected = false
        let filter: ArchiveHeader.EntryFilter = { message, path, data in
            guard message == .extractBegin else { return .ok }
            let isSafePath = !path.isAbsolute && !path.components.contains { $0.string == ".." }
            let isPlain: Bool
            if case .header(let header) = data {
                isPlain = header.entryType == .regularFile || header.entryType == .directory
            } else {
                isPlain = false
            }
            guard isSafePath, isPlain else {
                rejected = true
                return .skip
            }
            return .ok
        }
        guard let extractor = ArchiveStream.extractStream(extractingTo: FilePath(folder.path), selectUsing: filter) else {
            throw LibraryBackupError.notABackup
        }
        defer { try? extractor.close() }
        do {
            _ = try ArchiveStream.process(readingFrom: decoder, writingTo: extractor)
        } catch {
            throw LibraryBackupError.notABackup
        }
        if rejected { throw LibraryBackupError.notABackup }
    }

    /// Moves the current library into `previous` and the unpacked backup in
    /// `staging` into its place. If any step fails, every move is undone.
    public static func swap(_ location: LibraryLocation, withUnpacked staging: URL, keepingCurrentIn previous: URL) throws {
        let fileManager = FileManager.default
        enum Step {
            case moved(from: URL, to: URL)
            case created(URL)
        }
        var steps: [Step] = []
        func move(_ source: URL, to destination: URL) throws {
            try fileManager.moveItem(at: source, to: destination)
            steps.append(.moved(from: source, to: destination))
        }

        do {
            try fileManager.createDirectory(at: previous, withIntermediateDirectories: true)
            // The current library, aside.
            for file in location.storeFiles where fileManager.fileExists(atPath: file.path) {
                try move(file, to: previous.appending(path: file.lastPathComponent))
            }
            if fileManager.fileExists(atPath: location.libraryURL.path) {
                try move(location.libraryURL, to: previous.appending(path: location.libraryURL.lastPathComponent, directoryHint: .isDirectory))
            }
            // The backup, in. Opening it to check it may have left -wal and -shm files.
            for (suffix, target) in zip(storeSuffixes, location.storeFiles) {
                let staged = staging.appending(path: storeName + suffix)
                if fileManager.fileExists(atPath: staged.path) { try move(staged, to: target) }
            }
            let stagedSupport = LibraryLocation.supportURL(for: staging.appending(path: storeName))
            if fileManager.fileExists(atPath: stagedSupport.path) { try move(stagedSupport, to: location.supportURL) }
            try fileManager.createDirectory(at: location.libraryURL, withIntermediateDirectories: true)
            steps.append(.created(location.libraryURL))
            let stagedLibrary = staging.appending(path: libraryFolderName, directoryHint: .isDirectory)
            for folder in folders {
                let staged = stagedLibrary.appending(path: folder, directoryHint: .isDirectory)
                if fileManager.fileExists(atPath: staged.path) {
                    try move(staged, to: location.libraryURL.appending(path: folder, directoryHint: .isDirectory))
                }
            }
        } catch {
            for step in steps.reversed() {
                switch step {
                case .moved(let source, let destination): try? fileManager.moveItem(at: destination, to: source)
                case .created(let folder): try? fileManager.removeItem(at: folder)
                }
            }
            throw error
        }
    }

    // MARK: Files

    /// Every regular file under `folder`, as paths relative to it.
    public static func relativeFilePaths(in folder: URL) throws -> [String] {
        guard FileManager.default.fileExists(atPath: folder.path),
              let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey])
        else { return [] }
        let base = folder.standardizedFileURL.resolvingSymlinksInPath().path
        var paths: [String] = []
        for case let url as URL in enumerator {
            guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
            let path = url.standardizedFileURL.resolvingSymlinksInPath().path
            guard path.hasPrefix(base + "/") else { continue }
            paths.append(String(path.dropFirst(base.count + 1)))
        }
        return paths.sorted()
    }

    public static func fileSize(_ url: URL) throws -> Int64 {
        Int64(try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
    }

    public static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
