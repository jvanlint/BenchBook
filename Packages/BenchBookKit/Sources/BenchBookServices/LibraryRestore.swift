import BenchBookCore
import BenchBookModel
import Foundation
import OSLog
import SwiftData

/// Restoring replaces the open library, so it happens in two parts: the
/// backup is unpacked and checked while BenchBook runs, then the libraries
/// are swapped at the next launch, before the library opens.
public enum LibraryRestore {
    /// What the next launch finishes.
    public struct Pending: Codable, Sendable {
        /// The BenchBook that scheduled it; the swap waits for it to quit.
        public var processID: Int32
        public var backupDate: Date

        public init(processID: Int32, backupDate: Date) {
            self.processID = processID
            self.backupDate = backupDate
        }
    }

    /// The result of a restore or a library deletion, shown once after launch.
    public enum Outcome: Equatable {
        case restored(backupDate: Date, previous: URL)
        case failed(String)
        /// A new, empty library replaced the deleted one.
        case deleted
        case deleteFailed(String)
    }

    /// Unpacks a backup next to the library and checks that its files are
    /// intact and that this BenchBook can open its database. Returns what it holds.
    public static func prepare(_ archive: URL, for location: LibraryLocation) async throws -> BackupManifest {
        try await LoggedOperation.run("Prepare restore", .restore, details: LibraryBackup.describe) {
            let staging = stagingURL(for: location)
            try? FileManager.default.removeItem(at: staging)
            do {
                let manifest = try await BlockingWork.run {
                    try LibraryBackup.unpack(archive, into: staging)
                }
                let store = staging.appending(path: LibraryBackup.storeName)
                try checkOpens(store, manifest: manifest)
                // A backup made while syncing holds what Core Data knew about
                // iCloud's copy. The restored library starts over with iCloud
                // instead (#113).
                try await BlockingWork.run { try ICloudReplace.forgetICloud(storeURL: store) }
                return manifest
            } catch {
                try? FileManager.default.removeItem(at: staging)
                throw error
            }
        }
    }

