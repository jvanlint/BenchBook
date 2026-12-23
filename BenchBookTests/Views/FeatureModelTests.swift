import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData
import Testing
@testable import BenchBook

/// Settings › Library and Backup, without the views.
@MainActor
struct LibraryMaintenanceModelTests {
    let folder: TemporaryFolder
    let location: LibraryLocation
    let container: ModelContainer
    let suite: TemporaryDefaults
    var defaults: UserDefaults { suite.defaults }
    let relaunches = Relaunches()

    /// Records relaunches; fails them when `error` is set.
    final class Relaunches {
        var count = 0
        var error: Error?
    }

    init() throws {
        folder = try TemporaryFolder()
        suite = try TemporaryDefaults()
        location = LibraryLocation(
            storeURL: folder.url.appending(path: "BenchBook.store"),
            libraryURL: folder.url.appending(path: "Library", directoryHint: .isDirectory)
        )
        container = try PersistenceController.makeContainer(
            configuration: ModelConfiguration(schema: PersistenceController.schema, url: location.storeURL, cloudKitDatabase: .none)
        )
        _ = Fixtures.makeProject("F-16C", in: container.mainContext)
    }

    private func makeModel() -> LibraryMaintenanceModel {
        let relaunches = relaunches
        return LibraryMaintenanceModel(
            context: container.mainContext, library: AssetLibrary(rootURL: location.libraryURL), thumbnails: nil,
            location: location, defaults: defaults, appVersion: "1.0.0"
        ) { onFailure in
            relaunches.count += 1
            if let error = relaunches.error { onFailure(error) }
        }
    }

    private var deletionIsScheduled: Bool {
        FileManager.default.fileExists(atPath: LibraryDeletion.pendingURL(for: location).path)
    }

    @Test func backsUpChecksThenDeletes() async throws {
        let model = makeModel()
        #expect(model.withoutBackupMessage.hasPrefix("There's no backup"))
        let backup = folder.file("Before Delete.benchbookbackup")

        await model.backUpAndDelete(to: backup)

        #expect(model.errorMessage == nil)
        #expect(try LibraryBackup.verify(backup).counts.projects == 1)
        #expect(deletionIsScheduled)
        #expect(relaunches.count == 1)
        #expect(model.deletionStep == "Reopening BenchBook…")
        #expect(AppSettings.lastBackup(in: defaults) != nil)
        #expect(model.lastBackup != nil)
    }

    @Test func aFailedBackupDeletesNothing() async {
        let model = makeModel()
        await model.backUpAndDelete(to: folder.url.appending(path: "Missing Folder/Backup.benchbookbackup"))

        #expect(model.errorMessage?.hasPrefix("The backup didn't finish, so your library hasn't been deleted.") == true)
        #expect(deletionIsScheduled == false)
        #expect(relaunches.count == 0)
        #expect(model.deletionStep == nil)
        #expect(model.lastBackup == nil)
    }

    @Test func aFailedRelaunchCancelsTheDeletion() {
        relaunches.error = CocoaError(.executableNotLoadable)
        let model = makeModel()
        model.deleteAndReopen()

        #expect(relaunches.count == 1)
        #expect(deletionIsScheduled == false)
        #expect(model.deletionStep == nil)
        #expect(model.errorMessage?.contains("so your library hasn't been deleted") == true)
    }

    @Test func restoresOnlyWhenConfirmed() async throws {
        let model = makeModel()
        let backup = folder.file("Backup.benchbookbackup")
        await model.backUp(to: backup)
        #expect(model.backupStatus?.hasPrefix("Backed up 1 project, 0 references") == true)
        #expect(model.isBusy == false)

        await model.prepareRestore(from: backup)
        #expect(model.restoreCandidate?.counts.projects == 1)
        #expect(model.restoreMessage(for: try #require(model.restoreCandidate)).contains("with 1 project and 0 references"))
        model.cancelRestore()
        #expect(model.restoreCandidate == nil)
        #expect(FileManager.default.fileExists(atPath: LibraryRestore.stagingURL(for: location).path) == false)
        #expect(relaunches.count == 0)

        await model.prepareRestore(from: backup)
        model.confirmRestore()
        #expect(model.restoreCandidate == nil)
        #expect(relaunches.count == 1)
        #expect(model.errorMessage == nil)
    }

    @Test func refusesABackupThatIsNotOne() async throws {
        let model = makeModel()
        let notABackup = try Fixtures.writeText("hello", to: folder.file("Notes.benchbookbackup"))
        await model.prepareRestore(from: notABackup)
        #expect(model.restoreCandidate == nil)
        #expect(model.errorMessage != nil)
        #expect(model.isCheckingBackup == false)
    }

