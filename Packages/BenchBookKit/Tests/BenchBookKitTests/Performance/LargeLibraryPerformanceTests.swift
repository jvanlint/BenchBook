import BenchBookCore
import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData
import Testing

/// How long the main operations take with a large library (#83): 50
/// projects, 5,000 references, 1,000 build photos, 2,000 paints and 300
/// kits. Each has a budget well above what a Mac takes, so a test fails
/// only when something becomes much slower, not on a busy CI runner.
/// The times are printed and attached to each test's results.
@MainActor
@Suite(.serialized, .tags(.slow, .performance), .issue(83), .largeLibrary)
struct LargeLibraryPerformanceTests {
    var library: LargeLibrary { LargeLibraryScope.current! }
    var context: ModelContext { library.context }

    @Test func theLibraryIsAsLargeAsIntended() throws {
        let size = library.size
        #expect(try context.fetchCount(FetchDescriptor<Project>()) == size.projects)
        #expect(try context.fetchCount(FetchDescriptor<Reference>()) == size.references)
        #expect(try context.fetchCount(FetchDescriptor<BuildPhoto>()) == size.buildPhotos)
        #expect(try context.fetchCount(FetchDescriptor<Paint>()) == size.paints + size.mixes)
        #expect(try context.fetchCount(FetchDescriptor<Kit>()) == size.kits)
        Timing.note("Making the library", LargeLibraryScope.buildTime)
    }

    // MARK: Browsing

    /// The first search builds the index; later ones reuse it.
    @Test func search() {
        let index = SearchIndex(context: context)
        let first = Timing.measure("Search, first (builds the index)", budget: .seconds(15), repeats: 1) {
            index.search(SearchQuery(text: "cockpit"))
        }
        #expect(!first.projectGroups.isEmpty)
        Timing.measure("Search, one word", budget: .seconds(1)) { index.search(SearchQuery(text: "intake")) }
        Timing.measure("Search, three words", budget: .seconds(1)) { index.search(SearchQuery(text: "faded grey panel")) }
        let tag = try? context.fetch(FetchDescriptor<BenchBookModel.Tag>()).first?.normalizedName
        Timing.measure("Search, tag and word", budget: .milliseconds(500)) {
            index.search(SearchQuery(text: "wing", tags: Set([tag].compactMap { $0 })))
        }
    }

    /// Searching as the window does (#87): the first search prepares the
    /// index a few milliseconds at a time, and matching runs off the main
    /// actor, so the main actor is never held for long.
    @Test func searchKeepsTheMainActorFree() async throws {
        let index = SearchIndex(context: context)
        let gauge = MainActorGauge()
        gauge.start()
        let clock = ContinuousClock()
        let start = clock.now
        let first = try await index.results(for: SearchQuery(text: "cockpit"))
        let firstTime = clock.now - start
        let next = clock.now
        _ = try await index.results(for: SearchQuery(text: "faded grey panel"))
        let nextTime = clock.now - next
        let longest = gauge.stop()

        #expect(!first.projectGroups.isEmpty)
        Timing.note("Search in steps, first", firstTime, budget: .seconds(20))
        Timing.note("Search in steps, three words", nextTime, budget: .seconds(1))
        // A Mac holds it for about 10 ms. Not stepping at all holds it for
        // seconds; a shared CI machine can pause for a good part of 100 ms.
        Timing.note("Search in steps, longest hold on the main actor", longest, budget: .milliseconds(250))
        #expect(firstTime <= .seconds(20))
        #expect(nextTime <= .seconds(1))
        #expect(longest <= .milliseconds(250), "Search held the main actor for \(longest.seconds)")
    }

