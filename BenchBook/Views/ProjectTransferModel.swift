import BenchBookCore
import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData

/// Project › Export Project… and File › Import Project…: writes a project
/// file, opens one or several, asks whether to replace a project already in
/// the library, and says how it went. The view chooses the files.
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
    /// The name of the file `pendingFile` came from.
    private var pendingFileName = ""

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

    /// What happened to one file of an import.
    private enum Outcome {
        case imported(ProjectImporter.Summary, ProjectFileManifest.Counts)
        case skipped(String)
        case failed(file: String, reason: String)
    }

    /// What to do with a file whose project is already in the library.
    enum Choice: Equatable {
        case replace, keepBoth, skip
    }

    /// Files still to open, in the order chosen.
    private var queue: [URL] = []
    private var fileCount = 0
    private var outcomes: [Outcome] = []
    /// The choice to make for the rest of the files without asking.
    private var rememberedChoice: Choice?

    /// "Importing 2 of 5…" while importing several files.
    private(set) var progress: String?
    /// Importing more than one file, so the question offers Skip.
    var isImportingSeveral: Bool { fileCount > 1 }
    /// Files are left after the one being asked about, so the question offers
    /// "Do this for the rest".
    var hasMoreFiles: Bool { !queue.isEmpty }
    /// The question's "Do this for the rest" tick box.
    var appliesToRest = false

    /// Opens the file, then imports it, first asking about replacing a
    /// project already in the library.
    func open(_ url: URL) async {
        await open([url])
    }

    /// Imports the files one after another, each in its own save, so one that
    /// can't be imported doesn't undo the others. Asks about each project
    /// that's already in the library, then says how it all went.
    func open(_ urls: [URL]) async {
        guard !urls.isEmpty, queue.isEmpty, pendingFile == nil else { return }
        queue = urls
        fileCount = urls.count
        outcomes = []
        rememberedChoice = nil
        appliesToRest = false
        await importNext()
    }

    private var importer: ProjectImporter { ProjectImporter(context: context, library: library) }

    private func importNext() async {
        let staging = staging
        while !queue.isEmpty {
            let url = queue.removeFirst()
            if isImportingSeveral {
                let number = fileCount - queue.count
                progress = String(localized: "Importing \(number) of \(fileCount)…")
            }
            isWorking = true
            do {
                let file = try await BlockingWork.run {
                    let accessing = url.startAccessingSecurityScopedResource()
                    defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                    return try ProjectFile.open(url, staging: staging)
                }
                isWorking = false
                if let existing = try importer.existingProject(for: file) {
                    if let choice = rememberedChoice {
                        importFile(file, named: url.lastPathComponent, choice)
                        continue
                    }
                    // Wait for the user; finishImport carries on.
                    pendingFile = file
                    pendingFileName = url.lastPathComponent
                    existingName = existing.name
                    return
                }
                importFile(file, named: url.lastPathComponent, nil)
            } catch {
                isWorking = false
                outcomes.append(.failed(file: url.lastPathComponent, reason: error.localizedDescription))
            }
        }
        finishAll()
    }

    /// Imports `file`, with `choice` for a project already in the library.
    private func importFile(_ file: ProjectFile, named fileName: String, _ choice: Choice?) {
        defer { file.discard() }
        let mode: ProjectImporter.Mode
        switch choice {
        case nil: mode = .add
        case .replace: mode = .replace
        case .keepBoth: mode = .keepBoth
        case .skip:
            outcomes.append(.skipped(file.project.name))
            return
        }
        do {
            if mode == .replace, let existing = try importer.existingProject(for: file) {
                willReplace(existing)
            }
            let summary = try importer.importProject(file, mode: mode)
            outcomes.append(.imported(summary, file.manifest.counts))
        } catch {
            outcomes.append(.failed(file: fileName, reason: error.localizedDescription))
        }
    }

    /// Importing the files left after the user answered the question.
    private(set) var remainingImport: Task<Void, Never>?

    /// The user's answer about the project already in the library. Takes it
    /// at once, before the dialog's dismissal can cancel, then carries on
    /// with the rest in `remainingImport`.
    func finishImport(_ choice: Choice) {
        guard let file = pendingFile else { return }
        pendingFile = nil
        existingName = nil
        if appliesToRest { rememberedChoice = choice }
        importFile(file, named: pendingFileName, choice)
        remainingImport = Task { await importNext() }
    }

    /// Cancel in the question, or the question dismissed: the file being
    /// asked about and the rest are left out, and projects already imported
    /// stay.
    func cancelImport() {
        guard let file = pendingFile else { return }
        file.discard()
        pendingFile = nil
        existingName = nil
        queue = []
        finishAll()
    }

    /// Selects the first imported project and says how it went.
    private func finishAll() {
        progress = nil
        let outcomes = outcomes
        let several = isImportingSeveral
        self.outcomes = []
        fileCount = 0
        rememberedChoice = nil
        appliesToRest = false

        var imported: [(ProjectImporter.Summary, ProjectFileManifest.Counts)] = []
        var skipped: [String] = []
        var failed: [(file: String, reason: String)] = []
        for outcome in outcomes {
            switch outcome {
            case .imported(let summary, let counts): imported.append((summary, counts))
            case .skipped(let name): skipped.append(name)
            case .failed(let file, let reason): failed.append((file, reason))
            }
        }
        if let first = imported.first { didImport(first.0.projectID) }

        if !several {
            if let (summary, counts) = imported.first {
                notice = Notice(title: String(localized: "Project Imported"), message: Self.message(for: summary, counts: counts))
            } else if let failure = failed.first {
                notice = Notice(title: String(localized: "Couldn't Import Project"), message: failure.reason)
            }
            return
        }
        guard !imported.isEmpty || !failed.isEmpty else { return }
        var sections: [String] = []
        if !imported.isEmpty {
            sections.append(Self.message(for: imported))
        }
        if !failed.isEmpty {
            let lines = failed.map { String(localized: "“\($0.file)”: \($0.reason)") }
            sections.append(([String(localized: "Couldn't import:")] + lines).joined(separator: "\n"))
        }
        if !skipped.isEmpty {
            sections.append(String(localized: "Skipped: \(skipped.formatted(.list(type: .and)))"))
        }
        notice = Notice(
            title: imported.isEmpty ? String(localized: "Couldn't Import Project") : String(localized: "Projects Imported"),
            message: sections.joined(separator: "\n\n")
        )
    }

    /// One line per project, then what they added to the catalogues together.
    static func message(for imports: [(ProjectImporter.Summary, ProjectFileManifest.Counts)]) -> String {
        var lines = imports.map { summary, counts in
            String(localized: "“\(summary.projectName)” has \(counts.references) references, \(counts.buildPhotos) build photos and \(counts.aftermarketItems) aftermarket parts.")
        }
        var total = ProjectImporter.Summary(projectID: UUID(), projectName: "")
        for (summary, _) in imports {
            total.paintsAdded += summary.paintsAdded
            total.paintsMatched += summary.paintsMatched
            total.tagsAdded += summary.tagsAdded
            total.kitsAdded += summary.kitsAdded
            total.kitsMatched += summary.kitsMatched
            total.kitsInOtherProjects += summary.kitsInOtherProjects
            total.partsAdded += summary.partsAdded
            total.partsMatched += summary.partsMatched
            total.partsInOtherProjects += summary.partsInOtherProjects
        }
        lines += catalogueLines(for: total)
        return lines.joined(separator: "\n")
    }

    static func message(for summary: ProjectImporter.Summary, counts: ProjectFileManifest.Counts) -> String {
        let lines = [
            String(localized: "“\(summary.projectName)” has \(counts.references) references, \(counts.buildPhotos) build photos and \(counts.aftermarketItems) aftermarket parts."),
        ] + catalogueLines(for: summary)
        return lines.joined(separator: "\n")
    }

    /// Paints, tags, kits and aftermarket parts the import added or found.
    private static func catalogueLines(for summary: ProjectImporter.Summary) -> [String] {
        var lines: [String] = []
        if summary.paintsAdded + summary.paintsMatched > 0 {
            lines.append(String(localized: "Paints: \(summary.paintsAdded) added to your catalogue, \(summary.paintsMatched) already there."))
        }
        if summary.tagsAdded > 0 {
            lines.append(String(localized: "\(summary.tagsAdded) new tags."))
        }
        if summary.kitsAdded + summary.kitsMatched > 0 {
            lines.append(String(localized: "Kits: \(summary.kitsAdded) added to your catalogue, \(summary.kitsMatched) already there."))
        }
        if !summary.kitsInOtherProjects.isEmpty {
            let names = summary.kitsInOtherProjects.formatted(.list(type: .and))
            lines.append(String(localized: "\(names) stayed in the project already building them."))
        }
        if summary.partsAdded + summary.partsMatched > 0 {
            lines.append(String(localized: "Aftermarket parts: \(summary.partsAdded) added to your catalogue, \(summary.partsMatched) already there."))
        }
        if !summary.partsInOtherProjects.isEmpty {
            let names = summary.partsInOtherProjects.formatted(.list(type: .and))
            lines.append(String(localized: "\(names) stayed in the project already using them."))
        }
        return lines
    }
}