    @Test func summarisesWhatDeletingRemoves() async {
        let model = makeModel()
        let kit = Kit(brand: "Tamiya", name: "F-16C", scale: "1:48", number: "61098")
        container.mainContext.insert(kit)
        try? container.mainContext.save()
        await model.measure()
        #expect(model.deletionSummary.hasPrefix("This removes:\n• 1 project\n• 1 kit\n\n"))
        #expect(model.deletionSummary.hasSuffix("Not backed up yet. This can't be undone."))
    }

    @Test func reportsCleanUp() async {
        let model = makeModel()
        await model.cleanUp()
        #expect(model.maintenanceStatus == "Nothing to clean up.")
        #expect(model.usage != nil)
    }
}

/// Importing the CSV files the user chooses in the catalogues.
@MainActor
struct CatalogueImportTests {
    @Test func importsAKitExportIntoAnotherLibrary() throws {
        let folder = try TemporaryFolder()
        let source = try Fixtures.makeInMemoryContainer()
        let kit = Kit(brand: "Tamiya", name: "F-16C Block 50", scale: "1:48", number: "61098")
        source.mainContext.insert(kit)
        let csv = try Fixtures.writeText(KitCSVExporter.csv(KitCSVExporter.rows(for: [kit])), to: folder.file("kits.csv"))

        let target = try Fixtures.makeInMemoryContainer()
        let report = CatalogueImport(context: target.mainContext).kitsReport(from: csv)
        #expect(report.title == "Added 1 Kit")
        #expect(try target.mainContext.fetchCount(FetchDescriptor<Kit>()) == 1)

        let again = CatalogueImport(context: target.mainContext).kitsReport(from: csv)
        #expect(again.title == "No Kits Added")
        #expect(again.message == "Already in your catalogue: 1.")
    }

    @Test func importsAPaintExport() throws {
        let folder = try TemporaryFolder()
        let source = try Fixtures.makeInMemoryContainer()
        var draft = PaintDraft()
        draft.brand = "Tamiya"
        draft.code = "XF-1"
        draft.name = "Flat Black"
        let paint = try PaintService(context: source.mainContext).createPaint(from: draft)
        let csv = try Fixtures.writeText(PaintCSVExporter.csv(PaintCSVExporter.rows(for: [paint])), to: folder.file("paints.csv"))

        let target = try Fixtures.makeInMemoryContainer()
        let report = CatalogueImport(context: target.mainContext).paintsReport(from: csv)
        #expect(report.title == "Imported Paints")
        #expect(report.message == "1 new paint added.\n0 paints in your catalogue updated.")
    }

    @Test func reportsAFileItCannotRead() throws {
        let folder = try TemporaryFolder()
        let context = try Fixtures.makeInMemoryContainer().mainContext
        let missing = folder.file("missing.csv")
        #expect(CatalogueImport(context: context).kitsReport(from: missing).title == "Couldn't Import Kits")
        #expect(CatalogueImport(context: context).paintsReport(from: missing).title == "Couldn't Import Paints")
        #expect(CatalogueImport(context: context).scalematesPaintsReport(from: missing).title == "Couldn't Import Paints")
    }

    @Test func describesAScalematesPaintImport() {
        var summary = ScalematesPaintImporter.Summary()
        summary.markedOwned = 11
        summary.added = 1
        #expect(summary.title == "12 Paints Marked Owned, 1 Added")
        #expect(summary.message == "11 paints marked owned.\n1 new paint added, marked owned.")
        summary.added = 0
        #expect(summary.title == "11 Paints Marked Owned")
    }
}

