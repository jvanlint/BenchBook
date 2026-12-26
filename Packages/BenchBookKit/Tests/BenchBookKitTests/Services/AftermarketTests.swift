import BenchBookCore
import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData
import Testing

struct AftermarketDraftTests {
    @Test func readsProductPages() {
        var draft = AftermarketDraft()
        #expect(draft.hasValidURL)  // optional
        #expect(draft.parsedURL == nil)

        draft.productURL = "  hannants.co.uk/product/GAL48012 "
        #expect(draft.parsedURL == URL(string: "https://hannants.co.uk/product/GAL48012"))
        draft.productURL = "http://example.com"
        #expect(draft.parsedURL == URL(string: "http://example.com"))
        draft.productURL = "decals for the F-16"
        #expect(draft.hasValidURL == false)
        draft.productURL = "ftp://example.com/file"
        #expect(draft.hasValidURL == false)
    }

    @Test(.issue(119)) func newPartsForAProjectFitItsFirstKit() throws {
        let container = try Fixtures.makeInMemoryContainer()
        let project = Fixtures.makeProject("F-16", in: container.mainContext)
        #expect(AftermarketDraft(project: project).scale == "")
        #expect(AftermarketDraft(project: project).fits == "")
        let kit = Kit(brand: "Tamiya", name: "F-16CJ", scale: "1:48")
        container.mainContext.insert(kit)
        kit.project = project
        let draft = AftermarketDraft(project: project)
        #expect(draft.scale == "1:48" && draft.fits == "Tamiya F-16CJ")
        #expect(draft.isOwned && draft.status == .bnib)
    }
}

@MainActor
struct AftermarketServiceTests {
    let container: ModelContainer
    let folder: TemporaryFolder
    var context: ModelContext { container.mainContext }
    var library: AssetLibrary { AssetLibrary(rootURL: folder.url) }
    var service: AftermarketService { AftermarketService(context: context, library: library) }

    init() throws {
        container = try Fixtures.makeInMemoryContainer()
        folder = try TemporaryFolder()
    }

    private func draft(_ name: String, by manufacturer: String = "", type: AftermarketType,
                       material: AftermarketMaterial? = nil, owned: Bool = true, status: KitStatus = .bnib,
                       scale: String = "", fits: String = "") -> AftermarketDraft {
        var draft = AftermarketDraft()
        draft.productName = name
        draft.manufacturer = manufacturer
        draft.type = type
        draft.material = material
        draft.isOwned = owned
        draft.status = status
        draft.scale = scale
        draft.fits = fits
        return draft
    }

    private func fileCount(_ subfolder: String) -> Int {
        (try? FileManager.default.contentsOfDirectory(atPath: folder.url.appending(path: subfolder).path).count) ?? 0
    }

    /// The acceptance examples from the requirements.
    @Test func recordsDecalsAndThreeDPrintedParts() throws {
        let project = Fixtures.makeProject("F-16C", in: context)
        let decals = try service.create(from: draft(
            "  50th Anniversary 2015 ", by: "Galaxy Models", type: .decals, material: .resin, status: .wip,
            scale: "48", fits: " Tamiya F-16C "
        ), in: project)
        try service.create(from: draft("FOD cover", type: .other, material: .printed3D, owned: false), in: project)

        #expect(decals.displayName == "Galaxy Models 50th Anniversary 2015")
        #expect(decals.type == .decals && decals.typeName == "Decals")
        // Decals have no material.
        #expect(decals.materialRaw == nil)
        #expect(decals.scale == "1:48" && decals.fits == "Tamiya F-16C")
        #expect(decals.status == .wip && decals.isOwned)
        #expect(project.sortedAftermarketItems.map(\.productName) == ["50th Anniversary 2015", "FOD cover"])
        #expect(project.sortedAftermarketItems.last?.materialName == "3D printed")
        #expect(project.sortedAftermarketItems.last?.isNeeded == true)
        #expect(context.hasChanges == false)
    }

