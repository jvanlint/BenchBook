import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData
import Testing

struct SearchQueryTests {
    @Test func matchesIgnoringCaseAccentsAndPunctuation() {
        let query = SearchQuery(text: "f16 décal")
        let fields = [SearchField("F-16CJ Viper"), SearchField("Decal placement guide")]
        #expect(query.matchesEveryWord(in: fields))
        #expect(query.matchesEveryWord(in: [SearchField("F-16CJ Viper")]) == false)  // every word must match
        #expect(SearchQuery(text: "36270").matchesEveryWord(in: [SearchField("FS 36270")]))
        #expect(SearchQuery(text: "xf54").matchesEveryWord(in: [SearchField("XF-54")]))
        #expect(SearchQuery(text: "  ").isEmpty)
        #expect(SearchQuery(text: "", tags: ["cockpit"]).isEmpty == false)
    }

    @Test func excerptsAroundTheMatch() {
        let text = String(repeating: "Filler words here. ", count: 10) + "The seat belts are HGW fabric.\nMore text."
        let excerpt = String(SearchSnippet.excerpt(of: text, for: SearchQuery(text: "belts")).characters)
        #expect(excerpt.hasPrefix("…"))
        #expect(excerpt.contains("seat belts are HGW fabric. More text."))

        let highlighted = SearchSnippet.highlighted("Seat Belts", for: SearchQuery(text: "belts"))
        let bold = highlighted.runs.filter { $0.inlinePresentationIntent == .stronglyEmphasized }
            .map { String(highlighted[$0.range].characters) }
        #expect(bold == ["Belts"])
    }
}

