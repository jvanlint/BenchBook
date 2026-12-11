import BenchBookModel
import BenchBookServices
import CoreData
import Foundation
import SwiftData
import Testing
@testable import BenchBook

/// Deleting the library at launch, before it opens.
@Suite(.issue(52))
@MainActor
struct LibraryDeletionTests {
    let folder: TemporaryFolder
    let location: LibraryLocation

    init() throws {
        folder = try TemporaryFolder()
        location = LibraryLocation(
            storeURL: folder.url.appending(path: "BenchBook.store"),
            libraryURL: folder.url.appending(path: "Library", directoryHint: .isDirectory)
        )
    }

    private var keptFromRestore: URL {
        folder.url.appending(path: "BenchBook Before Restore 2026-11-10 15.30.12", directoryHint: .isDirectory)
    }

    /// A library with a project and a saved file, and a library kept from a restore.
    private func makeLibrary() throws {
        let container = try PersistenceController.makeContainer(
            configuration: ModelConfiguration(schema: PersistenceController.schema, url: location.storeURL)
        )
        _ = Fixtures.makeProject("F-16C", in: container.mainContext)
        try container.mainContext.save()
        let originals = location.libraryURL.appending(path: "Originals", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: originals, withIntermediateDirectories: true)
        try Data("image".utf8).write(to: originals.appending(path: "a.jpg"))
        try FileManager.default.createDirectory(at: keptFromRestore, withIntermediateDirectories: true)
    }

    private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    @Test func nothingHappensUnlessScheduled() throws {
        try makeLibrary()
        #expect(LibraryDeletion.finishPending(for: location) == nil)
        #expect(exists(location.storeURL))
        #expect(exists(location.libraryURL))
    }

    @Test func aScheduledDeletionLeavesANewEmptyLibrary() throws {
        try makeLibrary()
        try LibraryDeletion.schedule(for: location, processID: 1)

        let outcome = LibraryDeletion.finishPending(for: location) { _ in true }
        #expect(outcome == .deleted)
        // A complete, empty store is already in place, so nothing else can make one.
        #expect(exists(location.storeURL))
        #expect(exists(LibraryDeletion.freshURL(for: location)) == false)
        #expect(exists(location.libraryURL) == false)
        #expect(exists(LibraryDeletion.pendingURL(for: location)) == false)
        // Kept aside until the new library has opened.
        #expect(exists(LibraryDeletion.asideURL(for: location).appending(path: "BenchBook.store")))

        let container = try PersistenceController.makeContainer(
            configuration: ModelConfiguration(schema: PersistenceController.schema, url: location.storeURL)
        )
        #expect(try container.mainContext.fetchCount(FetchDescriptor<Project>()) == 0)
        let meta = try NSPersistentStoreCoordinator.metadataForPersistentStore(type: .sqlite, at: location.storeURL)
        #expect((meta[NSStoreModelVersionHashesKey] as? [String: Data])?.count == CurrentSchema.models.count)
        LibraryDeletion.removeDeletedLibrary(for: location)
        #expect(exists(LibraryDeletion.asideURL(for: location)) == false)
        #expect(exists(keptFromRestore))
    }

    /// The BenchBook that asked is still running: wait for the next launch.
    @Test func anOpenLibraryIsNeverDeleted() throws {
        try makeLibrary()
        try LibraryDeletion.schedule(for: location, processID: 1)

        let outcome = LibraryDeletion.finishPending(for: location) { _ in false }
        guard case .deleteFailed = outcome else {
            Issue.record("Expected deleteFailed, got \(String(describing: outcome))")
            return
        }
        #expect(exists(location.storeURL))
        #expect(exists(location.libraryURL.appending(path: "Originals/a.jpg")))
        #expect(exists(LibraryDeletion.pendingURL(for: location)))
    }

    @Test func aCancelledDeletionDoesNothing() throws {
        try makeLibrary()
        try LibraryDeletion.schedule(for: location, processID: 1)
        LibraryDeletion.cancel(for: location)
        #expect(LibraryDeletion.finishPending(for: location) { _ in true } == nil)
        #expect(exists(location.storeURL))
    }
}

@MainActor
struct LibraryDeletionSafetyTests {
    let folder: TemporaryFolder
    let location: LibraryLocation

    /// As in the app: the store is in the app group's folder, the files in the app's own.
    init() throws {
        folder = try TemporaryFolder()
        let filesFolder = folder.url.appending(path: "App Container", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: filesFolder, withIntermediateDirectories: true)
        location = LibraryLocation(
            storeURL: folder.url.appending(path: "BenchBook.store"),
            libraryURL: filesFolder.appending(path: "Library", directoryHint: .isDirectory)
        )
        try Data("old store".utf8).write(to: location.storeURL)
        try FileManager.default.createDirectory(at: location.libraryURL, withIntermediateDirectories: true)
        try Data("image".utf8).write(to: location.libraryURL.appending(path: "a.jpg"))
    }

    /// The sandbox can't signal other processes; that mustn't read as "quit".
    @Test func aProcessTheSandboxCantSignalStillCountsAsRunning() {
        #expect(LibraryRestore.isRunning(1))
        #expect(LibraryRestore.isRunning(ProcessInfo.processInfo.processIdentifier))
        #expect(LibraryRestore.isRunning(Int32.max) == false)
    }

    /// If the new library won't open, the deleted one comes back, and what
    /// was in the way is kept, not deleted.
    @Test func aDeletedLibraryIsPutBackIfTheNewOneWontOpen() throws {
        try LibraryDeletion.schedule(for: location, processID: 1)
        #expect(LibraryDeletion.finishPending(for: location) { _ in true } == .deleted)
        try Data("broken".utf8).write(to: location.storeURL)

        try LibraryDeletion.putBack(for: location)
        #expect(try String(contentsOf: location.storeURL, encoding: .utf8) == "old store")
        #expect(FileManager.default.fileExists(atPath: location.libraryURL.appending(path: "a.jpg").path))
        #expect(LibraryDeletion.hasDeletedLibrary(for: location) == false)
        let kept = try FileManager.default.contentsOfDirectory(atPath: folder.url.path)
            .first { $0.hasPrefix("BenchBook Not Opened ") }
        let notOpened = try #require(kept)
        #expect(try String(contentsOf: folder.url.appending(path: "\(notOpened)/BenchBook.store"), encoding: .utf8) == "broken")
    }

    @Test func anEarlierDeletedLibraryIsNeverOverwritten() throws {
        let earlier = LibraryDeletion.asideURL(for: location)
        try FileManager.default.createDirectory(at: earlier, withIntermediateDirectories: true)
        try Data("earlier".utf8).write(to: earlier.appending(path: "BenchBook.store"))
        try LibraryDeletion.schedule(for: location, processID: 1)

        guard case .deleteFailed = LibraryDeletion.finishPending(for: location, waitForExit: { _ in true }) else {
            Issue.record("Expected deleteFailed")
            return
        }
        #expect(try String(contentsOf: earlier.appending(path: "BenchBook.store"), encoding: .utf8) == "earlier")
        #expect(try String(contentsOf: location.storeURL, encoding: .utf8) == "old store")
    }
}
