import BenchBookCore
import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData
import Testing
@testable import BenchBook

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

    @Test func newPartsStartWithTheProjectScale() throws {
        let container = try Fixtures.makeInMemoryContainer()
        let project = Fixtures.makeProject("F-16", in: container.mainContext)
        #expect(AftermarketDraft(project: project).scaleCompatibility == "")
        let kit = Kit(brand: "Tamiya", name: "F-16CJ", scale: "1:48")
        container.mainContext.insert(kit)
        kit.project = project
        #expect(AftermarketDraft(project: project).scaleCompatibility == "1:48")
        #expect(AftermarketDraft(project: project).status == .considering)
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
                       material: AftermarketMaterial? = nil,
                       status: AftermarketStatus, fits: String = "") -> AftermarketDraft {
        var draft = AftermarketDraft()
        draft.productName = name
        draft.manufacturer = manufacturer
        draft.type = type
        draft.material = material
        draft.status = status
        draft.scaleCompatibility = fits
        return draft
    }

    private func fileCount(_ subfolder: String) -> Int {
        (try? FileManager.default.contentsOfDirectory(atPath: folder.url.appending(path: subfolder).path).count) ?? 0
    }

    /// The acceptance examples from the requirements.
    @Test func recordsDecalsAndThreeDPrintedParts() throws {
        let project = Fixtures.makeProject("F-16C", in: context)
        let decals = try service.create(in: project, from: draft(
            "  50th Anniversary 2015 ", by: "Galaxy Models", type: .decals, status: .using, fits: "1:48"
        ))
        try service.create(in: project, from: draft("FOD cover", type: .other, material: .printed3D, status: .considering))

        #expect(decals.displayName == "Galaxy Models 50th Anniversary 2015")
        #expect(decals.type == .decals)
        #expect(decals.typeName == "Decals")
        #expect(decals.scaleCompatibility == "1:48")
        #expect(decals.status == .using)
        // Considering comes before Using.
        #expect(project.sortedAftermarketItems.map(\.productName) == ["FOD cover", "50th Anniversary 2015"])
        #expect(project.sortedAftermarketItems.first?.materialName == "3D printed")
        #expect(context.hasChanges == false)
    }

    @Test func validatesAndUpdates() throws {
        let project = Fixtures.makeProject("F-16C", in: context)
        #expect(throws: AftermarketError.blankName) {
            try service.create(in: project, from: draft("  ", type: .interior, material: .resin, status: .ordered))
        }
        var bad = draft("Cockpit", type: .interior, material: .resin, status: .ordered)
        bad.productURL = "not a link"
        #expect(throws: AftermarketError.invalidURL) { try service.create(in: project, from: bad) }
        #expect(project.aftermarketItems.isEmpty)

        let item = try service.create(in: project, from: draft("Cockpit", by: "Aires", type: .interior, material: .resin, status: .ordered))
        var edited = AftermarketDraft(item: item)
        edited.productNumber = "4520"
        edited.productURL = "aires.cz/4520"
        edited.status = .inStash
        try service.update(item, from: edited)
        #expect(item.productNumber == "4520")
        #expect(item.secondaryLine == "Aires · 4520")
        #expect(item.productURL == URL(string: "https://aires.cz/4520"))
        #expect(item.status == .inStash)

        try service.setStatus(.used, for: [item])
        #expect(item.statusRaw == "used")
    }

    @Test func picturesAreStoredReplacedAndCleanedUp() async throws {
        let project = Fixtures.makeProject("F-16C", in: context)
        let item = try service.create(in: project, from: draft("Seat", type: .seats, material: .resin, status: .inStash))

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

        // ...and deleting the part removes its picture.
        try service.delete([item])
        #expect(try context.fetchCount(FetchDescriptor<ManagedAsset>()) == 0)
        #expect(fileCount("Originals") == 0)
    }

    @Test func removesPicturesAndRejectsOtherFiles() async throws {
        let project = Fixtures.makeProject("F-16C", in: context)
        let item = try service.create(in: project, from: draft("Masks", type: .masks, status: .ordered))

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
        let project = Fixtures.makeProject("F-16C", in: context)
        try service.create(in: project, from: draft("50th Anniversary 2015", by: "Galaxy Models", type: .decals, status: .using))
        try service.create(in: project, from: draft("FOD cover", type: .other, material: .printed3D, status: .considering))

        let index = SearchIndex(context: context)
        #expect(index.search(SearchQuery(text: "galaxy decals")).records(AftermarketItem.self).map(\.productName) == ["50th Anniversary 2015"])
        #expect(index.search(SearchQuery(text: "3d printed")).records(AftermarketItem.self).map(\.productName) == ["FOD cover"])
        #expect(index.search(SearchQuery(text: "galaxy", tags: ["cockpit"])).records(AftermarketItem.self).isEmpty)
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
        let wheels = try service.create(in: project, from: draft)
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
                                   materialRaw: "carbon", statusRaw: "inStash")
        context.insert(item)
        #expect(item.type == nil && item.typeName == "Other")
        #expect(item.material == nil && item.materialName == "Other")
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
