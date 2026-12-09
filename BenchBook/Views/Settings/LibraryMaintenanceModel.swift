import Foundation
import SwiftData

/// Settings › Library and Backup: measuring and cleaning up the file
/// library, backing up, restoring, and deleting the library. The views
/// choose files and show the state; this does the work.
@Observable
final class LibraryMaintenanceModel {
    /// Reopens BenchBook; the closure is called if it can't.
    typealias Relaunch = (_ onFailure: @escaping @MainActor (Error) -> Void) -> Void

    private let context: ModelContext
    private let library: AssetLibrary
    private let thumbnails: ThumbnailStore?
    /// Nil for in-memory libraries, which can't be backed up or deleted.
    let location: LibraryLocation?
    private let defaults: UserDefaults
    private let relaunch: Relaunch
    private let appVersion: String

    /// Space the file library takes; nil until measured.
    private(set) var usage: LibraryUsage?
    /// The result of the last clean-up, shown under Maintenance.
    private(set) var maintenanceStatus: String?
    /// The result of the last backup, shown under Back Up.
    private(set) var backupStatus: String?
    /// How far a backup has got; nil when none is running.
    private(set) var backupFraction: Double?
    /// A backup is being checked before a restore.
    private(set) var isCheckingBackup = false
    /// Backing up, checking or reopening before a deletion; nil when nothing's under way.
    private(set) var deletionStep: String?
    /// A checked backup waiting for the user to confirm restoring it.
    private(set) var restoreCandidate: BackupManifest?
    /// Libraries kept from before earlier restores.
    private(set) var previousLibraries: [URL] = []
    private(set) var lastBackup: Date?
    var errorMessage: String?

    init(
        context: ModelContext,
        library: AssetLibrary,
        thumbnails: ThumbnailStore?,
        location: LibraryLocation?,
        defaults: UserDefaults = .standard,
        appVersion: String = Bundle.main.shortVersion,
        relaunch: @escaping Relaunch = { LibraryRestore.relaunch(onFailure: $0) }
    ) {
        self.context = context
        self.library = library
        self.thumbnails = thumbnails
        self.location = location
        self.defaults = defaults
        self.appVersion = appVersion
        self.relaunch = relaunch
        lastBackup = AppSettings.lastBackup(in: defaults)
    }

    var isBackingUp: Bool { backupFraction != nil }
    /// Backing up or checking a backup, so another can't start.
    var isBusy: Bool { isBackingUp || isCheckingBackup }

    // MARK: Space and clean-up

    func measure() async {
        let library = library
        usage = await Task.detached(priority: .userInitiated) { LibraryUsage.measure(library) }.value
    }

    func cleanUp() async {
        do {
            let removed = try AssetCleanup(context: context, library: library).reconcileLibrary()
            maintenanceStatus = removed == 0
                ? String(localized: "Nothing to clean up.")
                : String(AttributedString(localized: "Removed ^[\(removed) unused item](inflect: true).").inflected().characters)
        } catch {
            maintenanceStatus = error.localizedDescription
        }
        await measure()
    }

    func clearThumbnails() async {
        thumbnails?.clearThumbnails()
        maintenanceStatus = String(localized: "Thumbnails cleared.")
        await measure()
    }

    // MARK: Back up

    var lastBackupText: String {
        guard let lastBackup else { return String(localized: "Not backed up yet.") }
        return String(localized: "Last backed up \(lastBackup.formatted(date: .long, time: .shortened)).")
    }

    var counts: BackupManifest.Counts {
        BackupManifest.Counts(
            projects: (try? context.fetchCount(FetchDescriptor<Project>())) ?? 0,
            references: (try? context.fetchCount(FetchDescriptor<Reference>())) ?? 0,
            paints: (try? context.fetchCount(FetchDescriptor<Paint>())) ?? 0
        )
    }