    /// What the paint catalogue works out each time it's drawn: the
    /// visible paints, sorted, and the brand, range and type menus.
    @Test func paintCatalogue() throws {
        let paints = Timing.measure("Paint catalogue, fetch", budget: .milliseconds(500)) {
            (try? context.fetch(FetchDescriptor<Paint>(predicate: #Predicate { !$0.isMix }))) ?? []
        }
        let filter = PaintFilter(brand: PaintIdentity.words("Tamiya"), ownedOnly: true)
        Timing.measure("Paint catalogue, filter, sort and menus", budget: .milliseconds(500)) {
            let visible = paints
                .filter { filter.includes(brand: $0.brand, range: $0.range, type: $0.type, isOwned: $0.isOwned) }
                .sorted(using: [KeyPathComparator(\Paint.brand), KeyPathComparator(\Paint.code)])
            let brands = PaintFilterOption.options(for: paints.map(\.brand))
            let ranges = PaintFilterOption.options(for: paints.map(\.range))
            return (visible.count, brands.count, ranges.count)
        }
        Timing.measure("Paint catalogue, search", budget: .milliseconds(500)) {
            paints.filter { PaintIdentity.matches("36", brand: $0.brand, range: $0.range, code: $0.code, name: $0.name,
                                          standard: $0.standardText) }.count
        }
    }

    @Test func shoppingList() {
        let list = Timing.measure("Shopping list", budget: .milliseconds(1500)) {
            PaintShoppingList(selections: (try? context.fetch(FetchDescriptor<ProjectPaint>())) ?? [])
        }
        #expect(!list.items.isEmpty)
    }

    /// A project's references, filtered by a tag, as its gallery shows them.
    @Test func referenceGallery() throws {
        let project = try #require(try context.fetch(FetchDescriptor<Project>()).first)
        let tag = try #require(project.references.flatMap(\.tags).first).normalizedName
        Timing.measure("Reference gallery, one project filtered by tag", budget: .milliseconds(500)) {
            project.references
                .filter { ReferenceFilter(tags: [tag]).matches($0) }
                .sorted { $0.capturedAt > $1.capturedAt }
                .count
        }
    }

    // MARK: Lookups #74 would index

    /// Re-importing the whole catalogue looks every paint up by its
    /// identity key, as paint CSV, Scalemates and project imports do.
    @Test func paintImportLooksUpEveryPaint() throws {
        let paints = try context.fetch(FetchDescriptor<Paint>(predicate: #Predicate { !$0.isMix }))
        let csv = PaintCSVExporter.csv(PaintCSVExporter.rows(for: paints))
        let summary = try Timing.measure("Paint CSV import of the whole catalogue (2,000 lookups)", budget: .seconds(6), repeats: 1) {
            try PaintCSVImporter(context: context).importCSV(csv)
        }
        #expect(summary.unchanged == paints.count)
    }

    @Test func tagLookups() throws {
        let tags = try context.fetch(FetchDescriptor<BenchBookModel.Tag>())
        let service = TagService(context: context)
        try Timing.measure("Tag lookup by name, 1,000 times", budget: .seconds(1), repeats: 1) {
            for n in 0..<1_000 { _ = try service.existingTag(named: tags[n % tags.count].name) }
        }
    }

    /// What `LinkInfoService.fetchMissing()` asks for at every launch.
    @Test func linksMissingDetails() throws {
        let webpage = ReferenceKind.webpage.rawValue, video = ReferenceKind.videoLink.rawValue
        try Timing.measure("Links still to fetch, at launch", budget: .milliseconds(500)) {
            let pages = try context.fetch(FetchDescriptor<Reference>(
                predicate: #Predicate { $0.kindRaw == webpage && $0.linkPreviewFetchedAt == nil }))
            let videos = try context.fetch(FetchDescriptor<Reference>(
                predicate: #Predicate { $0.kindRaw == video && $0.videoInfoFetchedAt == nil }))
            return pages.count + videos.count
        }
    }

    /// The Shopping List's and the Kits screen's kits that aren't owned.
    @Test func kitsNotOwned() throws {
        try Timing.measure("Kits not owned, in a project", budget: .milliseconds(500)) {
            try context.fetch(FetchDescriptor<Kit>(predicate: #Predicate { !$0.isOwned && $0.project != nil })).count
        }
    }

    // MARK: Files

    @Test func backUpAndVerify() throws {
        let archive = library.folder.file("Big.benchbookbackup")
        let manifest = try Timing.measure("Back up", budget: .seconds(20), repeats: 1) {
            try LibraryBackup.backUp(library.location, to: archive, appVersion: "1.6.0", schemaVersion: "8.0.0",
                                     counts: BackupManifest.Counts(projects: library.size.projects))
        }
        // The store, then every original file.
        #expect(manifest.files.count == (try context.fetchCount(FetchDescriptor<ManagedAsset>())) + 1)
        try Timing.measure("Verify a backup", budget: .seconds(10), repeats: 1) {
            _ = try LibraryBackup.verify(archive)
        }
    }

    @Test func exportAndImportAProject() throws {
        let project = try #require(try context.fetch(FetchDescriptor<Project>()).first)
        let file = library.folder.file("Big.benchbookproject")
        try Timing.measure("Export a project", budget: .seconds(2), repeats: 1) {
            let package = try ProjectExporter(library: library.assets)
                .package(project, includePersonalDetails: true, appVersion: "1.6.0", schemaVersion: "8.0.0")
            try ProjectExporter.write(package, to: file)
        }

        // Into another, empty library, as on another Mac.
        let other = AssetLibrary(rootURL: library.folder.url.appending(path: "Other", directoryHint: .isDirectory))
        let otherContainer = try Fixtures.makeInMemoryContainer()
        let summary = try Timing.measure("Import a project", budget: .seconds(2), repeats: 1) {
            let opened = try ProjectFile.open(file, staging: library.folder.url.appending(path: "Staging"))
            defer { opened.discard() }
            return try ProjectImporter(context: otherContainer.mainContext, library: other).importProject(opened, mode: .add)
        }
        #expect(summary.projectName == project.name)
    }
}

/// Upgrading a large library made by BenchBook 1.0 to today's schema, as
/// the first launch of a new version does.
@MainActor
@Suite(.tags(.slow, .performance), .issue(83))
struct LargeUpgradePerformanceTests {
    @Test func upgradeFrom1_0() throws {
        let folder = try TemporaryFolder()
        let store = folder.file("BenchBook.store")
        let size = LargeLibrary.Size.standard
        do {
            let schema = Schema(versionedSchema: BenchBookSchemaV1.self)
            let old = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: store))
            let context = ModelContext(old)
            var paints: [BenchBookSchemaV1.Paint] = []
            for n in 0..<size.paints {
                let paint = BenchBookSchemaV1.Paint(brand: "Tamiya", range: "Acrylic", code: "XF-\(n)", name: "Paint \(n)",
                                                    identityKey: "tamiya|acrylic|xf\(n)")
                paint.standardCode = n.isMultiple(of: 2) ? "FS \(30_000 + n)" : ""
                context.insert(paint)
                paints.append(paint)
            }
            for p in 0..<size.projects {
                let project = BenchBookSchemaV1.Project(name: "Project \(p)", manufacturer: "Tamiya", scale: "1:48",
                                                        kitNumber: "61-\(p)", notes: "Notes for \(p)")
                context.insert(project)
                for r in 0..<size.referencesPerProject {
                    context.insert(BenchBookSchemaV1.Reference(project: project, kind: .note, title: "Reference \(r)",
                                                               text: "Text for reference \(r)"))
                }
                for row in 0..<size.paintRowsPerProject {
                    context.insert(BenchBookSchemaV1.ProjectPaint(project: project, paint: paints[(p * 31 + row) % paints.count],
                                                                  standard: "FS \(34_000 + row)"))
                }
                for a in 0..<size.aftermarketPerProject {
                    context.insert(BenchBookSchemaV1.AftermarketItem(project: project, productName: "Part \(a)",
                                                                     typeRaw: "resin", statusRaw: "considering"))
                }
            }
            try context.save()
        }

        try Timing.measure("Upgrade from 1.0, copy first", budget: .seconds(2), repeats: 1) {
            _ = try LibraryUpgradeCopy.makeIfNeeded(storeURL: store, models: CurrentSchema.models,
                                                    version: CurrentSchema.versionIdentifier)
        }
        let container = try Timing.measure("Upgrade from 1.0, migrate", budget: .seconds(5), repeats: 1) {
            try PersistenceController.makeContainer(
                configuration: ModelConfiguration(schema: PersistenceController.schema, url: store)
            )
        }
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<Reference>()) == size.references)
    }
}

/// Writes the large library out as a debug store, to open in the app for
/// an Instruments trace. Runs only when asked, with a folder to write to:
///
///     TEST_RUNNER_BENCHBOOK_LARGE_LIBRARY=~/Desktop/Large xcodebuild test \
///       -scheme BenchBookKit-Package -destination 'platform=macOS' \
///       -only-testing:BenchBookKitTests/LargeLibraryExport
///
/// That makes `Large.store` and `Large Library` in the folder. Copy both
/// into the app's Application Support folder, then launch a Debug build
/// with `-BenchBookStoreName Large`.
@MainActor
@Suite(.tags(.performance), .issue(83),
       .enabled(if: ProcessInfo.processInfo.environment["BENCHBOOK_LARGE_LIBRARY"] != nil))
struct LargeLibraryExport {
    @Test func writeALargeLibraryToOpenInTheApp() throws {
        let path = try #require(ProcessInfo.processInfo.environment["BENCHBOOK_LARGE_LIBRARY"])
        let destination = URL(filePath: (path as NSString).expandingTildeInPath, directoryHint: .isDirectory)
        let store = destination.appending(path: "Large.store")
        let files = destination.appending(path: "Large Library", directoryHint: .isDirectory)
        // Never over something that's already there.
        #expect(!FileManager.default.fileExists(atPath: store.path) && !FileManager.default.fileExists(atPath: files.path))
        guard !FileManager.default.fileExists(atPath: store.path), !FileManager.default.fileExists(atPath: files.path) else { return }

        let library = try LargeLibrary()
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        try LibraryBackup.snapshotStore(at: library.location.storeURL, to: store)
        try FileManager.default.copyItem(at: library.location.libraryURL, to: files)
    }
}

// MARK: - Support

/// The large library a suite shares, made once before its first test and
/// deleted after its last.
enum LargeLibraryScope {
    @TaskLocal static var current: LargeLibrary?
    @TaskLocal static var buildTime: Duration = .zero
}

nonisolated struct LargeLibraryTrait: SuiteTrait, TestScoping {
    @concurrent func provideScope(for test: Test, testCase: Test.Case?, performing function: @concurrent @Sendable () async throws -> Void) async throws {
        let clock = ContinuousClock()
        let start = clock.now
        let library = try await MainActor.run { try LargeLibrary() }
        try await LargeLibraryScope.$buildTime.withValue(clock.now - start) {
            try await LargeLibraryScope.$current.withValue(library) { try await function() }
        }
    }
}

extension Trait where Self == LargeLibraryTrait {
    static var largeLibrary: Self { Self() }
}

extension Testing.Tag {
    /// Times an operation with a large library.
    @Tag static var performance: Self
}

@MainActor
enum Timing {
    /// Runs `work` `repeats` times and takes the median, records it, and
    /// fails if it's over `budget`.
    @discardableResult
    static func measure<T>(_ name: String, budget: Duration, repeats: Int = 3,
                           sourceLocation: SourceLocation = #_sourceLocation, _ work: () throws -> T) rethrows -> T {
        let clock = ContinuousClock()
        var times: [Duration] = []
        var result: T?
        for _ in 0..<repeats {
            let start = clock.now
            result = try work()
            times.append(clock.now - start)
        }
        let median = times.sorted()[times.count / 2]
        note(name, median, budget: budget)
        #expect(median <= budget, "\(name) took \(median.seconds), over its budget of \(budget.seconds)", sourceLocation: sourceLocation)
        return result!
    }

    static func note(_ name: String, _ time: Duration, budget: Duration? = nil) {
        let line = "⏱ \(name): \(time.seconds)" + (budget.map { " (budget \($0.seconds))" } ?? "")
        print(line)
        Attachment.record(line, named: name)
    }
}

/// Measures the longest the main actor goes without getting round to a
/// task that's waiting for it, as the window would wait to handle a key.
@MainActor
final class MainActorGauge {
    private var ticker: Task<Void, Never>?
    private var longest = Duration.zero

    func start() {
        let clock = ContinuousClock()
        ticker = Task {
            var last = clock.now
            while !Task.isCancelled {
                await Task.yield()
                let now = clock.now
                longest = max(longest, now - last)
                last = now
            }
        }
    }

    func stop() -> Duration {
        ticker?.cancel()
        ticker = nil
        return longest
    }
}

extension Duration {
    var seconds: String {
        let (s, attoseconds) = components
        return (Double(s) + Double(attoseconds) / 1e18).formatted(.number.precision(.fractionLength(3))) + " s"
    }
}