    @Test func validatesAndUpdates() throws {
        #expect(throws: AftermarketError.blankName) {
            try service.create(from: draft("  ", type: .interior, material: .resin))
        }
        var bad = draft("Cockpit", type: .interior, material: .resin)
        bad.productURL = "not a link"
        #expect(throws: AftermarketError.invalidURL) { try service.create(from: bad) }
        bad.productURL = ""
        bad.pricePaid = "lots"
        #expect(throws: KitError.invalidPrice) { try service.create(from: bad) }
        #expect(try context.fetchCount(FetchDescriptor<AftermarketItem>()) == 0)

        let item = try service.create(from: draft("Cockpit", by: "Aires", type: .interior, material: .resin))
        #expect(item.project == nil)
        var edited = AftermarketDraft(item: item)
        edited.productNumber = "4520"
        edited.productURL = "aires.cz/4520"
        edited.status = .opened
        edited.stars = 4
        edited.pricePaid = "24.50"
        edited.isForSale = true
        edited.salePrice = "20.00"
        try service.update(item, from: edited)
        #expect(item.productNumber == "4520")
        #expect(item.secondaryLine == "Aires · 4520")
        #expect(item.productURL == URL(string: "https://aires.cz/4520"))
        #expect(item.status == .opened && item.stars == 4)
        #expect(item.pricePaid == Decimal(string: "24.50") && item.isForSale && item.salePrice == 20)
        edited.productURL = "https://aires.cz/4520"
        #expect(AftermarketDraft(item: item) == edited)

