import Foundation
import UniformTypeIdentifiers

extension UTType {
    /// A .benchbookproject file: one project as a stored ZIP, readable by
    /// BenchBook on the Mac and on Windows.
    public nonisolated static let benchBookProject = UTType(exportedAs: "com.jasonvanlint.benchbook.project")
}

/// What a project file holds, saved inside it as manifest.json.
public nonisolated struct ProjectFileManifest: Codable, Equatable, Sendable {
    public struct Counts: Codable, Equatable, Sendable {
        public var projects = 1
        public var references = 0
        public var buildPhotos = 0
        public var paints = 0
        public var aftermarketItems = 0
        public var kits = 0

        public init(projects: Int = 1, references: Int = 0, buildPhotos: Int = 0, paints: Int = 0, aftermarketItems: Int = 0, kits: Int = 0) {
            self.projects = projects
            self.references = references
            self.buildPhotos = buildPhotos
            self.paints = paints
            self.aftermarketItems = aftermarketItems
            self.kits = kits
        }
    }

    public static let kind = "project"

    public var format = 2
    public var kind = Self.kind
    public var createdAt: Date
    public var appVersion: String
    public var platform: String
    public var schemaVersion: String
    /// Whether kit prices and paint ownership are in the file.
    public var includesPersonalDetails: Bool
    public var counts: Counts
    public var files: [BackupManifest.File]

    public init(format: Int = 2, kind: String = Self.kind, createdAt: Date, appVersion: String, platform: String, schemaVersion: String, includesPersonalDetails: Bool, counts: Counts, files: [BackupManifest.File]) {
        self.format = format
        self.kind = kind
        self.createdAt = createdAt
        self.appVersion = appVersion
        self.platform = platform
        self.schemaVersion = schemaVersion
        self.includesPersonalDetails = includesPersonalDetails
        self.counts = counts
        self.files = files
    }

    /// Counts and versions for the log.
    public var logDescription: String {
        "schema \(schemaVersion), app \(appVersion) on \(platform), " +
            "\(counts.references) references, \(counts.buildPhotos) build photos, \(counts.paints) paints, " +
            "\(counts.aftermarketItems) aftermarket parts, \(counts.kits) kits, personal details \(includesPersonalDetails)"
    }
}

public nonisolated enum ProjectFileError: LocalizedError, Equatable {
    case notAProjectFile
    case newerFormat
    case damaged(String)
    case missingFile(String)

    public var errorDescription: String? {
        switch self {
        case .notAProjectFile:
            String(localized: "This isn't a BenchBook project file, or it's damaged.", bundle: #bundle)
        case .newerFormat:
            String(localized: "This project was exported by a newer version of BenchBook. Update BenchBook, then import it.", bundle: #bundle)
        case .damaged(let path):
            String(localized: "This project file is damaged: “\(path)” doesn't match what was exported. Nothing was imported.", bundle: #bundle)
        case .missingFile(let name):
            String(localized: "“\(name)” is missing from your library, so the project couldn't be exported.", bundle: #bundle)
        }
    }
}
