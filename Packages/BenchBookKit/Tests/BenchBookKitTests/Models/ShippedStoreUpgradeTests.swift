import BenchBookModel
import BenchBookServices
import CoreData
import CryptoKit
import Foundation
import SQLite3
import SwiftData
import Testing

/// Libraries made by the code of each release that shipped a new schema,
/// opened by today's app. Made-up data; see Fixtures/Stores/README.md.
///
/// | Store | Made by | Schema |
/// |---|---|---|
/// | Schema1.store | BenchBook 1.0.0 | 1 |
/// | Schema6.store | BenchBook 1.3.0 (1.1.0 to 1.3.0 use schema 6) | 6 |
/// | Schema7.store | BenchBook 1.5.0 (1.4.0 and 1.5.0 use schema 7) | 7 |
/// | Schema8.store | BenchBook 1.7.5 (1.6.0 to 1.7.5 use schema 8) | 8 |
/// | Schema9.store | BenchBook 1.8.0 | 9 |
/// | Schema10.store | BenchBook 1.9.0 | 10 |
@MainActor
@Suite(.tags(.slow), .issue(79))
struct ShippedStoreUpgradeTests {
    nonisolated static let stores = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Fixtures/Stores", directoryHint: .isDirectory)

    let folder: TemporaryFolder

    init() throws {
        folder = try TemporaryFolder()
    }