        try service.setStatus(.built, for: [item])
        #expect(item.statusRaw == "built")
        try service.setOwned(false, for: [item])
        try service.markBought([item])
        #expect(item.isOwned && item.status == .bnib)
    }

    @Test(.issue(119)) func partsMoveBetweenProjectsAndStayInTheCatalogue() throws {
        let cobra = Fixtures.makeProject("Cobra", in: context)
        let tiger = Fixtures.makeProject("Tiger", in: context)
        try ProjectService(context: context).setStatus(.inProgress, for: tiger)
        let seats = try service.create(from: draft("Seats", type: .seats, material: .resin), in: cobra)
        let copy = try service.addCopy(of: seats)
        #expect(copy.project == nil && copy.productName == "Seats" && copy.materialRaw == "resin")

        cobra.updatedAt = .distantPast
        tiger.updatedAt = .distantPast
        try service.add([seats], to: tiger)
        #expect(seats.project === tiger)
        // Joining a project In Progress makes an owned part WIP, as for kits.
        #expect(seats.status == .wip)
        #expect(cobra.updatedAt > .distantPast && tiger.updatedAt > .distantPast)

        try service.remove([seats], from: tiger)
        #expect(seats.project == nil && tiger.aftermarketItems.isEmpty)

        // Completing a project makes its owned parts Built.
        try service.add([copy], to: cobra)
        try ProjectService(context: context).setStatus(.completed, for: cobra)
        #expect(copy.status == .built)

        // Deleting the project keeps its parts.
        try ProjectService(context: context).delete(cobra, library: library)
        #expect(copy.project == nil)
        #expect(try context.fetchCount(FetchDescriptor<AftermarketItem>()) == 2)
    }

    @Test(.issue(119)) func entrySheetsListPartsInUse() throws {
        let project = Fixtures.makeProject("F-16C", in: context)
        try service.create(from: draft("Seat", by: "Aires", type: .seats, material: .resin, status: .wip), in: project)
        try service.create(from: draft("Decals", by: "Galaxy", type: .decals, status: .built), in: project)
        try service.create(from: draft("Wheels", type: .wheels, status: .bnib), in: project)
        try service.create(from: draft("Pitot", type: .airframe, owned: false, status: .built), in: project)
        let lines = EntrySheetRules.suggestedWorkDone(for: project)
        #expect(lines.contains("Aires Seat · Seats, Resin"))
        #expect(lines.contains("Galaxy Decals · Decals"))
        #expect(!lines.contains("Wheels") && !lines.contains("Pitot"))
    }

    @Test func picturesAreStoredReplacedAndCleanedUp() async throws {
        let item = try service.create(from: draft("Seat", type: .seats, material: .resin))

        try await service.setImage(from: Fixtures.writePNG(to: folder.file("seat.png"), width: 40, height: 30), on: item)
        let first = try #require(item.imageAsset)
        #expect(first.pixelWidth == 40)
        #expect(fileCount("Originals") == 1)

        // Replacing removes the old file.
        try await service.setImage(from: Fixtures.writeJPEG(to: folder.file("seat.jpg")), on: item)
        #expect(item.imageAsset?.id != first.id)
        #expect(try context.fetchCount(FetchDescriptor<ManagedAsset>()) == 1)
        #expect(fileCount("Originals") == 1)

        // Cleanup at launch keeps pictures that are in use...
        try AssetCleanup(context: context, library: library).reconcileLibrary()
        #expect(try context.fetchCount(FetchDescriptor<ManagedAsset>()) == 1)
        #expect(fileCount("Originals") == 1)

        // ...a copy shares the picture, and deleting the last part removes it.
        let copy = try service.addCopy(of: item)
        try service.delete([item])
        #expect(fileCount("Originals") == 1)
        try service.delete([copy])
        #expect(try context.fetchCount(FetchDescriptor<ManagedAsset>()) == 0)
        #expect(fileCount("Originals") == 0)
    }

    @Test func removesPicturesAndRejectsOtherFiles() async throws {
        let item = try service.create(from: draft("Masks", type: .masks))

        let pdf = try Fixtures.writePDF(to: folder.file("instructions.pdf"))
        await #expect(throws: AftermarketError.notAnImage("instructions.pdf")) {
            try await service.setImage(from: pdf, on: item)
        }
        #expect(item.imageAsset == nil)

        try await service.setImage(from: Fixtures.writePNG(to: folder.file("masks.png")), on: item)
        try service.removeImage(from: item)
        #expect(item.imageAsset == nil)
        #expect(try context.fetchCount(FetchDescriptor<ManagedAsset>()) == 0)
        #expect(fileCount("Originals") == 0)
    }

    @Test func downloadsTheProductPagePicture() async throws {
        let web = StubWeb()
        web.add("https://shop.example.com/decals.jpg", try Data(contentsOf: Fixtures.writePNG(to: folder.file("d.png"), width: 600, height: 400)))
        web.add("https://shop.example.com/apple-touch-icon.png", try Data(contentsOf: Fixtures.writePNG(to: folder.file("i.png"), width: 180, height: 180)))
        web.add("https://shop.example.com/galaxy", contentType: "text/html", Data(#"<meta property="og:image" content="/decals.jpg">"#.utf8))
        web.add("https://shop.example.com/", contentType: "text/html", Data("<title>Only an icon</title>".utf8))

        let file = try await AftermarketService.downloadPageImage(
            from: URL(test: "https://shop.example.com/galaxy"), into: folder.file("download"), fetcher: web.pageFetcher
        )
        #expect(ItemProviderReader.isReadableImage(file))

        // A site icon isn't a picture of the product.
        await #expect(throws: AftermarketError.noPageImage) {
            try await AftermarketService.downloadPageImage(
                from: URL(test: "https://shop.example.com/other"), into: folder.file("download2"), fetcher: web.pageFetcher
            )
        }
    }

    @Test func searchFindsParts() throws {
        try service.create(from: draft("50th Anniversary 2015", by: "Galaxy Models", type: .decals, fits: "Tamiya F-16C"))
        try service.create(from: draft("FOD cover", type: .other, material: .printed3D, scale: "1:72"))

        let index = SearchIndex(context: context)
        #expect(index.search(SearchQuery(text: "galaxy decals")).records(AftermarketItem.self).map(\.productName) == ["50th Anniversary 2015"])
        #expect(index.search(SearchQuery(text: "3d printed")).records(AftermarketItem.self).map(\.productName) == ["FOD cover"])
        #expect(index.search(SearchQuery(text: "tamiya f-16c")).records(AftermarketItem.self).map(\.productName) == ["50th Anniversary 2015"])
        #expect(index.search(SearchQuery(text: "galaxy", tags: ["cockpit"])).records(AftermarketItem.self).isEmpty)
    }

    @Test func filters() throws {
        let project = Fixtures.makeProject("F-16C", in: context)
        let decals = try service.create(from: draft("Decals", by: "Galaxy", type: .decals, scale: "48"), in: project)
        let seat = try service.create(from: draft("Seat", by: "Aires", type: .seats, owned: false, scale: "72"), in: project)
        let spare = try service.create(from: draft("Wheels", by: "Aires", type: .wheels, status: .opened))
        let all = [decals, seat, spare]
        func shown(_ filter: AftermarketFilter) -> [String] { all.filter(filter.includes).map(\.productName) }
        #expect(shown(AftermarketFilter(brand: "aires")) == ["Seat", "Wheels"])
        #expect(shown(AftermarketFilter(type: .decals)) == ["Decals"])
        #expect(shown(AftermarketFilter(scale: "1:72")) == ["Seat"])
        #expect(shown(AftermarketFilter(status: .opened)) == ["Wheels"])
        #expect(shown(AftermarketFilter(ownership: .unallocated)) == ["Wheels"])
        #expect(shown(AftermarketFilter(ownership: .needed)) == ["Seat"])
    }
}