/// Exporting and importing project files, without the views.
@MainActor
struct ProjectTransferModelTests {
    @Test func exportsThenImportsAndAsksBeforeReplacing() async throws {
        let folder = try TemporaryFolder()
        let container = try Fixtures.makeInMemoryContainer()
        let library = AssetLibrary(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
        let model = ProjectTransferModel(
            context: container.mainContext, library: library, appVersion: "1.0.0",
            staging: folder.url.appending(path: "Staging", directoryHint: .isDirectory)
        )
        var imported: [UUID] = []
        var replaced: [String] = []
        model.didImport = { imported.append($0) }
        model.willReplace = { replaced.append($0.name) }

        let project = Fixtures.makeProject("F-16C", in: container.mainContext)
        let file = folder.file("F-16C.benchbookproject")
        await model.export(project, includePersonalDetails: false, to: file)
        #expect(model.notice?.title == "Project Exported")
        #expect(model.notice?.file == file)
        #expect(model.isWorking == false)

        // The same project is already here, so it asks.
        await model.open(file)
        #expect(model.existingName == "F-16C")
        #expect(imported.isEmpty)
        model.finishImport(.replace)
        await model.remainingImport?.value
        #expect(replaced == ["F-16C"])
        #expect(imported == [project.id])
        #expect(model.notice?.title == "Project Imported")
        #expect(model.notice?.message == "“F-16C” has 0 references, 0 build photos and 0 aftermarket parts.")
        #expect(model.existingName == nil)

        // Cancelling imports nothing.
        await model.open(file)
        model.cancelImport()
        #expect(imported.count == 1)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<Project>()) == 1)
    }

    @Test func reportsAFileThatIsNotAProject() async throws {
        let folder = try TemporaryFolder()
        let container = try Fixtures.makeInMemoryContainer()
        let model = ProjectTransferModel(
            context: container.mainContext, library: AssetLibrary(rootURL: folder.url),
            staging: folder.url.appending(path: "Staging", directoryHint: .isDirectory)
        )
        await model.open(try Fixtures.writeText("hello", to: folder.file("Notes.benchbookproject")))
        #expect(model.notice?.title == "Couldn't Import Project")
        #expect(model.existingName == nil)
        #expect(model.isWorking == false)
    }

    @Test func importsSeveralFilesAndSaysWhatFailed() async throws {
        let folder = try TemporaryFolder()
        let container = try Fixtures.makeInMemoryContainer()
        let model = ProjectTransferModel(
            context: container.mainContext, library: AssetLibrary(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory)),
            appVersion: "1.0.0", staging: folder.url.appending(path: "Staging", directoryHint: .isDirectory)
        )
        var imported: [UUID] = []
        model.didImport = { imported.append($0) }

        let first = Fixtures.makeProject("F-16C", in: container.mainContext)
        let second = Fixtures.makeProject("Spitfire", in: container.mainContext)
        let firstFile = folder.file("F-16C.benchbookproject")
        let secondFile = folder.file("Spitfire.benchbookproject")
        await model.export(first, includePersonalDetails: false, to: firstFile)
        await model.export(second, includePersonalDetails: false, to: secondFile)
        container.mainContext.delete(first)
        container.mainContext.delete(second)
        try container.mainContext.save()
        let bad = try Fixtures.writeText("hello", to: folder.file("Notes.benchbookproject"))

        // A bad file is skipped without undoing the others.
        model.notice = nil
        await model.open([firstFile, bad, secondFile])
        #expect(model.existingName == nil)
        #expect(model.progress == nil)
        #expect(model.isWorking == false)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<Project>()) == 2)
        #expect(imported == [first.id])
        #expect(model.notice?.title == "Projects Imported")
        let message = try #require(model.notice?.message)
        #expect(message.hasPrefix("“F-16C” has 0 references, 0 build photos and 0 aftermarket parts.\n“Spitfire” has 0 references"))
        #expect(message.contains("Couldn't import:\n“Notes.benchbookproject”: "))
    }

    @Test func asksAboutEachProjectAlreadyThereOrOnceForTheRest() async throws {
        let folder = try TemporaryFolder()
        let container = try Fixtures.makeInMemoryContainer()
        let model = ProjectTransferModel(
            context: container.mainContext, library: AssetLibrary(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory)),
            appVersion: "1.0.0", staging: folder.url.appending(path: "Staging", directoryHint: .isDirectory)
        )
        let files = ["A", "B", "C"].map { name in
            let file = folder.file("\(name).benchbookproject")
            return (Fixtures.makeProject(name, in: container.mainContext), file)
        }
        for (project, file) in files {
            await model.export(project, includePersonalDetails: false, to: file)
        }
        let urls = files.map(\.1)
        func projectNames() throws -> [String] {
            try container.mainContext.fetch(FetchDescriptor<Project>()).map(\.name).sorted()
        }

        // One at a time: Skip, then Keep Both, then Cancel stops.
        model.notice = nil
        await model.open(urls)
        #expect(model.isImportingSeveral)
        #expect(model.existingName == "A")
        #expect(model.hasMoreFiles)
        model.finishImport(.skip)
        await model.remainingImport?.value
        #expect(model.existingName == "B")
        model.finishImport(.keepBoth)
        await model.remainingImport?.value
        #expect(model.existingName == "C")
        #expect(model.hasMoreFiles == false)
        model.cancelImport()
        #expect(model.existingName == nil)
        #expect(try projectNames() == ["A", "B", "B Copy", "C"])
        #expect(model.notice?.title == "Projects Imported")
        #expect(model.notice?.message.hasSuffix("Skipped: A") == true)

        // "Do this for the rest": asked once.
        model.notice = nil
        await model.open(urls)
        #expect(model.existingName == "A")
        model.appliesToRest = true
        model.finishImport(.keepBoth)
        await model.remainingImport?.value
        #expect(model.existingName == nil)
        #expect(try projectNames() == ["A", "A Copy", "B", "B Copy", "B Copy", "C", "C Copy"])
        #expect(model.appliesToRest == false)

        // Skipping every file says nothing.
        model.notice = nil
        await model.open(urls)
        model.appliesToRest = true
        model.finishImport(.skip)
        await model.remainingImport?.value
        #expect(model.notice == nil)
    }
}
