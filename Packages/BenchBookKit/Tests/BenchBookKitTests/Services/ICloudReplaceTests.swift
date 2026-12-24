import BenchBookCore
import BenchBookModel
import BenchBookServices
import Foundation
import SQLite3
import SwiftData
import Testing

/// A restored library starting over with iCloud (#113).
@MainActor
@Suite(.issue(113))
struct ICloudReplaceTests {
    /// A store holding one project, plus the kind of table Core Data keeps
    /// its iCloud records in, with a row in it.
    private func makeSyncedStore(at storeURL: URL) throws {
        let container = try PersistenceController.makeContainer(
            configuration: ModelConfiguration(schema: PersistenceController.schema, url: storeURL, cloudKitDatabase: .none)
        )
        container.mainContext.insert(Project(name: "Spitfire"))
        try container.mainContext.save()
        try sql(storeURL, """
            CREATE TABLE ANSCKRECORDMETADATA (Z_PK INTEGER PRIMARY KEY, ZCKRECORDNAME VARCHAR);
            INSERT INTO ANSCKRECORDMETADATA (ZCKRECORDNAME) VALUES ('old-record');
            CREATE TABLE ANSCKMETADATAENTRY (Z_PK INTEGER PRIMARY KEY, ZKEY VARCHAR);
            INSERT INTO ANSCKMETADATAENTRY (ZKEY) VALUES ('serverChangeToken');
            """)
    }

    private func sql(_ storeURL: URL, _ statements: String) throws {
        var database: OpaquePointer?
        defer { sqlite3_close(database) }
        try #require(sqlite3_open(storeURL.path, &database) == SQLITE_OK)
        try #require(sqlite3_exec(database, statements, nil, nil, nil) == SQLITE_OK)
    }

    private func count(_ table: String, in storeURL: URL) throws -> Int {
        var database: OpaquePointer?
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement); sqlite3_close(database) }
        try #require(sqlite3_open(storeURL.path, &database) == SQLITE_OK)
        try #require(sqlite3_prepare_v2(database, "SELECT count(*) FROM \(table)", -1, &statement, nil) == SQLITE_OK)
        try #require(sqlite3_step(statement) == SQLITE_ROW)
        return Int(sqlite3_column_int(statement, 0))
    }

    @Test func forgettingICloudClearsItsRecordsAndKeepsTheLibrary() throws {
        let folder = try TemporaryFolder()
        let storeURL = folder.file("Library.store")
        try makeSyncedStore(at: storeURL)

        try ICloudReplace.forgetICloud(storeURL: storeURL)

        #expect(try count("ANSCKRECORDMETADATA", in: storeURL) == 0)
        #expect(try count("ANSCKMETADATAENTRY", in: storeURL) == 0)
        let container = try PersistenceController.makeContainer(
            configuration: ModelConfiguration(schema: PersistenceController.schema, url: storeURL, cloudKitDatabase: .none)
        )
        #expect(try container.mainContext.fetch(FetchDescriptor<Project>()).map(\.name) == ["Spitfire"])
    }

    @Test func forgettingICloudLeavesAStoreThatNeverSyncedAsItWas() throws {
        let folder = try TemporaryFolder()
        let storeURL = folder.file("Library.store")
        let container = try PersistenceController.makeContainer(
            configuration: ModelConfiguration(schema: PersistenceController.schema, url: storeURL, cloudKitDatabase: .none)
        )
        container.mainContext.insert(Project(name: "Cobra"))
        try container.mainContext.save()

        try ICloudReplace.forgetICloud(storeURL: storeURL)

        #expect(try container.mainContext.fetchCount(FetchDescriptor<Project>()) == 1)
    }

    @Test func aRestoreIsRememberedPerLibrary() throws {
        let defaults = try #require(UserDefaults(suiteName: "ICloudReplaceTests-\(UUID().uuidString)"))
        let folder = try TemporaryFolder()
        let real = LibraryLocation(storeURL: folder.file("BenchBook.store"), libraryURL: folder.file("Library"))
        let test = LibraryLocation(storeURL: folder.file("SyncTest.store"), libraryURL: folder.file("SyncTest Library"))

        ICloudReplace.setRestored(true, test, in: defaults)

        #expect(ICloudReplace.wasRestored(test, in: defaults))
        #expect(!ICloudReplace.wasRestored(real, in: defaults))
        ICloudReplace.setRestored(false, test, in: defaults)
        #expect(!ICloudReplace.wasRestored(test, in: defaults))
    }

    @Test func aTestLibraryHasItsOwnSyncSetting() {
        #expect(AppSettings.syncsWithICloudKey(forStore: nil) == AppSettings.syncsWithICloudKey)
        #expect(AppSettings.syncsWithICloudKey(forStore: "SyncTest") != AppSettings.syncsWithICloudKey)
    }
}
