import BenchBookCore
import CloudKit
import Foundation
import OSLog
import SQLite3

/// A library restored from a backup and iCloud's library can't simply be
/// synced together (#113): iCloud's would bring back everything the restore
/// undid. So a restore makes the library new to iCloud, and turning sync on
/// afterwards offers to replace iCloud's library with it.
public enum ICloudReplace {
    /// The record zone Core Data keeps a synced library in.
    public static let zoneName = "com.apple.coredata.cloudkit.zone"

    // MARK: Forgetting iCloud

    /// Clears what Core Data keeps in a store about its iCloud records: its
    /// tables, named `ANSCK…`, of change tokens and record names. The store's
    /// own data is untouched. Opened with sync afterwards, the store is
    /// treated as one that never synced: everything in it is uploaded, and
    /// nothing iCloud did before (such as deleting the library there) is
    /// applied to it. Call only while nothing has the store open.
    public nonisolated static func forgetICloud(storeURL: URL) throws {
        var database: OpaquePointer?
        guard sqlite3_open_v2(storeURL.path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else {
            let message = database.map { String(cString: sqlite3_errmsg($0)) } ?? "can't open"
            sqlite3_close(database)
            throw LibraryBackupError.snapshotFailed(message)
        }
        defer { sqlite3_close(database) }
        sqlite3_busy_timeout(database, 10_000)

        let tables = try names(of: "SELECT name FROM sqlite_master WHERE type = 'table' AND name LIKE 'ANSCK%'", in: database)
        guard !tables.isEmpty else { return }
        var statements = ["BEGIN IMMEDIATE"]
        statements += tables.map { "DELETE FROM \"\($0)\"" }
        statements.append("COMMIT")
        for statement in statements {
            guard sqlite3_exec(database, statement, nil, nil, nil) == SQLITE_OK else {
                let message = String(cString: sqlite3_errmsg(database))
                sqlite3_exec(database, "ROLLBACK", nil, nil, nil)
                throw LibraryBackupError.snapshotFailed(message)
            }
        }
        // Fold the change into the store itself, so it moves as one file.
        sqlite3_exec(database, "PRAGMA wal_checkpoint(TRUNCATE)", nil, nil, nil)
        Logger.sync.notice("Cleared the library's iCloud records from \(tables.count, privacy: .public) tables")
    }

    private nonisolated static func names(of query: String, in database: OpaquePointer?) throws -> [String] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, query, -1, &statement, nil) == SQLITE_OK else {
            throw LibraryBackupError.snapshotFailed(String(cString: sqlite3_errmsg(database)))
        }
        defer { sqlite3_finalize(statement) }
        var names: [String] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            if let text = sqlite3_column_text(statement, 0) { names.append(String(cString: text)) }
        }
        return names
    }

    // MARK: Remembering a restore

    /// Whether the library at `location` was restored from a backup and
    /// hasn't synced since. Kept per store, so a test library's restore
    /// isn't the real library's.
    public static func wasRestored(_ location: LibraryLocation, in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: restoredKey(location))
    }

    public static func setRestored(_ restored: Bool, _ location: LibraryLocation, in defaults: UserDefaults = .standard) {
        if restored {
            defaults.set(true, forKey: restoredKey(location))
        } else {
            defaults.removeObject(forKey: restoredKey(location))
        }
    }

    private static func restoredKey(_ location: LibraryLocation) -> String {
        "libraryRestored.\(location.storeURL.lastPathComponent)"
    }

    // MARK: Replacing iCloud's library

    /// Deletes the library in iCloud, so this Mac's is uploaded in its place.
    /// Other Macs see the deletion, empty their library and download this
    /// one. Succeeds if iCloud holds no library.
    public static func deleteICloudLibrary(containerID: String = PersistenceController.iCloudContainerID) async throws {
        try await LoggedOperation.run("Delete the library in iCloud", .sync) {
            let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName)
            do {
                _ = try await CKContainer(identifier: containerID).privateCloudDatabase.deleteRecordZone(withID: zoneID)
            } catch let error as CKError where error.code == .zoneNotFound {
                return
            }
        }
    }
}
