import BenchBookCore
import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData

/// Project › Export Project… and File › Import Project…: writes a project
/// file, opens one, asks whether to replace a project already in the
/// library, and says how it went. The view chooses the files.
@Observable
final class ProjectTransferModel {
    struct Notice: Identifiable {
        let id = UUID()
        var title: String
        var message: String
        /// A file to offer Show in Finder for.
        var file: URL?
    }

    private let context: ModelContext
    private let library: AssetLibrary
    private let appVersion: String
    /// Where opened files are unpacked before importing.
    private let staging: URL

    /// What to tell the user once an export or import is done.
    var notice: Notice?
    /// Writing or opening a file.
    private(set) var isWorking = false
    /// The name of the project an opened file would replace, while the user chooses.
    private(set) var existingName: String?
    private var pendingFile: ProjectFile?

    /// Called before a project is replaced, so its windows can close.
    var willReplace: (Project) -> Void = { _ in }
    /// Called with the imported project's ID.
    var didImport: (UUID) -> Void = { _ in }

    init(
        context: ModelContext,
        library: AssetLibrary,
        appVersion: String = Bundle.main.shortVersion,
        staging: URL = FileManager.default.temporaryDirectory.appending(path: "BenchBook Import", directoryHint: .isDirectory)
    ) {
        self.context = context
        self.library = library
        self.appVersion = appVersion
        self.staging = staging
    }

    // MARK: Export

    func export(_ project: Project, includePersonalDetails: Bool, to destination: URL) async {
        let version = CurrentSchema.versionIdentifier
        let package: ProjectExporter.Package
        do {
            try context.save()
            package = try ProjectExporter(library: library).package(
                project, includePersonalDetails: includePersonalDetails, appVersion: appVersion,
                schemaVersion: "\(version.major).\(version.minor).\(version.patch)"
            )
        } catch {
            notice = Notice(title: String(localized: "Couldn't Export Project"), message: error.localizedDescription)
            return
        }
        let name = project.name
        isWorking = true
        defer { isWorking = false }
        do {
            try await BlockingWork.run {
                try ProjectExporter.write(package, to: destination)
            }
            notice = Notice(
                title: String(localized: "Project Exported"),
                message: String(localized: "“\(name)” is saved in “\(destination.lastPathComponent)”. BenchBook on a Mac or a Windows PC can import it with File › Import Project…."),
                file: destination
            )
        } catch {
            notice = Notice(title: String(localized: "Couldn't Export Project"), message: error.localizedDescription)
        }
    }

    // MARK: Import

    /// Opens the file, then imports it, first asking about replacing a
    /// project already in the library.
    func open(_ url: URL) async {
        let staging = staging
        isWorking = true
        do {
            let file = try await BlockingWork.run {
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                return try ProjectFile.open(url, staging: staging)
            }
            isWorking = false
            pendingFile = file
            if let existing = try importer.existingProject(for: file) {
                existingName = existing.name
            } else {
                finishImport(.add)
            }
        } catch {
            isWorking = false
            cancelImport()
            notice = Notice(title: String(localized: "Couldn't Import Project"), message: error.localizedDescription)
        }
    }

    private var importer: ProjectImporter { ProjectImporter(context: context, library: library) }

    func finishImport(_ mode: ProjectImporter.Mode) {
        guard let file = pendingFile else { return }
        defer { cancelImport() }
        do {
            if mode == .replace, let existing = try importer.existingProject(for: file) {
                willReplace(existing)
            }
            let summary = try importer.importProject(file, mode: mode)
            didImport(summary.projectID)
            notice = Notice(title: String(localized: "Project Imported"), message: Self.message(for: summary, counts: file.manifest.counts))
        } catch {
            notice = Notice(title: String(localized: "Couldn't Import Project"), message: error.localizedDescription)
        }
    }

    func cancelImport() {
        pendingFile?.discard()
        pendingFile = nil
        existingName = nil
    }

    static func message(for summary: ProjectImporter.Summary, counts: ProjectFileManifest.Counts) -> String {
        var lines = [
            String(inflecting: "“\(summary.projectName)” has ^[\(counts.references) reference](inflect: true), ^[\(counts.buildPhotos) build photo](inflect: true) and ^[\(counts.aftermarketItems) aftermarket part](inflect: true)."),
        ]
        if summary.paintsAdded + summary.paintsMatched > 0 {
            lines.append(String(inflecting: "Paints: ^[\(summary.paintsAdded) added](inflect: true) to your catalogue, \(summary.paintsMatched) already there."))
        }
        if summary.tagsAdded > 0 {
            lines.append(String(inflecting: "^[\(summary.tagsAdded) new tag](inflect: true)."))
        }
        if summary.kitsAdded + summary.kitsMatched > 0 {
            lines.append(String(inflecting: "Kits: ^[\(summary.kitsAdded) added](inflect: true) to your catalogue, \(summary.kitsMatched) already there."))
        }
        if !summary.kitsInOtherProjects.isEmpty {
            let names = summary.kitsInOtherProjects.formatted(.list(type: .and))
            lines.append(String(localized: "\(names) stayed in the project already building them."))
        }
        return lines.joined(separator: "\n")
    }
}