    /// Backs up to `destination` from Settings › Backup.
    func backUp(to destination: URL) async {
        backupStatus = nil
        do {
            let manifest = try await writeBackup(to: destination)
            backupStatus = String(localized: "Backed up \(Self.summary(manifest)) to “\(destination.lastPathComponent)”.")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Saves pending changes, then writes the backup, reporting progress.
    private func writeBackup(to destination: URL) async throws -> BackupManifest {
        guard let location else { throw CocoaError(.fileNoSuchFile) }
        try context.save()
        let counts = counts
        let version = CurrentSchema.versionIdentifier
        let schemaVersion = "\(version.major).\(version.minor).\(version.patch)"
        let appVersion = appVersion
        backupFraction = 0
        defer { backupFraction = nil }
        let manifest = try await Task.detached(priority: .userInitiated) { [weak self] in
            try LibraryBackup.backUp(
                location, to: destination, appVersion: appVersion, schemaVersion: schemaVersion, counts: counts
            ) { fraction in
                Task { @MainActor in self?.updateProgress(fraction) }
            }
        }.value
        lastBackup = manifest.createdAt
        defaults.set(manifest.createdAt.timeIntervalSince1970, forKey: AppSettings.lastBackupKey)
        return manifest
    }

    private func updateProgress(_ fraction: Double) {
        if backupFraction != nil { backupFraction = fraction }
    }

    /// e.g. "12 projects, 340 references and 1.2 GB of files".
    static func summary(_ manifest: BackupManifest) -> String {
        let projects = AttributedString(localized: "^[\(manifest.counts.projects) project](inflect: true)").inflected()
        let references = AttributedString(localized: "^[\(manifest.counts.references) reference](inflect: true)").inflected()
        let size = manifest.totalSize.formatted(.byteCount(style: .file))
        return String(localized: "\(String(projects.characters)), \(String(references.characters)) and \(size) of files")
    }

    // MARK: Restore

    /// Checks the backup, then offers it as `restoreCandidate`.
    func prepareRestore(from archive: URL) async {
        guard let location else { return }
        isCheckingBackup = true
        backupStatus = nil
        do {
            restoreCandidate = try await LibraryRestore.prepare(archive, for: location)
        } catch {
            errorMessage = error.localizedDescription
        }
        isCheckingBackup = false
    }

    var restoreTitle: String {
        guard let date = restoreCandidate?.createdAt else { return "" }
        return String(localized: "Restore the Backup from \(date.formatted(date: .long, time: .shortened))?")
    }

    func restoreMessage(for manifest: BackupManifest) -> String {
        let now = counts
        let current = String(AttributedString(localized: "^[\(now.projects) project](inflect: true) and ^[\(now.references) reference](inflect: true)").inflected().characters)
        return String(localized: "It has \(Self.summary(manifest)). It replaces your library now, with \(current); BenchBook keeps that in a folder beside it and lists it here. BenchBook will quit and reopen to finish.")
    }

    /// Restoring happens as BenchBook reopens, before the library opens.
    func confirmRestore() {
        guard let location, let manifest = restoreCandidate else { return }
        restoreCandidate = nil
        do {
            try LibraryRestore.schedule(manifest, for: location)
        } catch {
            LibraryRestore.discard(for: location)
            errorMessage = error.localizedDescription
            return
        }
        relaunch { [weak self] error in
            self?.errorMessage = String(localized: "BenchBook couldn't reopen itself (\(error.localizedDescription)). Quit BenchBook and open it again to finish restoring.")
        }
    }

    func cancelRestore() {
        if let location, restoreCandidate != nil { LibraryRestore.discard(for: location) }
        restoreCandidate = nil
    }

    // MARK: Earlier libraries

    func listPreviousLibraries() {
        previousLibraries = location.map { LibraryRestore.previousLibraries(for: $0) } ?? []
    }

    func trash(_ url: URL) {
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
        } catch {
            errorMessage = error.localizedDescription
        }
        listPreviousLibraries()
    }

    // MARK: Delete library

    /// What will go, one item per line, then what happens next.
    var deletionSummary: String {
        func count<T: PersistentModel>(_ type: T.Type) -> Int {
            (try? context.fetchCount(FetchDescriptor<T>())) ?? 0
        }
        func phrase(_ resource: LocalizedStringResource) -> String {
            String(AttributedString(localized: resource).inflected().characters)
        }
        var parts: [String] = []
        let projects = count(Project.self), references = count(Reference.self), kits = count(Kit.self),
            paints = count(Paint.self), tags = count(Tag.self)
        if projects > 0 { parts.append(phrase("^[\(projects) project](inflect: true)")) }
        if references > 0 { parts.append(phrase("^[\(references) reference](inflect: true)")) }
        if kits > 0 { parts.append(phrase("^[\(kits) kit](inflect: true)")) }
        if paints > 0 { parts.append(phrase("^[\(paints) paint](inflect: true)")) }
        if tags > 0 { parts.append(phrase("^[\(tags) tag](inflect: true)")) }
        if let usage, usage.total > 0 {
            parts.append(String(localized: "\(usage.total.formatted(.byteCount(style: .file))) of saved files"))
        }
        let contents = parts.isEmpty
            ? String(localized: "This removes everything in your library.")
            : String(localized: "This removes:") + "\n" + parts.map { "• \($0)" }.joined(separator: "\n")
        return contents + "\n\n"
            + String(localized: "BenchBook then quits and reopens with a new, empty library. Your backups, and libraries kept from earlier restores, aren't touched.")
            + "\n\n" + String(localized: "\(lastBackupText) This can't be undone.")
    }

    var withoutBackupMessage: String {
        guard let lastBackup else {
            return String(localized: "There's no backup of this library, so everything in it will be gone for good.")
        }
        return String(localized: "Anything added or changed since your last backup, on \(lastBackup.formatted(date: .long, time: .shortened)), will be gone for good.")
    }

    /// Backs up to `destination`, checks the backup, and only then deletes.
    func backUpAndDelete(to destination: URL) async {
        guard location != nil else { return }
        deletionStep = String(localized: "Backing up…")
        do {
            _ = try await writeBackup(to: destination)
            deletionStep = String(localized: "Checking the backup…")
            try await Task.detached(priority: .userInitiated) { _ = try LibraryBackup.verify(destination) }.value
        } catch {
            deletionStep = nil
            errorMessage = String(localized: "The backup didn't finish, so your library hasn't been deleted. \(error.localizedDescription)")
            return
        }
        deleteAndReopen()
    }

    /// Deleting happens as BenchBook reopens, before the library opens.
    func deleteAndReopen() {
        guard let location else { return }
        do {
            try LibraryDeletion.schedule(for: location)
        } catch {
            deletionStep = nil
            errorMessage = String(localized: "Your library couldn't be deleted, so it hasn't been changed. \(error.localizedDescription)")
            return
        }
        deletionStep = String(localized: "Reopening BenchBook…")
        relaunch { [weak self] error in
            LibraryDeletion.cancel(for: location)
            self?.deletionStep = nil
            self?.errorMessage = String(localized: "BenchBook couldn't reopen itself (\(error.localizedDescription)), so your library hasn't been deleted.")
        }
    }
}