/// Moving project parts into the catalogue (#119).
@MainActor
@Suite(.issue(119))
struct AftermarketUpgradeTests {
    @Test func oldStatusesBecomeOwnedAndAKitStatus() {
        let cases: [(AftermarketOldStatus, Bool, KitStatus, String?, Bool)] = [
            (.considering, false, .bnib, nil, false),
            (.ordered, false, .bnib, "Ordered", false),
            (.inStash, true, .bnib, nil, false),
            (.using, true, .wip, nil, false),
            (.used, true, .built, nil, false),
            (.notUsing, true, .bnib, "Not used for Cobra", true),
        ]
        for (old, owned, status, note, leaves) in cases {
            let converted = AftermarketUpgrade.convert(status: old, scaleOrKit: nil, notes: nil, projectName: "Cobra")
            #expect(converted.isOwned == owned && converted.status == status, "\(old)")
            #expect(converted.notes == note && converted.leavesProject == leaves, "\(old)")
        }
        let kept = AftermarketUpgrade.convert(status: .ordered, scaleOrKit: nil, notes: " From Hannants ", projectName: nil)
        #expect(kept.notes == "From Hannants\nOrdered")
    }

    @Test func scaleOrKitSplitsIntoScaleAndFits() {
        let cases: [(String, String?, String?)] = [
            ("1:48, Tamiya F-16C", "1:48", "Tamiya F-16C"),
            ("48, Tamiya F-16C", "1:48", "Tamiya F-16C"),
            ("1/48 Tamiya F-16C", "1:48", "Tamiya F-16C"),
            ("1:72", "1:72", nil),
            ("72", "1:72", nil),
            ("Tamiya F-16C", nil, "Tamiya F-16C"),
            ("2 sets for the F-16", nil, "2 sets for the F-16"),
            ("HO", nil, "HO"),
            ("  ", nil, nil),
        ]
        for (text, scale, fits) in cases {
            let split = ScaleText.split(text)
            #expect(split.scale == scale && split.rest == fits, "\(text)")
        }
    }