    /// Opens the backup's database as the app would, which also upgrades
    /// one from an older BenchBook.
    private static func checkOpens(_ storeURL: URL, manifest: BackupManifest) throws {
        do {
            let container = try PersistenceController.makeContainer(
                configuration: ModelConfiguration(schema: PersistenceController.schema, url: storeURL, cloudKitDatabase: .none)
            )
            _ = try ModelContext(container).fetchCount(FetchDescriptor<Project>())
        } catch {
            if manifest.appVersion.compare(Bundle.main.shortVersion, options: .numeric) == .orderedDescending {
                throw LibraryBackupError.newerFormat
            }
            throw RestoreError(message: String(localized: "BenchBook couldn't open the backup's database: \(error.localizedDescription)", bundle: #bundle))
        }
    }

    /// Restores the prepared backup at the next launch.
    public static func schedule(_ manifest: BackupManifest, for location: LibraryLocation) throws {
        let pending = Pending(processID: ProcessInfo.processInfo.processIdentifier, backupDate: manifest.createdAt)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(pending).write(to: pendingURL(for: location))
        Logger.restore.notice("Restore scheduled for the next launch, by process \(pending.processID, privacy: .public)")
    }

    /// Forgets a prepared backup that won't be restored.
    public static func discard(for location: LibraryLocation) {
        Logger.restore.notice("Prepared restore discarded")
        try? FileManager.default.removeItem(at: stagingURL(for: location))
    }

    /// At launch, before the library opens: swaps in a scheduled backup.
    /// The current library is kept beside it, or left as it was if the swap fails.
    public static func finishPending(for location: LibraryLocation) -> Outcome? {
        let fileManager = FileManager.default
        let staging = stagingURL(for: location)
        guard fileManager.fileExists(atPath: staging.path) else { return nil }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: pendingURL(for: location)),
              let pending = try? decoder.decode(Pending.self, from: data)
        else {
            // Unpacked but never confirmed, e.g. BenchBook quit while asking.
            Logger.restore.notice("Removed a prepared restore that was never confirmed")
            try? fileManager.removeItem(at: staging)
            return nil
        }

        // Never swap under a BenchBook that still has the library open; try again next launch.
        let operation = LoggedOperation("Finish restore", .restore)
        guard waitForExit(of: pending.processID) else {
            operation.fail(RestoreError(message: "Process \(pending.processID) is still running"))
            return .failed(String(localized: "Another BenchBook was still open, so the backup hasn't been restored yet. Quit BenchBook and open it again to finish.", bundle: #bundle))
        }
        defer { try? fileManager.removeItem(at: staging) }
        let previous = previousLibraryURL(for: location, on: .now)
        do {
            try LibraryBackup.swap(location, withUnpacked: staging, keepingCurrentIn: previous)
            ICloudReplace.setRestored(true, location)
            operation.finish()
            return .restored(backupDate: pending.backupDate, previous: previous)
        } catch {
            operation.fail(error)
            // Only if the undo left it empty; otherwise it holds the library.
            if (try? fileManager.contentsOfDirectory(atPath: previous.path))?.isEmpty == true {
                try? fileManager.removeItem(at: previous)
            }
            return .failed(String(localized: "The backup couldn't be restored, so your library hasn't been changed. \(error.localizedDescription)", bundle: #bundle))
        }
    }

    /// Libraries kept from before a restore, newest first.
    public static func previousLibraries(for location: LibraryLocation) -> [URL] {
        let folder = location.storeURL.deletingLastPathComponent()
        let prefix = previousLibraryPrefix(for: location)
        let contents = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return contents
            .filter { $0.lastPathComponent.hasPrefix(prefix) }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    // MARK: Locations

    /// e.g. …/Application Support/BenchBook Restore, beside the store.
    public static func stagingURL(for location: LibraryLocation) -> URL {
        location.storeURL.deletingLastPathComponent()
            .appending(path: "\(storeBaseName(location)) Restore", directoryHint: .isDirectory)
    }

    private static func pendingURL(for location: LibraryLocation) -> URL {
        stagingURL(for: location).appending(path: "pending.json")
    }

    /// e.g. "BenchBook Before Restore 2026-11-10 15.30.12".
    public static func previousLibraryURL(for location: LibraryLocation, on date: Date) -> URL {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return location.storeURL.deletingLastPathComponent()
            .appending(path: previousLibraryPrefix(for: location) + formatter.string(from: date), directoryHint: .isDirectory)
    }

    private static func previousLibraryPrefix(for location: LibraryLocation) -> String {
        "\(storeBaseName(location)) Before Restore "
    }

    private static func storeBaseName(_ location: LibraryLocation) -> String {
        location.storeURL.deletingPathExtension().lastPathComponent
    }

    /// False if it's still running after 30 seconds.
    public nonisolated static func waitForExit(of processID: Int32) -> Bool {
        guard processID != ProcessInfo.processInfo.processIdentifier else { return true }
        let deadline = Date.now.addingTimeInterval(30)
        while isRunning(processID) {
            guard Date.now < deadline else { return false }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return true
    }

    /// The sandbox refuses to signal other processes, so `kill` fails with
    /// EPERM for one that's still running. Only ESRCH means it has gone.
    public nonisolated static func isRunning(_ processID: Int32) -> Bool {
        kill(processID, 0) == 0 || errno == EPERM
    }
}

public struct RestoreError: LocalizedError, Sendable {
    public let message: String

    public init(message: String) {
        self.message = message
    }
    public var errorDescription: String? { message }
}

/// The result of a restore, shown in the first window once.
@Observable
public final class RestoreNotice {
    public private(set) var outcome: LibraryRestore.Outcome?

    public init(_ outcome: LibraryRestore.Outcome?) {
        self.outcome = outcome
    }

    public func dismiss() {
        outcome = nil
    }
}

extension Bundle {
    /// e.g. "1.1.0".
    public nonisolated var shortVersion: String {
        object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }
}
