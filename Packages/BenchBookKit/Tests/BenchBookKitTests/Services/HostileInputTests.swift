import BenchBookCore
import BenchBookModel
import BenchBookServices
import CryptoKit
import Foundation
import SwiftData
import Testing

/// Repeatable random numbers (SplitMix64), so a failing case can be run
/// again from its seed.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Damages data the way a cut-off download, a failing disk or someone
/// hostile might: flipped and overwritten bytes, cuts, insertions and
/// length fields set to their largest value.
enum Mutator {
    static func mutate(_ data: Data, seed: UInt64) -> Data {
        var random = SeededRandom(seed: seed)
        var bytes = [UInt8](data)
        for _ in 0..<Int.random(in: 1...4, using: &random) {
            guard !bytes.isEmpty else {
                bytes = (0..<Int.random(in: 1...64, using: &random)).map { _ in UInt8.random(in: 0...255, using: &random) }
                continue
            }
            let at = Int.random(in: 0..<bytes.count, using: &random)
            switch Int.random(in: 0..<7, using: &random) {
            case 0:
                bytes[at] ^= UInt8(1 << Int.random(in: 0..<8, using: &random))
            case 1:
                bytes[at] = [0x00, 0xFF, 0x7F, 0x80][Int.random(in: 0..<4, using: &random)]
            case 2:
                // A length or offset field at its largest.
                for index in at..<min(at + 4, bytes.count) { bytes[index] = 0xFF }
            case 3:
                bytes.removeSubrange(at...)
            case 4:
                bytes.removeSubrange(at..<min(at + Int.random(in: 1...64, using: &random), bytes.count))
            case 5:
                let inserted = (0..<Int.random(in: 1...64, using: &random)).map { _ in UInt8.random(in: 0...255, using: &random) }
                bytes.insert(contentsOf: inserted, at: at)
            default:
                let end = min(at + Int.random(in: 1...256, using: &random), bytes.count)
                bytes.insert(contentsOf: bytes[at..<end], at: Int.random(in: 0...bytes.count, using: &random))
            }
        }
        return Data(bytes)
    }

    /// Runs `body` on `count` damaged copies of `data`. Each copy must give
    /// a result or throw; a crash or a hang fails the suite.
    static func each(of data: Data, count: Int, seed: UInt64 = 1, _ body: (Data, UInt64) throws -> Void) rethrows {
        for index in 0..<UInt64(count) {
            let caseSeed = seed &* 1_000_003 &+ index
            try body(mutate(data, seed: caseSeed), caseSeed)
        }
    }
}

/// Files and pages made by someone else must give a result or an error,
/// never a crash, a hang or unbounded memory. The limits these tests rely
/// on are in spec/library-format.md, under "Limits".
///
/// The time limit catches a hang, not slowness. The package's tests share
/// the main actor, and a test's clock starts while it waits its turn, so
/// on a slow CI runner the whole run can pass a minute before these finish.
@MainActor
@Suite(.tags(.slow), .timeLimit(.minutes(5)))
struct HostileInputTests {
    let folder: TemporaryFolder

    init() throws {
        folder = try TemporaryFolder()
    }

    // MARK: ZIP archives

    private func zip(_ entries: [(String, Data)]) throws -> Data {
        let url = folder.file("\(UUID().uuidString).zip")
        let writer = try ZipArchive.Writer(creating: url)
        for (name, data) in entries { try writer.add(name, data: data) }
        try writer.finish()
        return try Data(contentsOf: url)
    }

    /// Opens an archive and extracts every entry, counting the bytes.
    /// Returns nil when it's refused.
    @discardableResult
    private func readZip(_ data: Data) -> Int? {
        let url = folder.file("damaged.zip")
        do {
            try data.write(to: url)
            let reader = try ZipArchive.Reader(url)
            var total = 0
            for entry in reader.entries where !entry.isDirectory {
                try reader.extract(entry) { total += $0.count }
            }
            return total
        } catch {
            return nil
        }
    }