@MainActor
struct SearchIndexTests {
    let container: ModelContainer
    let folder: TemporaryFolder
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try Fixtures.makeInMemoryContainer()
        folder = try TemporaryFolder()
    }

    @Test func findsKitsByBrandNameNumberAndNotes() throws {
        let cobra = Kit(brand: "Italeri", name: "Super Cobra", scale: "1:72", number: "1234")
        cobra.notes = "Missing the decal sheet"
        let copy = Kit(brand: "Italeri", name: "Super Cobra", scale: "1:72", number: "1234")
        let spitfire = Kit(brand: "Airfix", name: "Spitfire", scale: "1:72")
        for kit in [cobra, copy, spitfire] { context.insert(kit) }
        try context.save()
        let index = SearchIndex(context: context)

        #expect(index.search(SearchQuery(text: "italeri cobra")).records(Kit.self).count == 2)
        #expect(index.search(SearchQuery(text: "1234")).records(Kit.self).count == 2)
        #expect(index.search(SearchQuery(text: "decal")).records(Kit.self).map(\.id) == [cobra.id])
        #expect(index.search(SearchQuery(text: "spitfire")).records(Kit.self).map(\.id) == [spitfire.id])
        // Tags only belong to references and build photos.
        #expect(index.search(SearchQuery(text: "cobra", tags: ["cockpit"])).records(Kit.self).isEmpty)
    }

    /// Searching off the main actor, with the index prepared in steps,
    /// finds what searching at once does (#87).
    @Test func searchingInStepsFindsTheSame() async throws {
        let spitfire = Fixtures.makeProject("Spitfire Mk IX", in: context)
        let f16 = Fixtures.makeProject("F-16CJ", in: context)
        for n in 1...30 {
            _ = try reference(.note, in: n.isMultiple(of: 2) ? spitfire : f16, title: "Seat \(n)", text: "Belts")
        }
        _ = try reference(.note, in: f16, title: "Intake")
        let query = SearchQuery(text: "seat belts")

        let stepped = try await SearchIndex(context: context).results(for: query)
        let atOnce = SearchIndex(context: context).search(query)
        #expect(stepped.projectGroups.map(\.project.name) == ["F-16CJ", "Spitfire Mk IX"])
        #expect(stepped.records(Reference.self).count == 30)
        #expect(Set(stepped.records(Reference.self).map(\.id)) == Set(atOnce.records(Reference.self).map(\.id)))
    }

    /// The next keystroke cancels a search; the index carries on for the next.
    @Test func aCancelledSearchStops() async throws {
        _ = try reference(.note, in: Fixtures.makeProject("Spitfire", in: context), title: "Seat")
        let index = SearchIndex(context: context)
        let search = Task { try await index.results(for: SearchQuery(text: "seat")) }
        search.cancel()
        await #expect(throws: CancellationError.self) { try await search.value }
        #expect(try await index.results(for: SearchQuery(text: "seat")).records(Reference.self).count == 1)
    }

    private func reference(_ kind: ReferenceKind, in project: Project, title: String? = nil, text: String? = nil,
                           tags: [String] = []) throws -> Reference {
        let reference = Reference(project: project, kind: kind, title: title, text: text)
        context.insert(reference)
        try ReferenceService(context: context, library: AssetLibrary(rootURL: folder.url)).setTags(tags, on: reference)
        try context.save()
        return reference
    }

    @Test func findsAcrossProjectsPaintsAndImageMarkups() throws {
        let spitfire = Fixtures.makeProject("Spitfire Mk IX", in: context)
        let f16 = Fixtures.makeProject("F-16CJ", in: context)
        let photo = try reference(.image, in: spitfire, title: "Cockpit walkaround", tags: ["cockpit"])
        context.insert(Markup.imageNote(on: photo, x: 0, y: 0, width: 0.1, height: 0.1, text: "Throttle quadrant"))
        let seat = Markup.imageNote(on: photo, x: 0.5, y: 0.5, width: 0.1, height: 0.1, text: "Seat belts are Sutton harness")
        context.insert(seat)
        _ = try reference(.note, in: f16, title: "Seat", text: "ACES II seat, belts in olive drab")
        _ = try reference(.webpage, in: f16, title: "Intake covers")
        try PaintService(context: context).createPaint(from: {
            var draft = PaintDraft()
            draft.brand = "Mr. Color"
            draft.code = "C307"
            draft.setStandard("FS 36320")
            return draft
        }())
        try context.save()

        let index = SearchIndex(context: context)

        // A box's text finds its image, and says which box.
        let belts = index.search(SearchQuery(text: "belts"))
        #expect(belts.projectGroups.map(\.project.name) == ["F-16CJ", "Spitfire Mk IX"])
        let hit = try #require(belts.projectGroups.last?.hits(of: Reference.self).first)
        #expect(hit.record.persistentModelID == photo.persistentModelID)
        #expect(hit.matches.map(\.kind) == [.imageNote(id: seat.id, number: 2)])

        // Words can match different parts of the same reference.
        let cockpitSeat = index.search(SearchQuery(text: "cockpit sutton"))
        #expect(cockpitSeat.records(Reference.self).map(\.id) == [photo.id])

        // Paints and projects are found too.
        let grey = index.search(SearchQuery(text: "36320"))
        #expect(grey.records(Paint.self).map(\.code) == ["C307"])
        #expect(index.search(SearchQuery(text: "spitfire")).records(Project.self).map(\.name) == ["Spitfire Mk IX"])

        // A tag token narrows to tagged references only.
        let tagged = index.search(SearchQuery(text: "seat", tags: ["cockpit"]))
        #expect(tagged.records(Reference.self).map(\.id) == [photo.id])
        #expect(tagged.records(Paint.self).isEmpty && tagged.records(Project.self).isEmpty)

        #expect(index.search(SearchQuery(text: "canopy")).isEmpty)
    }

    @Test func refreshesAfterSaving() throws {
        let project = Fixtures.makeProject("Bf 109", in: context)
        let index = SearchIndex(context: context)
        #expect(index.search(SearchQuery(text: "spinner")).isEmpty)

        let generation = index.generation
        _ = try reference(.note, in: project, text: "Spinner spiral is white")
        #expect(index.generation > generation)
        #expect(index.search(SearchQuery(text: "spinner")).count(of: Reference.self) == 1)
    }

    /// After a save, the index updates just what changed, including records
    /// whose text comes from another record: a tag, an image box, a kit.
    @Test func updatesOnlyWhatASaveChanged() throws {
        let cobra = Fixtures.makeProject("Cobra", in: context)
        let viper = Fixtures.makeProject("Viper", in: context)
        let photo = try reference(.image, in: cobra, title: "Rotor head", tags: ["detail"])
        let index = SearchIndex(context: context)
        func found(_ text: String, tags: Set<String> = []) -> SearchResults { index.search(SearchQuery(text: text, tags: tags)) }
        #expect(found("rotor").count(of: Reference.self) == 1)

        // Renaming a tag updates what's tagged with it.
        _ = try TagService(context: context).rename(try #require(photo.tags.first), to: "Hub")
        #expect(found("rotor", tags: ["hub"]).count(of: Reference.self) == 1)
        #expect(found("rotor", tags: ["detail"]).isEmpty)

        // A new box on an image finds the image.
        context.insert(Markup.imageNote(on: photo, x: 0, y: 0, width: 0.1, height: 0.1, text: "Swashplate linkage"))
        try context.save()
        #expect(found("swashplate").records(Reference.self).map(\.id) == [photo.id])

        // A kit added to a project finds the project; moving it moves that too.
        let kit = Kit(brand: "Academy", name: "AH-1Z", scale: "1:35")
        kit.project = cobra
        context.insert(kit)
        try context.save()
        #expect(found("academy").records(Project.self).map(\.name) == ["Cobra"])
        kit.project = viper
        try context.save()
        #expect(found("academy").records(Project.self).map(\.name) == ["Viper"])

        // Deleted records drop out.
        context.delete(photo)
        try context.save()
        #expect(found("rotor").isEmpty)
        #expect(found("swashplate").isEmpty)
    }

    @Test func titleMatchesComeFirst() throws {
        let project = Fixtures.makeProject("P-51D", in: context)
        let older = try reference(.note, in: project, title: "Wheel wells", text: "Zinc chromate")
        older.capturedAt = .now.addingTimeInterval(-60)
        let newer = try reference(.note, in: project, title: "Interior", text: "Wheel well doors")
        try context.save()

        let found = SearchIndex(context: context).search(SearchQuery(text: "wheel")).records(Reference.self)
        #expect(found.map(\.id) == [older.id, newer.id])
    }
}