    @Test func aSchemaTwelveLibraryIsConvertedWhenItOpens() throws {
        typealias Old = BenchBookSchemaV12
        let folder = try TemporaryFolder()
        let storeURL = folder.file("Library.store")
        do {
            let schema = Schema(versionedSchema: Old.self)
            let old = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: storeURL)])
            let project = Old.Project(name: "Cobra")
            old.mainContext.insert(project)
            for (name, status, fits) in [("Decals", "considering", "1:48, Tamiya F-16C"), ("Seat", "ordered", nil),
                                         ("Wheels", "inStash", "72"), ("Cockpit", "using", nil), ("Exhaust", "used", nil),
                                         ("Masks", "notUsing", "Tamiya F-16C")] {
                let item = Old.AftermarketItem(project: project, productName: name, typeRaw: "other", statusRaw: status)
                item.scaleCompatibility = fits
                item.updatedAt = Date(timeIntervalSince1970: 1_000)
                old.mainContext.insert(item)
            }
            try old.mainContext.save()
        }

        let container = try PersistenceController.makeContainer(
            configuration: ModelConfiguration(schema: PersistenceController.schema, url: storeURL)
        )
        let items = try container.mainContext.fetch(FetchDescriptor<AftermarketItem>())
        let byName = Dictionary(uniqueKeysWithValues: items.map { ($0.productName, $0) })
        #expect(byName["Decals"]?.isOwned == false && byName["Decals"]?.status == .bnib)
        #expect(byName["Decals"]?.scale == "1:48" && byName["Decals"]?.fits == "Tamiya F-16C")
        #expect(byName["Seat"]?.notes == "Ordered" && byName["Seat"]?.isOwned == false)
        #expect(byName["Wheels"]?.scale == "1:72" && byName["Wheels"]?.fits == nil && byName["Wheels"]?.isOwned == true)
        #expect(byName["Cockpit"]?.status == .wip && byName["Exhaust"]?.status == .built)
        #expect(byName["Masks"]?.project == nil && byName["Masks"]?.notes == "Not used for Cobra")
        #expect(byName["Masks"]?.fits == "Tamiya F-16C")
        #expect(items.filter { $0.project != nil }.count == 5)
        // Nobody edited them.
        #expect(items.allSatisfy { $0.updatedAt == Date(timeIntervalSince1970: 1_000) })
        // Opening again changes nothing.
        #expect(try AftermarketUpgrade.run(in: container.mainContext) == 0)
    }
}