    @Test func damagedArchivesAreReadOrRefused() throws {
        let stored = try zip([
            ("manifest.json", Data(#"{"format":2,"kind":"project"}"#.utf8)),
            ("Originals/a.txt", Data(repeating: 0x41, count: 300)),
            ("Originals/", Data()),
        ])
        let deflated = try Data(contentsOf: Fixtures.specFixtures.appending(path: "zip-deflated.zip"))
        for base in [stored, deflated] {
            #expect(readZip(base) != nil)
            Mutator.each(of: base, count: 1_500) { damaged, _ in readZip(damaged) }
        }
    }

    /// A hand-made archive, for fields the writer would never produce.
    private struct RawZip {
        struct Entry {
            var name: String
            var data: Data
            var method: UInt16 = 0
            var crc: UInt32?
            var compressedSize: UInt32?
            var uncompressedSize: UInt32?
            var offset: UInt32?
            var extra = Data()
        }

        var entries: [Entry]
        var centralOffset: UInt32?
        var count: UInt16?

        func bytes() -> Data {
            var out = Data()
            var offsets: [UInt32] = []
            for entry in entries {
                offsets.append(UInt32(out.count))
                out.le32(0x0403_4B50); out.le16(20); out.le16(0); out.le16(entry.method)
                out.le32(0); out.le32(entry.crc ?? CRC32.checksum(entry.data))
                out.le32(UInt32(entry.data.count)); out.le32(UInt32(entry.data.count))
                out.le16(UInt16(entry.name.utf8.count)); out.le16(0)
                out.append(Data(entry.name.utf8)); out.append(entry.data)
            }
            let start = UInt32(out.count)
            for (index, entry) in entries.enumerated() {
                out.le32(0x0201_4B50); out.le16(20); out.le16(20); out.le16(0); out.le16(entry.method)
                out.le32(0); out.le32(entry.crc ?? CRC32.checksum(entry.data))
                out.le32(entry.compressedSize ?? UInt32(entry.data.count))
                out.le32(entry.uncompressedSize ?? UInt32(entry.data.count))
                out.le16(UInt16(entry.name.utf8.count)); out.le16(UInt16(entry.extra.count)); out.le16(0)
                out.le16(0); out.le16(0); out.le32(0); out.le32(entry.offset ?? offsets[index])
                out.append(Data(entry.name.utf8)); out.append(entry.extra)
            }
            let size = UInt32(out.count) - start
            out.le32(0x0605_4B50); out.le16(0); out.le16(0)
            out.le16(count ?? UInt16(entries.count)); out.le16(count ?? UInt16(entries.count))
            out.le32(size); out.le32(centralOffset ?? start); out.le16(0)
            return out
        }
    }

    @Test func aDirectoryPastTheEndIsRefused() {
        let archive = RawZip(entries: [.init(name: "a.txt", data: Data("a".utf8))], centralOffset: 0xFFFF_FF00)
        #expect(readZip(archive.bytes()) == nil)
    }

    @Test func aHugeDeclaredSizeOnATinyFileIsRefused() {
        let stored = RawZip(entries: [.init(name: "a.txt", data: Data("a".utf8), compressedSize: 0xFFFF_FFF0, uncompressedSize: 0xFFFF_FFF0)])
        #expect(readZip(stored.bytes()) == nil)
        // Deflate can't shrink data more than about 1,032 times.
        let bomb = RawZip(entries: [.init(name: "a.txt", data: Data([0x03, 0x00]), method: 8, uncompressedSize: 0xFFFF_FFF0)])
        #expect(readZip(bomb.bytes()) == nil)
    }

    /// ZIP64 sizes and offsets near the largest number used to overflow.
    @Test func zip64FieldsAtTheirLargestAreRefused() {
        for field in 0..<3 {
            var extra = Data()
            extra.le16(0x0001); extra.le16(8)
            extra.le64(UInt64.max - UInt64(field))
            var entry = RawZip.Entry(name: "a.txt", data: Data("a".utf8), extra: extra)
            switch field {
            case 0: entry.uncompressedSize = 0xFFFF_FFFF
            case 1: entry.compressedSize = 0xFFFF_FFFF
            default: entry.offset = 0xFFFF_FFFF
            }
            #expect(readZip(RawZip(entries: [entry]).bytes()) == nil, "field \(field)")
        }
        // A ZIP64 end record pointing almost at the largest offset.
        var archive = RawZip(entries: [.init(name: "a.txt", data: Data("a".utf8))]).bytes()
        let end = archive.count - 22
        var locator = Data()
        locator.le32(0x0706_4B50); locator.le32(0); locator.le64(UInt64.max - 10); locator.le32(1)
        archive.insert(contentsOf: locator, at: end)
        archive.replaceSubrange(end + 20 + 16..<end + 20 + 20, with: Data([0xFF, 0xFF, 0xFF, 0xFF]))
        #expect(readZip(archive) == nil)
    }

    /// ZIP64 fields on an archive that doesn't need them are ignored.
    @Test func unneededZip64FieldsAreIgnored() {
        var extra = Data()
        extra.le16(0x0001); extra.le16(16); extra.le64(999_999); extra.le64(999_999)
        let archive = RawZip(entries: [.init(name: "a.txt", data: Data("abc".utf8), extra: extra)])
        #expect(readZip(archive.bytes()) == 3)
    }

    /// Entries sharing their data could expand a small file without limit.
    @Test func overlappingEntriesAreRefused() {
        let data = Data(repeating: 0x41, count: 100)
        let archive = RawZip(entries: [
            .init(name: "a.txt", data: data),
            .init(name: "b.txt", data: data, offset: 0),
        ])
        #expect(readZip(archive.bytes()) == nil)
    }

    @Test(arguments: ["../outside.txt", "/etc/hosts", "a/../../b", "C:\\Windows\\x", "a\\b", "./a", "a//b", "bad\u{0}name"])
    func unsafeNamesAreRefused(name: String) {
        let archive = RawZip(entries: [.init(name: name, data: Data("x".utf8))])
        #expect(readZip(archive.bytes()) == nil)
    }

    // MARK: Project files and backups

    private func makeLibrary() throws -> (ModelContainer, AssetLibrary) {
        let container = try Fixtures.makeInMemoryContainer()
        let library = AssetLibrary(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
        let project = Fixtures.makeProject("F-16C", in: container.mainContext)
        project.notes = "Wheel wells: white."
        let kit = Kit(brand: "Tamiya", name: "F-16C Block 50")
        kit.project = project
        container.mainContext.insert(kit)
        try container.mainContext.save()
        return (container, library)
    }

    @Test func damagedProjectFilesAreOpenedOrRefused() throws {
        let (container, library) = try makeLibrary()
        let project = try #require(try container.mainContext.fetch(FetchDescriptor<Project>()).first)
        let package = try ProjectExporter(library: library)
            .package(project, includePersonalDetails: true, appVersion: "1.3.0", schemaVersion: "8.0.0")
        let url = folder.file("F-16C.benchbookproject")
        try ProjectExporter.write(package, to: url)
        let original = try Data(contentsOf: url)
        let staging = folder.url.appending(path: "Staging", directoryHint: .isDirectory)

        let damaged = folder.file("damaged.benchbookproject")
        try Mutator.each(of: original, count: 400) { data, _ in
            try data.write(to: damaged)
            (try? ProjectFile.open(damaged, staging: staging))?.discard()
        }
        // Nothing is left behind in the staging folder.
        #expect(((try? FileManager.default.contentsOfDirectory(atPath: staging.path)) ?? []).isEmpty)
    }

    /// Well-formed archives whose records someone has edited: the sizes and
    /// checksums match, so it's the records reader and importer that are tested.
    @Test func editedProjectRecordsAreImportedOrRefused() throws {
        let (container, library) = try makeLibrary()
        let project = try #require(try container.mainContext.fetch(FetchDescriptor<Project>()).first)
        let package = try ProjectExporter(library: library)
            .package(project, includePersonalDetails: true, appVersion: "1.3.0", schemaVersion: "8.0.0")
        let exported = folder.file("F-16C.benchbookproject")
        try ProjectExporter.write(package, to: exported)
        let unpacked = folder.url.appending(path: "Unpacked", directoryHint: .isDirectory)
        try ZipArchive.Reader(exported).extractAll(to: unpacked)
        let records = try Data(contentsOf: unpacked.appending(path: "library.json"))
        let manifestData = try Data(contentsOf: unpacked.appending(path: LibraryBackup.manifestName))
        let staging = folder.url.appending(path: "Staging", directoryHint: .isDirectory)

        let target = try Fixtures.makeInMemoryContainer()
        let targetLibrary = AssetLibrary(rootURL: folder.url.appending(path: "Target", directoryHint: .isDirectory))
        try Mutator.each(of: records, count: 300) { edited, _ in
            var manifest = try LibraryRecords.decoder().decode(ProjectFileManifest.self, from: manifestData)
            for index in manifest.files.indices where manifest.files[index].path == "library.json" {
                manifest.files[index].size = Int64(edited.count)
                manifest.files[index].sha256 = SHA256.hash(data: edited).map { String(format: "%02x", $0) }.joined()
            }
            let url = folder.file("edited.benchbookproject")
            try? FileManager.default.removeItem(at: url)
            let writer = try ZipArchive.Writer(creating: url)
            try writer.add(LibraryBackup.manifestName, data: try LibraryRecords.encoder().encode(manifest))
            try writer.add("library.json", data: edited)
            try writer.finish()
            guard let file = try? ProjectFile.open(url, staging: staging) else { return }
            _ = try? ProjectImporter(context: target.mainContext, library: targetLibrary).importProject(file, mode: .add)
            file.discard()
        }
    }

    @Test func damagedBackupsAreRefused() throws {
        let location = LibraryLocation(
            storeURL: folder.url.appending(path: "Store/BenchBook.store"),
            libraryURL: folder.url.appending(path: "Library", directoryHint: .isDirectory)
        )
        try FileManager.default.createDirectory(at: location.storeURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let container = try PersistenceController.makeContainer(
                configuration: ModelConfiguration(schema: PersistenceController.schema, url: location.storeURL)
            )
            _ = Fixtures.makeProject("F-16C", in: container.mainContext)
        }
        let backup = folder.file("Test.benchbookbackup")
        try LibraryBackup.backUp(location, to: backup, appVersion: "1.0.1", schemaVersion: "8.0.0",
                                 counts: BackupManifest.Counts(projects: 1, references: 0, paints: 0))
        let original = try Data(contentsOf: backup)
        #expect(throws: Never.self) { try LibraryBackup.verify(backup) }

        let damaged = folder.file("damaged.benchbookbackup")
        let staging = folder.url.appending(path: "Staging", directoryHint: .isDirectory)
        var accepted = 0
        try Mutator.each(of: original, count: 300) { data, _ in
            try data.write(to: damaged)
            try? FileManager.default.removeItem(at: staging)
            if (try? LibraryBackup.unpack(damaged, into: staging)) != nil { accepted += 1 }
        }
        // Every file is checked against the manifest, so damage that reaches
        // a file's bytes is refused; only changes to unused bytes get through.
        #expect(accepted < 300)
    }

    // MARK: CSV

    private func csvText(_ data: Data) -> String {
        String(data: data, encoding: .utf8) ?? String(data: data, encoding: .macOSRoman) ?? ""
    }

    @Test func damagedCSVFilesAreImportedOrRefused() throws {
        let kits = try Data(contentsOf: Fixtures.specFixtures.appending(path: "kits-scalemates.csv"))
        let paints = try Data(contentsOf: Fixtures.specFixtures.appending(path: "paints-scalemates.csv"))
        let benchBookPaints = Data("""
        Brand,Range,Code,Name,Colour,Owned,Notes,Standard,Standard Code,Match,Type
        Mr. Color,,C307,Grey,#8A9399,Yes,"Two coats, ""thin"" each",FS 595,36320,Exact match,Lacquer
        Tamiya,XF,XF-19,Sky Grey,,No,,RLM,76,closest,alcoholAcrylic
        """.utf8)
        let container = try Fixtures.makeInMemoryContainer()
        let context = container.mainContext

        Mutator.each(of: kits, count: 400) { data, _ in
            _ = try? KitCSVImporter(context: context).importCSV(csvText(data))
        }
        Mutator.each(of: paints, count: 400) { data, _ in
            _ = try? ScalematesPaintImporter(context: context).importCSV(csvText(data))
        }
        Mutator.each(of: benchBookPaints, count: 400) { data, _ in
            _ = try? PaintCSVImporter(context: context).importCSV(csvText(data))
        }
        Mutator.each(of: kits, count: 2_000, seed: 2) { data, _ in
            _ = CSVParser.parse(csvText(data))
        }
    }

    @Test func anUnclosedQuoteRunsToTheEnd() {
        let rows = CSVParser.parse("Brand,Code\nTamiya,\"XF-1\nMr. Color,C1\n")
        #expect(rows.count == 2)
        #expect(rows.last?.fields == ["Tamiya", "XF-1\nMr. Color,C1\n"])
    }

    @Test func aMillionColumnsIsQuick() throws {
        let row = String(repeating: "x,", count: 1_000_000)
        let rows = CSVParser.parse("Brand,Code\n" + row)
        #expect(rows.last?.fields.count == 1_000_001)
        let container = try Fixtures.makeInMemoryContainer()
        #expect(throws: (any Error).self) {
            try PaintCSVImporter(context: container.mainContext).importCSV(row + "\n" + row)
        }
    }

    @Test func aLoneCarriageReturnEndsARow() {
        #expect(CSVParser.parse("a,b\rc,d").map(\.fields) == [["a", "b"], ["c", "d"]])
    }

    /// A byte order mark is only skipped at the start; elsewhere it's text.
    @Test func aByteOrderMarkInTheMiddleStaysInItsField() {
        #expect(CSVParser.parse("a,b\n\u{FEFF}c,d").map(\.fields) == [["a", "b"], ["\u{FEFF}c", "d"]])
    }

    // MARK: Web pages and video pages

    private static let page = """
    <!doctype html><html><head><meta charset="utf-8">
    <title>F-16C &amp; friends – Britmodeller</title>
    <meta property="og:title" content="Tamiya F-16C &#8211; WIP">
    <meta property="og:site_name" content='Britmodeller.com'>
    <meta name="description" content="Cockpit finished, intakes next.">
    <meta property="og:image" content="/uploads/f16.jpg">
    <link rel="apple-touch-icon" sizes="180x180" href="/apple-icon.png">
    <link rel="icon" sizes="32x32 16x16" href="https://cdn.example.com/favicon.png">
    <meta itemprop="duration" content="PT1H2M3S"><meta itemprop="uploadDate" content="2024-05-01">
    <meta itemprop="name" content="Masking a canopy"><meta itemprop="description" content="Tape, then liquid mask.">
    <link itemprop="name" content="Plasmo">
    </head><body><p>Body</p></body></html>
    """

    @Test func damagedPagesGiveWhatTheyCan() throws {
        let base = try URL(test: "https://www.britmodeller.com/forums/topic/1/")
        let page = Data(Self.page.utf8)
        Mutator.each(of: page, count: 2_000) { data, _ in
            let html = String(decoding: data, as: UTF8.self)
            _ = PageInfoFetcher.parse(html, baseURL: base)
            _ = VideoInfoFetcher.parseYouTubePage(html)
        }
        let oEmbed = Data(#"{"title":"Masking","author_name":"Plasmo","author_url":"https://youtube.com/@p","thumbnail_url":"https://i.ytimg.com/x.jpg"}"#.utf8)
        Mutator.each(of: oEmbed, count: 2_000) { data, _ in
            _ = VideoInfoFetcher.parseOEmbed(data)
        }
    }

    @Test func anUnclosedHeadIsReadToTheEnd() throws {
        let info = PageInfoFetcher.parse(#"<html><head><title>Intakes</title><meta property="og:site_name" content="Example">"#,
                                         baseURL: try URL(test: "https://example.com/"))
        #expect(info.title == "Intakes")
        #expect(info.siteName == "Example")
    }

    /// Pages are cut off at 1 MB when they're downloaded, but even a longer
    /// tag mustn't hang the reader, and what's kept is limited.
    @Test func aMetaTagWithMegabytesOfContentIsCut() throws {
        let huge = String(repeating: "Grey ", count: 1_000_000)
        let html = #"<head><meta property="og:title" content="\#(huge)"><meta name="description" content="\#(huge)"></head>"#
        let info = PageInfoFetcher.parse(html, baseURL: try URL(test: "https://example.com/"))
        #expect((info.title?.count ?? 0) <= PageInfoFetcher.maxTitleLength)
        #expect((info.description?.count ?? 0) <= PageInfoFetcher.maxDescriptionLength)
        let video = VideoInfoFetcher.parseYouTubePage(#"<meta name="title" content="\#(huge)">"shortDescription":"\#(huge)""#)
        #expect((video.title?.count ?? 0) <= PageInfoFetcher.maxTitleLength)
        #expect((video.description?.count ?? 0) <= VideoInfoFetcher.maxDescriptionLength)
    }

    /// Pages are read as UTF-8. One in another encoding keeps what it can,
    /// with unreadable characters replaced.
    @Test func aPageInAnotherEncodingStillReads() throws {
        let latin1 = try #require(#"<head><title>Café Ölwagen</title></head>"#.data(using: .isoLatin1))
        let info = PageInfoFetcher.parse(String(decoding: latin1, as: UTF8.self), baseURL: try URL(test: "https://example.com/"))
        #expect(info.title?.hasPrefix("Caf") == true)
        #expect(info.title?.contains("\u{FFFD}") == true)
    }

    // MARK: Paint lists and captures

    @Test func damagedPaintListManifestsAreReadOrRefused() throws {
        let manifest = Data("""
        {"format": 1, "lists": [
          {"brand": "Mr. Color", "file": "mr-color.csv", "updated": "2026-11-01",
           "ranges": [{"name": "Mr. Color", "count": 200, "type": "lacquer"}]},
          {"brand": "Tamiya", "file": "tamiya.csv", "ranges": [{"name": "XF", "count": 90}]}
        ]}
        """.utf8)
        let url = try URL(test: "https://example.com/assets/paints/paint-lists.json")
        #expect(try PaintLists.brands(in: manifest, manifestURL: url).count == 2)
        Mutator.each(of: manifest, count: 2_000) { data, _ in
            _ = try? PaintLists.brands(in: data, manifestURL: url)
        }
    }

    @Test func damagedCaptureEnvelopesAreReadOrRefused() throws {
        let envelope = CaptureEnvelope(
            id: UUID(), createdAt: .now, projectID: UUID(), tags: ["Gear"], note: "From Safari",
            items: [
                .file(name: "gear.png", originalFilename: "gear.png", resourceURL: try URL(test: "https://cdn.example.com/gear.png")),
                .link(url: try URL(test: "https://example.com/f16"), title: "F-16"),
                .text("Main gear bay is white.", sourceURL: nil, title: nil),
            ],
            source: .safari, pageURL: try URL(test: "https://example.com/f16")
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(envelope)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        Mutator.each(of: data, count: 2_000) { damaged, _ in
            guard let read = try? decoder.decode(CaptureEnvelope.self, from: damaged) else { return }
            // File names that would leave the envelope's folder are dropped.
            for case .file(let url, _, _)? in read.capturedItems(in: folder.url) {
                #expect(url.deletingLastPathComponent().standardizedFileURL == folder.url.standardizedFileURL)
            }
        }
    }
}

private extension Data {
    mutating func le16(_ value: UInt16) { Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) } }
    mutating func le32(_ value: UInt32) { Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) } }
    mutating func le64(_ value: UInt64) { Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) } }
}