    /// Fixed ids the stores were made with.
    static func id(_ n: Int) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", n))!
    }

    /// Copies a fixture store, then opens it as the app does: the upgrade
    /// copy first, then the container with the migration plan. Checks the
    /// copy is the store as it was, and still opens in its own schema.
    /// `upgrades` is false for a store already in today's schema: then no
    /// copy is made.
    private func open<OldProject: PersistentModel>(_ name: String, shippedIn schema: any VersionedSchema.Type,
                                                  projects: OldProject.Type, upgrades: Bool = true) throws -> ModelContext {
        let fixture = Self.stores.appending(path: "\(name).store")
        let store = folder.file("BenchBook.store")
        try FileManager.default.copyItem(at: fixture, to: store)

        let copy = try LibraryUpgradeCopy.makeIfNeeded(
            storeURL: store, models: CurrentSchema.models, version: CurrentSchema.versionIdentifier
        )
        if upgrades {
            let copy = try #require(copy)
            #expect(try Data(contentsOf: copy) == Data(contentsOf: fixture))
            let oldSchema = Schema(versionedSchema: schema)
            let old = try ModelContainer(for: oldSchema, configurations: ModelConfiguration(schema: oldSchema, url: copy))
            #expect(try ModelContext(old).fetchCount(FetchDescriptor<OldProject>()) > 0)
        } else {
            #expect(copy == nil)
        }

        let container = try PersistenceController.makeContainer(
            configuration: ModelConfiguration(schema: PersistenceController.schema, url: store)
        )
        #expect(try LibraryUpgradeCopy.needsUpgrade(storeURL: store, models: CurrentSchema.models) == false)
        return ModelContext(container)
    }

    private func fetch<T: PersistentModel>(_ type: T.Type, _ n: Int, in context: ModelContext) throws -> T
    where T: Identifiable, T.ID == UUID {
        let id = Self.id(n)
        return try #require(try context.fetch(FetchDescriptor<T>()).first { $0.id == id })
    }

    // MARK: Shipped stores

    /// Every upgrade from 1 to today, in one go.
    @Test func upgradesALibraryFrom1_0() throws {
        let context = try open("Schema1", shippedIn: BenchBookSchemaV1.self, projects: BenchBookSchemaV1.Project.self)

        // Schema 4: kit details move into the notes, and no kits are made.
        #expect(try fetch(Project.self, 1, in: context).notes == "Prime first.\n\nKit: Example Kits · 48-001 · 1:48")
        #expect(try fetch(Project.self, 2, in: context).notes == nil)
        #expect(try context.fetchCount(FetchDescriptor<Kit>()) == 0)

        // Schema 5: standards split into a system and a code.
        let black = try fetch(Paint.self, 50, in: context)
        #expect(black.standardSystemRaw == "fs595" && black.standardCode == "37038")
        #expect(black.isOwned && black.isMix == false && black.swatchHex == "#1C1C1C")
        #expect(try fetch(Paint.self, 52, in: context).standardSystemRaw == "multiple")
        #expect(try fetch(Paint.self, 53, in: context).standardSystemRaw == "custom")
        #expect(try fetch(Paint.self, 53, in: context).standardCode == "Like the box art")
        let upper = try fetch(ProjectPaint.self, 60, in: context)
        #expect(upper.standardSystemRaw == "fs595" && upper.standard == "36270" && upper.selectedPaint?.id == black.id)
        let wheels = try fetch(ProjectPaint.self, 61, in: context)
        #expect(wheels.standardSystemRaw == "ral" && wheels.standard == "7016" && wheels.selectedPaint == nil)

        // Schema 7: old material types become Other with that material.
        let seat = try fetch(AftermarketItem.self, 70, in: context)
        #expect(seat.typeRaw == "other" && seat.materialRaw == "resin" && seat.productNumber == "ER-480")
        let decals = try fetch(AftermarketItem.self, 71, in: context)
        #expect(decals.typeRaw == "decals" && decals.materialRaw == nil)

        // Everything else as it was.
        let image = try fetch(Reference.self, 20, in: context)
        #expect(image.asset?.id == Self.id(10) && image.note == "Darker than the instructions.")
        #expect(image.tagLinks.first?.tag?.name == "Cockpit" && image.tagLinks.first?.tag?.colorName == "blue")
        #expect(image.markups.first?.text == "Seat")
        let video = try fetch(Reference.self, 21, in: context)
        #expect(video.videoDurationSeconds == 612.5 && video.videoChannel == "Example Channel")
        #expect(video.videoMoments.first?.offsetSeconds == 95.25)
        #expect(try fetch(Reference.self, 22, in: context).text == "Pre-shade, then mottle.")
        #expect(try fetch(Project.self, 1, in: context).createdAt == Date(timeIntervalSince1970: 1_762_086_400.25))
        #expect(try context.fetchCount(FetchDescriptor<BuildPhoto>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<EntrySheet>()) == 0)
    }

    @Test func upgradesALibraryFrom1_3() throws {
        let context = try open("Schema6", shippedIn: BenchBookSchemaV6.self, projects: BenchBookSchemaV6.Project.self)
        try checkKitsPhotosAndPaints(context)
        // Schema 7: an old material type becomes Other with that material.
        let frame = try fetch(AftermarketItem.self, 70, in: context)
        #expect(frame.typeRaw == "other" && frame.materialRaw == "photoEtch")
        #expect(try fetch(AftermarketItem.self, 71, in: context).materialRaw == nil)
        #expect(try context.fetchCount(FetchDescriptor<EntrySheet>()) == 0)
    }

    @Test func upgradesALibraryFrom1_5() throws {
        let context = try open("Schema7", shippedIn: BenchBookSchemaV7.self, projects: BenchBookSchemaV7.Project.self)
        try checkKitsPhotosAndPaints(context)
        let frame = try fetch(AftermarketItem.self, 70, in: context)
        #expect(frame.typeRaw == "detailSet" && frame.materialRaw == "photoEtch")
        #expect(try context.fetchCount(FetchDescriptor<EntrySheet>()) == 0)
    }

    @Test func upgradesALibraryFrom1_7() throws {
        let context = try open("Schema8", shippedIn: BenchBookSchemaV8.self, projects: BenchBookSchemaV8.Project.self)
        try checkKitsPhotosAndPaints(context)
        try checkEntrySheet(context)
        // Schema 9: no project starts as a favourite.
        #expect(try fetch(Project.self, 1, in: context).isFavorite == false)
        try checkReadyForICloud(context)
    }

    @Test func upgradesALibraryFrom1_8() throws {
        let context = try open("Schema9", shippedIn: BenchBookSchemaV9.self, projects: BenchBookSchemaV9.Project.self)
        try checkKitsPhotosAndPaints(context)
        try checkEntrySheet(context)
        #expect(try fetch(Project.self, 1, in: context).isFavorite)
        try checkReadyForICloud(context)
    }

    /// Schema 10, as 1.9.0 left it, with an oval (#108) on the build photo.
    @Test func opensALibraryFrom1_9() throws {
        let context = try open("Schema10", shippedIn: BenchBookSchemaV10.self, projects: BenchBookSchemaV10.Project.self)
        try checkKitsPhotosAndPaints(context)
        try checkEntrySheet(context)
        #expect(try fetch(Project.self, 1, in: context).isFavorite)
        try checkReadyForICloud(context)
        let oval = try fetch(Markup.self, 110, in: context)
        #expect(oval.shape == .oval && oval.kindRaw == "ellipse" && oval.text == "Seam to fill")
        #expect(oval.buildPhoto?.id == Self.id(90))
        #expect((oval.x, oval.y, oval.width, oval.height) == (0.25, 0.3, 0.2, 0.2))
        // Schema 11 (#116): sorted by date added, newest first, as before.
        let project = try fetch(Project.self, 1, in: context)
        #expect(project.referenceSort == .dateAdded && project.referenceSortAscending == nil)
        #expect(project.references.allSatisfy { $0.sortIndex == nil })
    }

    /// The entry sheet 1.7.5 made, as it was.
    private func checkEntrySheet(_ context: ModelContext) throws {
        let sheet = try fetch(EntrySheet.self, 100, in: context)
        #expect(sheet.project?.id == Self.id(1) && sheet.modelName == "Sample Trainer, 1:48")
        #expect(sheet.entryClassRaw == "outOfBox" && sheet.category == "Jets 1:48" && sheet.entryNumber == "117")
        #expect(sheet.entrantName == "Sam Example" && sheet.workDone == "" && sheet.isBuiltOutOfBox)
        #expect(sheet.showsProjectPhoto == false && sheet.mentionsInstructions == false)
        let item = try #require(sheet.items.first)
        #expect(sheet.items.count == 1 && item.id == Self.id(101))
        #expect(item.buildPhoto?.id == Self.id(90) && item.caption == "Before paint" && item.position == 0)
        #expect(item.buildPhoto?.entrySheetItems.map(\.id) == [Self.id(101)])
    }

    /// Schema 10 (#111): renamed lists keep their records, and no file's
    /// bytes are copied into the store by the upgrade.
    private func checkReadyForICloud(_ context: ModelContext) throws {
        let project = try fetch(Project.self, 1, in: context)
        #expect(project.storedKits?.map(\.id) == [Self.id(80)])
        #expect(project.storedBuildPhotos?.map(\.id) == [Self.id(90)])
        #expect(try context.fetch(FetchDescriptor<ManagedAsset>()).allSatisfy { $0.data == nil })
    }

    /// A 1.5 library gains schema 8's indexes as it upgrades (#74).
    @Test(.issue(74)) func upgradingAddsTheIndexes() throws {
        let context = try open("Schema7", shippedIn: BenchBookSchemaV7.self, projects: BenchBookSchemaV7.Project.self)
        try context.save()
        let indexes = try Self.indexedColumns(in: folder.file("BenchBook.store"))
        #expect(indexes.contains("ZPAINT.ZIDENTITYKEY"))
        #expect(indexes.contains("ZREFERENCE.ZKINDRAW"))
    }

    /// "TABLE.COLUMN" for each column an index of the store starts with.
    private static func indexedColumns(in store: URL) throws -> Set<String> {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        try #require(sqlite3_open_v2(store.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK)
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        let query = "SELECT m.tbl_name, i.name FROM sqlite_master m, pragma_index_info(m.name) i WHERE m.type = 'index' AND i.seqno = 0"
        try #require(sqlite3_prepare_v2(db, query, -1, &statement, nil) == SQLITE_OK)
        var columns = Set<String>()
        while sqlite3_step(statement) == SQLITE_ROW {
            columns.insert(String(cString: sqlite3_column_text(statement, 0)) + "." + String(cString: sqlite3_column_text(statement, 1)))
        }
        return columns
    }

    /// What the schema 6 and 7 stores have in common.
    private func checkKitsPhotosAndPaints(_ context: ModelContext) throws {
        let project = try fetch(Project.self, 1, in: context)
        #expect(project.notes == "Prime first.")
        #expect(project.projectPhotoID == Self.id(90))
        let kit = try fetch(Kit.self, 80, in: context)
        #expect(kit.project?.id == project.id && kit.pricePaid == Decimal(string: "42.50") && kit.statusRaw == "wip")
        #expect(try fetch(Kit.self, 81, in: context).project == nil)

        let photo = try fetch(BuildPhoto.self, 90, in: context)
        #expect(photo.asset?.id == Self.id(10) && photo.stageRaw == "wip" && photo.notes == "First coat")
        #expect(photo.tagLinks.first?.tag?.name == "Progress")
        #expect(photo.markups.first?.text == "Fix seam")

        let black = try fetch(Paint.self, 50, in: context)
        #expect(black.standardSystemRaw == "fs595" && black.standardCode == "37038")
        #expect(black.matchRaw == "closest" && black.typeRaw == "waterAcrylic" && black.isOwned)
        let grey = try fetch(Paint.self, 54, in: context)
        #expect(grey.isMix)
        #expect(grey.recipe.sorted { $0.position < $1.position }.map(\.parts) == [3, 1])
        #expect(grey.recipe.sorted { $0.position < $1.position }.map { $0.paint?.id } == [Self.id(52), Self.id(50)])
        let row = try fetch(ProjectPaint.self, 60, in: context)
        #expect(row.selectedPaint?.id == grey.id && row.notes == "Check against the box art.")
    }

    // MARK: Every schema

    /// An empty library in each schema, including those that never shipped,
    /// opens with today's app.
    @Test(arguments: 1...11)
    func opensAnEmptyLibraryFromSchema(_ version: Int) throws {
        let schemaType = BenchBookMigrationPlan.schemas[version - 1]
        #expect(schemaType.versionIdentifier == Schema.Version(version, 0, 0))
        let schema = Schema(versionedSchema: schemaType)
        let store = folder.file("BenchBook.store")
        do {
            _ = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: store))
        }
        let context = ModelContext(try PersistenceController.makeContainer(
            configuration: ModelConfiguration(schema: PersistenceController.schema, url: store)
        ))
        #expect(try context.fetchCount(FetchDescriptor<Project>()) == 0)
    }

    /// Schema 5 never shipped, but every stage after it still has to work.
    @Test func upgradesALibraryFromSchema5() throws {
        let schema = Schema(versionedSchema: BenchBookSchemaV5.self)
        let store = folder.file("BenchBook.store")
        do {
            let context = ModelContext(try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: store)))
            let project = BenchBookSchemaV5.Project(id: Self.id(1), name: "Sample")
            context.insert(project)
            context.insert(BenchBookSchemaV5.AftermarketItem(id: Self.id(70), project: project, productName: "Barrel",
                                                             typeRaw: "metal", statusRaw: "inStash"))
            try context.save()
        }
        let context = ModelContext(try PersistenceController.makeContainer(
            configuration: ModelConfiguration(schema: PersistenceController.schema, url: store)
        ))
        let barrel = try fetch(AftermarketItem.self, 70, in: context)
        #expect(barrel.typeRaw == "other" && barrel.materialRaw == "metal")
    }

    // MARK: Frozen schemas

    /// SwiftData matches a library to a schema by its entities' version
    /// hashes, so a schema whose hashes change can no longer open the
    /// libraries made with it. These are the hashes the schemas had when
    /// they were released (2 to 5 inside 1.1.0). Never change them: undo the
    /// schema change instead. When a release ships a new schema, add it here.
    static let shippedHashes: [Int: String] = [
        1: "005b80e54d459b4c",
        2: "c4556393fa097fda",
        3: "843a6ada30c92d3c",
        4: "49a96799a4379ec8",
        5: "96c9a5f1ab1ab61c",
        6: "06fdb3ae64219aa3",
        7: "03f9a357c8bbdd4b",
        8: "ab3048aa4f6c6bbe",
        9: "c7bc18bc3065e591",
        10: "14d1d411855b942b",
    ]

    /// Each shipped schema still matches the libraries its release made.
    @Test(arguments: [(1, "Schema1"), (6, "Schema6"), (7, "Schema7"), (8, "Schema8"), (9, "Schema9"), (10, "Schema10")])
    func shippedSchemaMatchesItsStore(_ version: Int, _ name: String) throws {
        let schemaType = BenchBookMigrationPlan.schemas[version - 1]
        let model = try #require(NSManagedObjectModel.makeManagedObjectModel(for: schemaType.models))
        let metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(
            type: .sqlite, at: Self.stores.appending(path: "\(name).store")
        )
        #expect(model.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata))
    }

    @Test(arguments: 1...10)
    func shippedSchemaHasNotChanged(_ version: Int) throws {
        let schemaType = BenchBookMigrationPlan.schemas[version - 1]
        let model = try #require(NSManagedObjectModel.makeManagedObjectModel(for: schemaType.models))
        let text = model.entityVersionHashesByName.sorted { $0.key < $1.key }
            .map { "\($0.key):\($0.value.base64EncodedString())" }.joined(separator: "\n")
        let hash = SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined().prefix(16)
        #expect(String(hash) == Self.shippedHashes[version], "Schema \(version) has changed since it shipped")
    }
}