/// One Scalemates file fills Kits and Aftermarket (#119).
@MainActor
@Suite(.issue(119))
struct AftermarketImportTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try Fixtures.makeInMemoryContainer()
    }

    @Test func scalematesRowsGoToKitsOrAftermarket() throws {
        let csv = """
        Scale,Title,Brand,Number,Type,Price,Link
        1:48,F-16C Fighting Falcon,Tamiya,61101,Static model kits,45,
        1:48,F-16C seatbelts STEEL,Eduard,FE1234,Detail and Conversion sets,12.50,
        1:48,F-16 resin cockpit,Aires,4520,Detail and Conversion sets,,
        1:48,Pitot tube,Master,AM-48-001,Detail and Conversion sets,,
        1:48,Wild Weasels,Two Bobs,48-200,Markings (Decals),,
        ,Modelling Guide,Osprey,,Books,,
        """
        let summary = try KitCSVImporter(context: context).importCSV(csv)
        #expect(summary.added == 1 && summary.partsAdded == 4)
        #expect(summary.skipped.map(\.type) == ["Books"])
        #expect(summary.title == "Imported Kits and Aftermarket Parts")

        let parts = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<AftermarketItem>()).map { ($0.productName, $0) })
        #expect(parts["F-16C seatbelts STEEL"]?.type == .seats)
        #expect(parts["F-16C seatbelts STEEL"]?.pricePaid == Decimal(string: "12.50"))
        #expect(parts["F-16 resin cockpit"]?.type == .interior && parts["F-16 resin cockpit"]?.material == .resin)
        #expect(parts["Pitot tube"]?.type == .airframe)
        #expect(parts["Wild Weasels"]?.type == .decals && parts["Wild Weasels"]?.materialRaw == nil)
        #expect(parts.values.allSatisfy { $0.isOwned && $0.status == .bnib && $0.scale == "1:48" && $0.project == nil })

        // Importing again doesn't add them twice.
        let again = try KitCSVImporter(context: context).importCSV(csv)
        #expect(again.added == 0 && again.partsAdded == 0 && again.partsUnchanged == 4)
        #expect(try context.fetchCount(FetchDescriptor<AftermarketItem>()) == 4)
    }

    @Test func benchBookExportsReadBackUnchanged() throws {
        let service = AftermarketService(context: context, library: AssetLibrary(rootURL: try TemporaryFolder().url))
        var draft = AftermarketDraft()
        draft.productName = "Seat, \"early\""
        draft.manufacturer = "Aires"
        draft.productNumber = "4520"
        draft.type = .decals3D
        draft.scale = "1:48"
        draft.fits = "Tamiya F-16C"
        draft.isOwned = true
        draft.status = .opened
        draft.stars = 3
        draft.pricePaid = "24.50"
        draft.isForSale = true
        draft.salePrice = "20.00"
        draft.notes = "Spare"
        let item = try service.create(from: draft)
        let csv = AftermarketCSVExporter.csv(AftermarketCSVExporter.rows(for: [item]), options: .init(includesNotes: true))
        #expect(csv.hasPrefix("BenchBook ID,Brand,Title,Scale,Number,Type,Part Type,Material,Fits,Price,Link,Owned,Status,Rating,For Sale,Sale Price,Notes\r\n"))
        #expect(csv.contains(",Aftermarket,3D decals,,Tamiya F-16C,24.50,,Yes,Opened,3,Yes,20.00,Spare"))

        // Read into an empty library, then back over the same part.
        let other = try Fixtures.makeInMemoryContainer()
        let added = try KitCSVImporter(context: other.mainContext).importCSV(csv)
        #expect(added.partsAdded == 1 && added.added == 0)
        let copy = try #require(try other.mainContext.fetch(FetchDescriptor<AftermarketItem>()).first)
        #expect(copy.id == item.id)
        #expect(AftermarketDraft(item: copy) == draft)
        let same = try KitCSVImporter(context: context).importCSV(csv)
        #expect(same.partsUnchanged == 1 && same.partsUpdated == 0)
    }

    /// A BenchBook file with an empty Part Type leaves a part's type alone,
    /// rather than guessing again from the title.
    @Test func anEmptyPartTypeInABenchBookFileKeepsTheType() throws {
        let item = AftermarketItem(productName: "Seat cushions", manufacturer: "Quinta", typeRaw: "interior")
        context.insert(item)
        try context.save()
        let csv = """
        BenchBook ID,Brand,Title,Type,Part Type,Notes
        \(item.id.uuidString),Quinta,Seat cushions,Aftermarket,,Soft
        ,Quinta,Pilot seat,Aftermarket,,
        """
        let summary = try KitCSVImporter(context: context).importCSV(csv)
        #expect(summary.partsUpdated == 1 && summary.partsAdded == 1)
        #expect(item.type == .interior && item.notes == "Soft")
        let added = try #require(try context.fetch(FetchDescriptor<AftermarketItem>()).first { $0.productName == "Pilot seat" })
        #expect(added.type == .detailSet)
    }

    @Test func titlesSuggestATypeAndMaterial() {
        let types: [(String, AftermarketType?)] = [
            ("F-16 ejection seat", .seats), ("Wheels (resin)", .wheels), ("Exhaust nozzle", .exhaust),
            ("Pitot tube and AOA probes", .airframe), ("Cockpit set", .interior), ("3D decals: instrument panel", .decals3D),
            ("Canopy", nil),
        ]
        for (title, type) in types { #expect(AftermarketType.guess(fromTitle: title) == type, "\(title)") }
        let materials: [(String, AftermarketMaterial?)] = [
            ("Seatbelts PE", .photoEtch), ("photo-etched set", .photoEtch), ("Resin cockpit", .resin),
            ("3D printed wheels", .printed3D), ("Brass barrel", .brass), ("Pedals", nil),
        ]
        for (title, material) in materials { #expect(AftermarketMaterial.guess(fromTitle: title) == material, "\(title)") }
    }
}

@MainActor
struct AftermarketMaterialTests {
    let container: ModelContainer
    let folder: TemporaryFolder
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try Fixtures.makeInMemoryContainer()
        folder = try TemporaryFolder()
    }

    /// The case from #50: resin wheels.
    @Test(.issue(50)) func aPartHasATypeAndAMaterial() throws {
        let service = AftermarketService(context: context, library: AssetLibrary(rootURL: folder.url))
        let project = Fixtures.makeProject("Tiger I", in: context)
        var draft = AftermarketDraft()
        draft.productName = "Road wheels"
        draft.type = .wheels
        draft.material = .resin
        let wheels = try service.create(from: draft, in: project)
        #expect(wheels.typeRaw == "wheels" && wheels.materialRaw == "resin")
        #expect(wheels.typeName == "Wheels" && wheels.materialName == "Resin")
        #expect(AftermarketDraft(item: wheels) == draft)

        draft.material = nil
        try service.update(wheels, from: draft)
        #expect(wheels.materialRaw == nil && wheels.materialName.isEmpty)
    }

    @Test(.issue(50)) func oldMaterialTypesBecomeOtherWithThatMaterial() {
        let cases: [(String, String?, String, String?)] = [
            ("resin", nil, "other", "resin"),
            ("photoEtch", nil, "other", "photoEtch"),
            ("printed3D", nil, "other", "printed3D"),
            ("metal", nil, "other", "metal"),
            ("wheels", nil, "wheels", nil),
            ("decals", nil, "decals", nil),
            ("other", nil, "other", nil),
            ("wheels", "resin", "wheels", "resin"),
            // A material already set means the type is a schema 7 one.
            ("resin", "brass", "resin", "brass"),
        ]
        for (type, material, wantType, wantMaterial) in cases {
            let split = AftermarketType.normalised(type: type, material: material)
            #expect(split.type == wantType && split.material == wantMaterial, "\(type), \(material ?? "nil")")
        }
    }

    @Test(.issue(50)) func unknownValuesFromANewerAppShowAsOther() {
        let project = Fixtures.makeProject("F-16C", in: context)
        let item = AftermarketItem(project: project, productName: "Pylons", typeRaw: "pylons",
                                   materialRaw: "carbon", statusRaw: "sold")
        context.insert(item)
        #expect(item.type == nil && item.typeName == "Other")
        #expect(item.material == nil && item.materialName == "Other")
        #expect(item.status == .bnib && item.statusRaw == "sold")
    }
}

