import BenchBookCore
import BenchBookModel
import BenchBookServices
import CryptoKit
import Foundation
import SwiftData
import Testing

/// The shared sample files in spec/fixtures/format, which the Windows app's
/// tests read too, so a difference between the apps fails a test instead of
/// a user's import. Each schema version has its own set; see the README there.
@MainActor
@Suite(.tags(.slow), .issue(78))
struct FormatFixtureTests {
    nonisolated static let root = Fixtures.specFixtures.appending(path: "format", directoryHint: .isDirectory)

    /// The schema versions with a fixture set, oldest first.
    nonisolated static let versions: [String] = {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        return names.filter { $0.split(separator: ".").count == 3 }
            .sorted { $0.compare($1, options: .numeric) == .orderedAscending }
    }()

    static var currentVersion: String {
        let version = CurrentSchema.versionIdentifier
        return "\(version.major).\(version.minor).\(version.patch)"
    }

    let folder: TemporaryFolder
    var staging: URL { folder.url.appending(path: "Staging", directoryHint: .isDirectory) }

    init() throws {
        folder = try TemporaryFolder()
    }

    // MARK: Reading the fixtures

    @Test func theCurrentSchemaHasAFixtureSet() {
        #expect(Self.versions.contains(Self.currentVersion),
                "Add a fixture set for \(Self.currentVersion): see spec/fixtures/format/README.md")
    }

    @Test(arguments: versions)
    func readsTheProjectFile(_ version: String) throws {
        let set = Self.root.appending(path: version, directoryHint: .isDirectory)
        let file = try ProjectFile.open(set.appending(path: "project.benchbookproject"), staging: staging)
        defer { file.discard() }
        #expect(file.records.schemaVersion == version)
        #expect(file.manifest.schemaVersion == version)
        let expected = try Self.expectations(set.appending(path: "project.expected.json"))
        let mismatches = try Self.mismatches(file.records, expected)
        #expect(mismatches.isEmpty, "\(mismatches.joined(separator: "\n"))")

        let container = try Fixtures.makeInMemoryContainer()
        let library = AssetLibrary(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
        let summary = try ProjectImporter(context: container.mainContext, library: library).importProject(file, mode: .add)
        #expect(summary.projectID == file.project.id)
    }

    @Test(arguments: versions)
    func readsTheBackup(_ version: String) throws {
        let set = Self.root.appending(path: version, directoryHint: .isDirectory)
        let unpacked = folder.url.appending(path: "Backup", directoryHint: .isDirectory)
        let reader = try ZipArchive.Reader(set.appending(path: "backup.benchbookbackup"))
        try reader.extractAll(to: unpacked)

        let manifest = try LibraryRecords.decoder()
            .decode(Format2Manifest.self, from: Data(contentsOf: unpacked.appending(path: "manifest.json")))
        #expect(manifest.format == 2)
        #expect(manifest.schemaVersion == version)
        let listed = Set(manifest.files.map(\.path))
        let present = Set(reader.entries.filter { $0.isDirectory == false }.map(\.name)).subtracting(["manifest.json"])
        #expect(listed == present)
        for file in manifest.files {
            let url = unpacked.appending(path: file.path)
            #expect(try LibraryBackup.fileSize(url) == file.size, "\(file.path)")
            #expect(try LibraryBackup.sha256(of: url) == file.sha256, "\(file.path)")
        }

        let records = try LibraryRecords.decoder()
            .decode(LibraryRecords.self, from: Data(contentsOf: unpacked.appending(path: "library.json")))
        #expect(records.schemaVersion == version)
        #expect(manifest.counts == ["projects": records.projects.count, "references": records.references.count,
                                    "paints": records.paints.count])
        for asset in records.assets {
            #expect(listed.contains("Library/\(asset.originalRelativePath)"), "\(asset.originalRelativePath)")
        }
        let expected = try Self.expectations(set.appending(path: "backup.expected.json"))
        let mismatches = try Self.mismatches(records, expected)
        #expect(mismatches.isEmpty, "\(mismatches.joined(separator: "\n"))")
    }

    /// Importing the current set and exporting it again gives the same
    /// records and the same files. Only the manifest's `createdAt`,
    /// `appVersion` and `platform` may differ.
    @Test func theCurrentProjectFileRoundTrips() async throws {
        let set = Self.root.appending(path: Self.currentVersion, directoryHint: .isDirectory)
        let original = try ProjectFile.open(set.appending(path: "project.benchbookproject"), staging: staging)
        defer { original.discard() }

        let container = try Fixtures.makeInMemoryContainer()
        let library = AssetLibrary(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
        _ = try ProjectImporter(context: container.mainContext, library: library).importProject(original, mode: .add)
        let project = try #require(try container.mainContext.fetch(FetchDescriptor<Project>()).first)
        let package = try ProjectExporter(library: library).package(
            project, includePersonalDetails: original.manifest.includesPersonalDetails,
            appVersion: "0.0.0", schemaVersion: Self.currentVersion
        )
        let exported = folder.file("again.benchbookproject")
        try ProjectExporter.write(package, to: exported)
        let again = try ProjectFile.open(exported, staging: staging)
        defer { again.discard() }

        let encoder = LibraryRecords.encoder()
        #expect(try encoder.encode(again.records) == encoder.encode(original.records))
        #expect(again.manifest.files == original.manifest.files)
        #expect(again.manifest.counts == original.manifest.counts)
        #expect(again.manifest.includesPersonalDetails == original.manifest.includesPersonalDetails)
        let expected = try Self.expectations(set.appending(path: "project.expected.json"))
        let mismatches = try Self.mismatches(again.records, expected)
        #expect(mismatches.isEmpty, "\(mismatches.joined(separator: "\n"))")
    }

    // MARK: Expectations

    /// A format 2 backup's manifest.json. The Mac app doesn't write these yet.
    struct Format2Manifest: Decodable {
        var format: Int
        var createdAt: Date
        var appVersion: String
        var platform: String
        var schemaVersion: String
        var counts: [String: Int]
        var files: [BackupManifest.File]
    }

    static func expectations(_ url: URL) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }

    /// What differs between the records and an expected.json: the number of
    /// records in each table, and every field of the records it lists,
    /// including fields that should be left out.
    static func mismatches(_ records: LibraryRecords, _ expected: [String: Any]) throws -> [String] {
        let json = try #require(try JSONSerialization.jsonObject(with: LibraryRecords.encoder().encode(records)) as? [String: Any])
        let counts = try #require(expected["counts"] as? [String: Int])
        let checked = try #require(expected["records"] as? [String: [[String: Any]]])
        var problems: [String] = []
        if json["schemaVersion"] as? String != expected["schemaVersion"] as? String {
            problems.append("schemaVersion is \(json["schemaVersion"] ?? "missing")")
        }
        let tables = Set(json.keys).subtracting(["schemaVersion"]).union(counts.keys)
        for table in tables.sorted() {
            let rows = json[table] as? [[String: Any]] ?? []
            if rows.count != counts[table] ?? 0 {
                problems.append("\(table): \(rows.count) records, expected \(counts[table] ?? 0)")
            }
            for wanted in checked[table] ?? [] {
                guard let id = wanted["id"] as? String, let row = rows.first(where: { $0["id"] as? String == id }) else {
                    problems.append("\(table): no record \(wanted["id"] ?? "without an id")")
                    continue
                }
                for (field, value) in wanted.sorted(by: { $0.key < $1.key }) {
                    guard let actual = row[field] as? NSObject, actual.isEqual(value) else {
                        problems.append("\(table) \(id) \(field): \(row[field] ?? "missing"), expected \(value)")
                        continue
                    }
                }
                for field in Set(row.keys).subtracting(wanted.keys).sorted() {
                    problems.append("\(table) \(id) \(field): \(row[field] ?? ""), expected it left out")
                }
            }
        }
        return problems
    }

    // MARK: Writing a new set

    /// Writes a fixture set for the current schema into the folder named by
    /// BENCHBOOK_FORMAT_FIXTURES. Skipped otherwise. Run it once, when the
    /// schema changes, then copy the set into spec/fixtures/format and
    /// commit it. Never regenerate a set that has shipped.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["BENCHBOOK_FORMAT_FIXTURES"] != nil))
    func writeAFixtureSet() async throws {
        let output = URL(filePath: try #require(ProcessInfo.processInfo.environment["BENCHBOOK_FORMAT_FIXTURES"]),
                         directoryHint: .isDirectory)
            .appending(path: Self.currentVersion, directoryHint: .isDirectory)
        try #require(FileManager.default.fileExists(atPath: output.path) == false, "\(output.path) already exists")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

        let container = try Fixtures.makeInMemoryContainer()
        let library = AssetLibrary(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
        let sample = try await SampleLibrary.make(in: container.mainContext, library: library, folder: folder)

        // The project file.
        let package = try ProjectExporter(library: library).package(
            sample.project, includePersonalDetails: true, appVersion: "1.0.0", schemaVersion: Self.currentVersion
        )
        try ProjectExporter.write(package, to: output.appending(path: "project.benchbookproject"))
        try Self.writeExpectations(for: package.records, to: output.appending(path: "project.expected.json"))

        // The backup: the project, plus a kit, a paint and (from 13.0.0) an
        // aftermarket part that no project uses.
        // A backup keeps the favourite that the project file leaves out.
        var records = package.records
        records.projects[0].favorite = sample.project.isFavorite ? true : nil
        records.kits.append(KitRecord(
            id: sample.unusedKit.id, createdAt: sample.unusedKit.createdAt, updatedAt: sample.unusedKit.updatedAt,
            brand: sample.unusedKit.brand, name: sample.unusedKit.name, scale: sample.unusedKit.scale,
            number: sample.unusedKit.number, owned: sample.unusedKit.isOwned, status: sample.unusedKit.statusRaw,
            rating: nil, link: nil, pricePaid: nil, forSale: false, salePrice: nil, notes: nil,
            pictureAssetId: nil, projectId: nil
        ))
        let part = sample.unusedPart
        records.aftermarketItems.append(AftermarketItemRecord(
            id: part.id, createdAt: part.createdAt, updatedAt: part.updatedAt, productName: part.productName,
            manufacturer: part.manufacturer, type: part.typeRaw, material: part.materialRaw, status: part.statusRaw,
            scale: part.scale, owned: part.isOwned, forSale: false
        ))
        let paint = sample.unusedPaint
        records.paints.append(PaintRecord(
            id: paint.id, createdAt: paint.createdAt, updatedAt: paint.updatedAt, brand: paint.brand, range: paint.range,
            code: paint.code, name: paint.name, notes: nil, swatchHex: paint.swatchHex,
            standardSystem: paint.standardSystemRaw, standardCode: paint.standardCode, match: paint.matchRaw,
            type: paint.typeRaw, isMix: false, identityKey: paint.identityKey
        ))
        let owned = try #require(paint.ownership)
        records.ownedPaints.append(OwnedPaintRecord(id: owned.id, createdAt: owned.createdAt, updatedAt: owned.updatedAt,
                                                    paintId: paint.id))
        try Self.writeBackup(records, files: package.files, appVersion: "1.0.0",
                             to: output.appending(path: "backup.benchbookbackup"))
        try Self.writeExpectations(for: records, to: output.appending(path: "backup.expected.json"))
    }

    /// Counts for every table, and every record with every field.
    static func writeExpectations(for records: LibraryRecords, to url: URL) throws {
        let json = try #require(try JSONSerialization.jsonObject(with: LibraryRecords.encoder().encode(records)) as? [String: Any])
        var counts: [String: Int] = [:]
        var tables: [String: [[String: Any]]] = [:]
        for (table, value) in json {
            guard let rows = value as? [[String: Any]] else { continue }
            counts[table] = rows.count
            tables[table] = rows
        }
        let expected: [String: Any] = ["schemaVersion": records.schemaVersion, "counts": counts, "records": tables]
        try JSONSerialization.data(withJSONObject: expected, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            .write(to: url)
    }

    /// A format 2 backup, as spec/library-format.md describes it.
    static func writeBackup(_ records: LibraryRecords, files: [(path: String, source: URL)], appVersion: String,
                            to url: URL) throws {
        let json = try LibraryRecords.encoder().encode(records)
        var listed = [BackupManifest.File(path: "library.json", size: Int64(json.count),
                                          sha256: SHA256.hash(data: json).map { String(format: "%02x", $0) }.joined())]
        for file in files {
            listed.append(BackupManifest.File(path: file.path, size: try LibraryBackup.fileSize(file.source),
                                              sha256: try LibraryBackup.sha256(of: file.source)))
        }
        struct Manifest: Encodable {
            var format = 2
            var createdAt: Date
            var appVersion: String
            var platform = "mac"
            var schemaVersion: String
            var counts: [String: Int]
            var files: [BackupManifest.File]
        }
        let manifest = Manifest(
            createdAt: .now, appVersion: appVersion, schemaVersion: records.schemaVersion,
            counts: ["projects": records.projects.count, "references": records.references.count, "paints": records.paints.count],
            files: listed
        )
        let writer = try ZipArchive.Writer(creating: url)
        try writer.add("manifest.json", data: LibraryRecords.encoder().encode(manifest))
        try writer.add("library.json", data: json)
        for file in files {
            try writer.add(file.path, contentsOf: file.source)
        }
        try writer.finish()
    }
}

/// Made-up records with every table and nearly every field filled in, and
/// the details that are easy to get wrong: text beyond ASCII, money, an
/// empty field that's kept, mixes, and markups on images, PDFs and photos.
@MainActor
struct SampleLibrary {
    let project: Project
    let unusedKit: Kit
    let unusedPaint: Paint
    /// An aftermarket part no project uses, not owned yet (#119).
    let unusedPart: AftermarketItem

    static func make(in context: ModelContext, library: AssetLibrary, folder: TemporaryFolder) async throws -> SampleLibrary {
        let project = Fixtures.makeProject("Sample Jet — “Kestrel” Ⅱ", in: context)
        project.subject = "Single-seat trainer, 1:48"
        project.markingsScheme = "Grey camouflage, squadron 7"
        project.notes = "Made-up sample data for the format fixtures.\nSecond line: café, naïve, 日本語."
        project.statusRaw = ProjectStatus.inProgress.rawValue
        project.isFavorite = true

        // References: an image, a PDF, a webpage, a video, a note and a snippet.
        let importer = ReferenceImporter(context: context, library: library)
        let image = try Fixtures.writePNG(to: folder.file("cockpit détail.png"))
        _ = await importer.importItems(
            [.file(url: image, originalFilename: "cockpit détail.png", resourceURL: try URL(test: "https://example.com/cockpit.png"))],
            into: project, tags: ["Cockpit"]
        )
        let pdf = try Fixtures.writePDF(to: folder.file("manual.pdf"))
        _ = await importer.importItems([.file(url: pdf, originalFilename: "manual.pdf", resourceURL: nil)], into: project, tags: [])
        let imageReference = try #require(project.references.first { $0.kind == .image })
        imageReference.title = "Cockpit"
        imageReference.note = "Seat colour is darker than the instructions say."
        imageReference.sourcePageURL = try URL(test: "https://example.com/gallery")
        let pdfReference = try #require(project.references.first { $0.kind == .pdf })
        context.insert(Markup(reference: imageReference, pageIndex: 0, kindRaw: "note", colorName: "yellow",
                              x: 0.1, y: 0.2, width: 0.3, height: 0.1, text: "Ejection seat"))
        context.insert(Markup(reference: imageReference, pageIndex: 0, kindRaw: "arrow", colorName: "red",
                              x: 0.4, y: 0.4, width: 0.2, height: 0.2, points: [0.4, 0.4, 0.6, 0.6]))
        context.insert(Markup(reference: pdfReference, pageIndex: 0, kindRaw: "highlight", colorName: "green",
                              x: 20, y: 30, width: 100, height: 12, points: [20, 36, 120, 36]))

        let webpage = Reference(project: project, kind: .webpage, title: "Build log, part 3",
                                sourcePageURL: try URL(test: "https://example.com/build-log/3"))
        webpage.linkSiteName = "Example Models"
        webpage.linkDescription = "Masking the canopy and painting the frame."
        webpage.linkPreviewFetchedAt = .now
        context.insert(webpage)
        let video = Reference(project: project, kind: .videoLink, title: "Weathering with oils",
                              sourcePageURL: try URL(test: "https://www.youtube.com/watch?v=aaaaaaaaaaa"))
        video.videoChannel = "Example Channel"
        video.videoChannelURL = try URL(test: "https://www.youtube.com/@example")
        video.videoDurationSeconds = 612.5
        video.videoPublishedAt = try Date("2025-03-14T09:26:53Z", strategy: .iso8601)
        video.videoDescription = "Dot filtering, streaking and pin washes."
        video.videoInfoFetchedAt = .now
        context.insert(video)
        context.insert(VideoMoment(reference: video, offsetSeconds: 95.25, title: "Oil dots", note: "Use less thinner."))
        try FileManager.default.createDirectory(at: library.postersURL, withIntermediateDirectories: true)
        try Fixtures.writeJPEG(to: library.posterURL(referenceID: video.id))
        try Fixtures.writeJPEG(to: library.posterURL(referenceID: webpage.id))
        context.insert(Reference(project: project, kind: .note, title: "Plan", text: "Prime, pre-shade, then mottle."))
        context.insert(Reference(project: project, kind: .textSnippet, title: "Forum tip", text: "Gloss before decals.",
                                 sourcePageURL: try URL(test: "https://example.com/forum/42")))
        // A custom order (#116): the video first, then the image; the rest
        // have no place, so they follow.
        project.referenceSort = .custom
        video.sortIndex = 0
        imageReference.sortIndex = 1
        // A checklist (#120): one item ticked off.
        context.insert(ChecklistItem(project: project, text: "Research the canopy frame colour", isDone: true,
                                     sortIndex: 0))
        context.insert(ChecklistItem(project: project, text: "Check aftermarket seats — “resin” or 3D?", sortIndex: 1))
        try context.save()

        // A build photo with a tag and a markup.
        let photoFile = try Fixtures.writeJPEG(to: folder.file("wip.jpg"))
        _ = await BuildPhotoService(context: context, library: library).addPhotos([(url: photoFile, filename: "wip.jpg")], to: project)
        let photo = try #require(project.buildPhotos.first)
        photo.notes = "After the first coat."
        project.projectPhotoID = photo.id
        let tags = TagService(context: context)
        let cockpit = try tags.tag(named: "Cockpit")
        try tags.setColor(.blue, for: [cockpit])
        context.insert(BuildPhotoTag(photo: photo, tag: try tags.tag(named: "Progress")))
        context.insert(Markup(buildPhoto: photo, pageIndex: 0, kindRaw: "note", colorName: "orange",
                              x: 0.5, y: 0.5, width: 0.2, height: 0.1, text: "Fix seam"))

        // Paints: two owned, one not, a mix of them, and a colour with no paint chosen.
        let paints = PaintService(context: context)
        var draft = PaintDraft()
        draft.brand = "Example Paints"
        draft.range = "Acrylic"
        draft.code = "A-01"
        draft.name = "Flat Black"
        draft.standardSystem = .fs595
        draft.standardCode = "37038"
        draft.match = .closest
        draft.type = .waterAcrylic
        draft.notes = "Thin 1:1."
        draft.swatchHex = "#1C1C1C"
        draft.isOwned = true
        let black = try paints.createPaint(from: draft)
        draft = PaintDraft()
        draft.brand = "Example Paints"
        draft.range = "Acrylic"
        draft.code = "A-02"
        draft.name = "Flat White"
        let white = try paints.createPaint(from: draft)
        var mix = PaintDraft()
        mix.isMix = true
        mix.brand = "Custom"
        mix.name = "Light Grey"
        mix.recipe = [MixPartDraft(paintID: white.id, parts: 3), MixPartDraft(paintID: black.id, parts: 1)]
        let grey = try paints.createPaint(from: mix)
        try paints.add([grey, black], to: project)
        let colour = try paints.addColour(.fs("36270"), usedFor: "Upper surfaces", to: project)
        paints.setNotes("Check against the box art.", on: colour)

        // Aftermarket, with a picture.
        var item = AftermarketDraft()
        item.productName = "Ejection seat"
        item.manufacturer = "Example Resin"
        item.productNumber = "ER-480"
        item.type = .seats
        item.material = .resin
        item.status = .opened
        item.scale = "1:48"
        item.fits = "Example Kits Kestrel II"
        item.stars = 5
        item.pricePaid = "18.50"
        item.productURL = "https://example.com/seat"
        item.notes = "Needs the headrest sanded."
        let aftermarket = AftermarketService(context: context, library: library)
        let seat = try aftermarket.create(from: item, in: project)
        try await aftermarket.setImage(from: try Fixtures.writePNG(to: folder.file("seat.png"), width: 9, height: 7), on: seat)

        // The project's kit, with a picture and prices.
        let kit = Kit(brand: "Example Kits", name: "Kestrel II trainer", scale: "1:48", number: "48-001")
        kit.statusRaw = KitStatus.wip.rawValue
        kit.rating = 4
        kit.link = try URL(test: "https://example.com/kits/48-001")
        kit.pricePaid = Decimal(string: "42.50")
        kit.isForSale = true
        kit.salePrice = Decimal(string: "30")
        kit.notes = "Missing one decal sheet."
        kit.project = project
        context.insert(kit)
        try context.save()
        try await KitService(context: context, library: library)
            .setPicture(from: try Fixtures.writePNG(to: folder.file("box.png"), width: 12, height: 9), on: kit)

        // The entry sheet, with a photo and an image.
        let sheets = EntrySheetService(context: context)
        let sheet = try sheets.sheet(for: project)
        sheet.modelName = "Kestrel II, squadron 7"
        sheet.category = "A12"
        sheet.entryNumber = "117"
        sheet.entrantName = "Sam Sample"
        sheet.history = "A made-up trainer."
        sheet.workDone = ""
        sheet.entryClass = .open
        sheet.isBuiltOutOfBox = false
        sheet.finishNotes = "Acrylics, oil wash."
        sheet.showsProjectPhoto = false
        sheet.mentionsInstructions = true
        try sheets.add([photo], to: sheet)
        try sheets.add([imageReference], to: sheet)
        sheet.items.first { $0.buildPhoto != nil }?.caption = "Cockpit before closing up"

        // For the backup only.
        let unusedKit = Kit(brand: "Example Kits", name: "Kestrel I", scale: "1:72", number: "72-001")
        context.insert(unusedKit)
        let unusedPart = AftermarketItem(productName: "Pitot tube", manufacturer: "Example Brass",
                                         typeRaw: AftermarketType.airframe.rawValue, materialRaw: "brass", isOwned: false)
        unusedPart.scale = "1:72"
        context.insert(unusedPart)
        draft = PaintDraft()
        draft.brand = "Example Paints"
        draft.range = "Lacquer"
        draft.code = "L-10"
        draft.name = "Gloss Red"
        draft.type = .lacquer
        draft.isOwned = true
        let unusedPaint = try paints.createPaint(from: draft)
        try context.save()
        return SampleLibrary(project: project, unusedKit: unusedKit, unusedPaint: unusedPaint, unusedPart: unusedPart)
    }
}
