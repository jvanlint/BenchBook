import Foundation
import UniformTypeIdentifiers

extension UTType {
    /// A .benchbookproject file: one project as a stored ZIP, readable by
    /// BenchBook on the Mac and on Windows.
    nonisolated static let benchBookProject = UTType(exportedAs: "com.jasonvanlint.benchbook.project")
}

/// What a project file holds, saved inside it as manifest.json.
nonisolated struct ProjectFileManifest: Codable, Equatable, Sendable {
    struct Counts: Codable, Equatable, Sendable {
        var projects = 1
        var references = 0
        var buildPhotos = 0
        var paints = 0
        var aftermarketItems = 0
        var kits = 0
    }

    static let kind = "project"

    var format = 2
    var kind = Self.kind
    var createdAt: Date
    var appVersion: String
    var platform: String
    var schemaVersion: String
    /// Whether kit prices and paint ownership are in the file.
    var includesPersonalDetails: Bool
    var counts: Counts
    var files: [BackupManifest.File]

    /// Counts and versions for the log.
    var logDescription: String {
        "schema \(schemaVersion), app \(appVersion) on \(platform), " +
            "\(counts.references) references, \(counts.buildPhotos) build photos, \(counts.paints) paints, " +
            "\(counts.aftermarketItems) aftermarket parts, \(counts.kits) kits, personal details \(includesPersonalDetails)"
    }
}

nonisolated enum ProjectFileError: LocalizedError, Equatable {
    case notAProjectFile
    case newerFormat
    case damaged(String)
    case missingFile(String)

    var errorDescription: String? {
        switch self {
        case .notAProjectFile:
            String(localized: "This isn't a BenchBook project file, or it's damaged.")
        case .newerFormat:
            String(localized: "This project was exported by a newer version of BenchBook. Update BenchBook, then import it.")
        case .damaged(let path):
            String(localized: "This project file is damaged: “\(path)” doesn't match what was exported. Nothing was imported.")
        case .missingFile(let name):
            String(localized: "“\(name)” is missing from your library, so the project couldn't be exported.")
        }
    }
}