@MainActor
struct AftermarketMaterialMigrationTests {
    private typealias Old = BenchBookSchemaV6

    @Test(.issue(50)) func schemaSixTypesAreSplitOnUpgrade() throws {
        let folder = try TemporaryFolder()
        let storeURL = folder.file("Library.store")
        let types = ["decals", "resin", "photoEtch", "printed3D", "masks", "metal", "wheels", "figures", "other"]
        do {
            let schema = Schema(versionedSchema: Old.self)
            let old = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: storeURL)])
            let project = Old.Project(name: "Cobra")
            old.mainContext.insert(project)
            for type in types {
                old.mainContext.insert(Old.AftermarketItem(project: project, productName: type, typeRaw: type,
                                                           statusRaw: "inStash"))
            }
            try old.mainContext.save()
        }

        let container = try PersistenceController.makeContainer(
            configuration: ModelConfiguration(schema: PersistenceController.schema, url: storeURL)
        )
        let items = try container.mainContext.fetch(FetchDescriptor<AftermarketItem>())
        let split = Dictionary(uniqueKeysWithValues: items.map { ($0.productName, "\($0.typeRaw)/\($0.materialRaw ?? "-")") })
        #expect(split == [
            "decals": "decals/-", "resin": "other/resin", "photoEtch": "other/photoEtch",
            "printed3D": "other/printed3D", "masks": "masks/-", "metal": "other/metal",
            "wheels": "wheels/-", "figures": "figures/-", "other": "other/-",
        ])
    }
}
