import BenchBookCore
import Foundation
import OSLog
import SwiftData

/// Deleting the library, like restoring one, happens at the next launch,
/// before the library opens: the store and files are moved aside, a new
/// empty library opens, and only then is the old one removed. If moving
/// fails, everything is put back and the library is left as it was.
public enum LibraryDeletion {
    /// What the next launch finishes.
    public struct Pending: Codable, Sendable {
        /// The BenchBook that scheduled it; the deletion waits for it to quit.
        public var processID: Int32

        public init(processID: Int32) {
            self.processID = processID
        }
    }

    /// Deletes the library at the next launch.
    public static func schedule(for location: LibraryLocation, processID: Int32 = ProcessInfo.processInfo.processIdentifier) throws {
        try JSONEncoder().encode(Pending(processID: processID)).write(to: pendingURL(for: location))
        Logger.library.notice("Deletion scheduled for the next launch, by process \(processID, privacy: .public)")
    }

    /// Forgets a deletion that won't happen, e.g. when BenchBook couldn't reopen.
    public static func cancel(for location: LibraryLocation) {
        Logger.library.notice("Scheduled deletion cancelled")
        try? FileManager.default.removeItem(at: pendingURL(for: location))
    }

    /// At launch, before the library opens: moves a library scheduled for
    /// deletion aside. Nil when nothing was scheduled.
    public static func finishPending(
        for location: LibraryLocation,
        waitForExit: (Int32) -> Bool = LibraryRestore.waitForExit
    ) -> LibraryRestore.Outcome? {
        let fileManager = FileManager.default
        let pendingURL = pendingURL(for: location)
        guard let data = try? Data(contentsOf: pendingURL) else { return nil }
        guard let pending = try? JSONDecoder().decode(Pending.self, from: data) else {
            Logger.library.error("Ignored an unreadable deletion request")
            try? fileManager.removeItem(at: pendingURL)
            return nil
        }
        let operation = LoggedOperation("Delete library", .library)
        // Never move the library from under a BenchBook that still has it open.
        guard waitForExit(pending.processID) else {
            operation.fail(RestoreError(message: "Process \(pending.processID) is still running"))
            return .deleteFailed(String(localized: "Another BenchBook was still open, so your library hasn't been deleted yet. Quit BenchBook and open it again to finish.", bundle: #bundle))
        }
        try? fileManager.removeItem(at: pendingURL)

        let aside = asideURL(for: location)
        // Never overwrite a library deleted earlier that hasn't been removed:
        // it may be the only copy.
        guard !fileManager.fileExists(atPath: aside.path) else {
            operation.fail(RestoreError(message: "A library deleted earlier is still aside"))
            return .deleteFailed(String(localized: "A library deleted earlier is still in “\(aside.lastPathComponent)” beside this one, so this one hasn't been deleted. Move that folder somewhere else, or to the Trash, and try again.", bundle: #bundle))
        }
        // The new, empty store is made complete off to the side first, then
        // swapped in, so nothing that opens the library meanwhile (such as
        // the system's Spotlight indexing) finds no store and makes its own.
        let fresh = freshURL(for: location)
        var moved: [(from: URL, to: URL)] = []
        do {
            try? fileManager.removeItem(at: fresh)
            try fileManager.createDirectory(at: fresh, withIntermediateDirectories: false)
            try makeEmptyStore(at: fresh.appending(path: location.storeURL.lastPathComponent), named: storeBaseName(location))

            try fileManager.createDirectory(at: aside, withIntermediateDirectories: false)
            for file in location.storeFiles + [location.libraryURL] where fileManager.fileExists(atPath: file.path) {
                let destination = aside.appending(path: file.lastPathComponent)
                try fileManager.moveItem(at: file, to: destination)
                moved.append((file, destination))
            }
            for file in location.storeFiles {
                let staged = fresh.appending(path: file.lastPathComponent)
                guard fileManager.fileExists(atPath: staged.path) else { continue }
                try fileManager.moveItem(at: staged, to: file)
                moved.append((staged, file))
            }
            try? fileManager.removeItem(at: fresh)
            operation.finish("\(moved.count) items moved")
            // The new library has nothing to replace iCloud's with.
            ICloudReplace.setRestored(false, location)
            return .deleted
        } catch {
            operation.fail(error)
            for step in moved.reversed() {
                try? fileManager.removeItem(at: step.from)
                try? fileManager.moveItem(at: step.to, to: step.from)
            }
            try? fileManager.removeItem(at: fresh)
            if (try? fileManager.contentsOfDirectory(atPath: aside.path))?.isEmpty == true {
                try? fileManager.removeItem(at: aside)
            }
            return .deleteFailed(String(localized: "Your library couldn't be deleted, so it hasn't been changed. \(error.localizedDescription)", bundle: #bundle))
        }
    }

    /// A complete, empty store in the current schema. The container is
    /// released before returning, so its files can be moved.
    private static func makeEmptyStore(at url: URL, named name: String) throws {
        let container = try PersistenceController.makeContainer(
            configuration: ModelConfiguration(name, schema: PersistenceController.schema, url: url, cloudKitDatabase: .none)
        )
        try container.mainContext.save()
    }

    /// Once the new library has opened: removes the old one for good.
    public static func removeDeletedLibrary(for location: LibraryLocation) {
        Logger.library.notice("The new library opened; removing the deleted one")
        try? FileManager.default.removeItem(at: asideURL(for: location))
    }

    /// What's beside the store when it won't open, so a failure can be traced.
    public static func logFilesBesideStore(_ location: LibraryLocation, after error: Error) {
        let folder = location.storeURL.deletingLastPathComponent()
        let base = storeBaseName(location)
        let items = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? [])
            .filter { $0.lastPathComponent.hasPrefix(base) }
            .map { url in "\(url.lastPathComponent) (\((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).flatMap { $0 } ?? -1) bytes)" }
            .sorted()
        let nsError = error as NSError
        Logger.library.error("""
            Library didn't open: \(nsError.domain, privacy: .public) \(nsError.code, privacy: .public): \
            \(error.localizedDescription, privacy: .private). Beside the store: \(items.joined(separator: ", "), privacy: .public)
            """)
    }

    // MARK: Locations

    /// e.g. …/Application Support/BenchBook Delete.json, beside the store.
    public static func pendingURL(for location: LibraryLocation) -> URL {
        location.storeURL.deletingLastPathComponent()
            .appending(path: "\(storeBaseName(location)) Delete.json")
    }

    /// e.g. …/Application Support/BenchBook New, where the empty store is made.
    public static func freshURL(for location: LibraryLocation) -> URL {
        location.storeURL.deletingLastPathComponent()
            .appending(path: "\(storeBaseName(location)) New", directoryHint: .isDirectory)
    }

    /// e.g. …/Application Support/BenchBook Deleted, removed once the new library opens.
    public static func asideURL(for location: LibraryLocation) -> URL {
        location.storeURL.deletingLastPathComponent()
            .appending(path: "\(storeBaseName(location)) Deleted", directoryHint: .isDirectory)
    }

    private static func storeBaseName(_ location: LibraryLocation) -> String {
        location.storeURL.deletingPathExtension().lastPathComponent
    }

    /// True while a deleted library is waiting to be removed.
    public static func hasDeletedLibrary(for location: LibraryLocation) -> Bool {
        FileManager.default.fileExists(atPath: asideURL(for: location).path)
    }

    /// If the new library won't open, puts the deleted one back. Whatever
    /// is in the way is moved into a dated "… Not Opened" folder, not deleted.
    public static func putBack(for location: LibraryLocation, on date: Date = .now) throws {
        try LoggedOperation.run("Put the deleted library back", .library) { try movePutBack(for: location, on: date) }
    }

    private static func movePutBack(for location: LibraryLocation, on date: Date) throws {
        let fileManager = FileManager.default
        let aside = asideURL(for: location)
        let folder = location.storeURL.deletingLastPathComponent()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let notOpened = folder.appending(path: "\(storeBaseName(location)) Not Opened \(formatter.string(from: date))", directoryHint: .isDirectory)

        var moved: [(from: URL, to: URL)] = []
        func move(_ source: URL, to destination: URL) throws {
            try fileManager.moveItem(at: source, to: destination)
            moved.append((source, destination))
        }
        do {
            let inTheWay = (location.storeFiles + [location.libraryURL]).filter { fileManager.fileExists(atPath: $0.path) }
            if !inTheWay.isEmpty {
                try fileManager.createDirectory(at: notOpened, withIntermediateDirectories: true)
                for item in inTheWay { try move(item, to: notOpened.appending(path: item.lastPathComponent)) }
            }
            // Each back where it came from: the file library may live in a
            // different folder from the store.
            for item in try fileManager.contentsOfDirectory(at: aside, includingPropertiesForKeys: nil) {
                let home = item.lastPathComponent == location.libraryURL.lastPathComponent
                    ? location.libraryURL
                    : folder.appending(path: item.lastPathComponent)
                try move(item, to: home)
            }
            try fileManager.removeItem(at: aside)
        } catch {
            for step in moved.reversed() { try? fileManager.moveItem(at: step.to, to: step.from) }
            throw error
        }
    }
}
