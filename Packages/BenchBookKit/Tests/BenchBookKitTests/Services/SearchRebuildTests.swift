import BenchBookModel
@testable import BenchBookServices
import Foundation
import SwiftData
import Testing

/// What happens while the index is being prepared in steps (#87, #89): saves,
/// a library that needs preparing again, and a search that can't wait.
/// Every record is its own step, and each test acts at a known step.
@MainActor
@Suite(.issue(89))
struct SearchRebuildTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    let index: SearchIndex
    var references: [Reference] = []

    /// One project with 40 references, "Seat 1" to "Seat 40".
    init() throws {
        container = try Fixtures.makeInMemoryContainer()
        let project = Project(name: "Spitfire")
        container.mainContext.insert(project)
        for n in 1...40 {
            let reference = Reference(project: project, kind: .note, title: "Seat \(n)")
            container.mainContext.insert(reference)
            references.append(reference)
        }
        try container.mainContext.save()
        index = SearchIndex(context: container.mainContext)
        index.stepDuration = .zero
    }

    /// Runs `action` once, after the rebuild's `step`th step: part-way
    /// through the references, which are read in one batch of 40.
    private func atStep(_ step: Int, _ action: @escaping () throws -> Void) {
        var steps = 0
        index.afterStep = { [index] in
            steps += 1
            guard steps == step else { return }
            index.afterStep = nil
            do { try action() } catch { Issue.record(error) }
        }
    }

    private func titles(_ results: SearchResults) -> Set<String> {
        Set(results.records(Reference.self).compactMap(\.title))
    }

    private func projects(_ results: SearchResults) -> [String] {
        results.records(Project.self).map(\.name)
    }

    private func seats(_ range: ClosedRange<Int>) -> Set<String> {
        Set(range.map { "Seat \($0)" })
    }

    // The project is the first record a rebuild adds, so by step 20 it's in
    // the rebuild's index under its old name.

    @Test func savesDuringARebuildAreApplied() async throws {
        atStep(20) { [context, references] in
            references[0].project?.name = "Hurricane"
            context.delete(references[0])
            references[1].title = "Intake"
            // Not there when the rebuild read the references.
            context.insert(Reference(project: references[2].project!, kind: .note, title: "Seat new"))
            try context.save()
        }

        let found = try await index.results(for: SearchQuery(text: "seat"))
        #expect(titles(found) == seats(3...40).union(["Seat new"]))
        #expect(titles(try await index.results(for: SearchQuery(text: "intake"))) == ["Intake"])
        #expect(projects(try await index.results(for: SearchQuery(text: "hurricane"))) == ["Hurricane"])
        #expect(projects(try await index.results(for: SearchQuery(text: "spitfire"))).isEmpty)
    }

    /// A library that must be prepared again part-way through a rebuild is
    /// prepared again, not taken from the rebuild that was under way.
    @Test func markingStaleDuringARebuildRebuildsAgain() async throws {
        atStep(20) { [index, references] in
            // Not saved, so only a fresh rebuild can see it.
            references[0].project?.name = "Hurricane"
            index.markStale()
        }

        #expect(projects(try await index.results(for: SearchQuery(text: "hurricane"))) == ["Hurricane"])
        #expect(titles(try await index.results(for: SearchQuery(text: "seat"))) == seats(1...40))
    }

    /// A search that can't wait replaces the rebuild under way. The search
    /// that was waiting for that rebuild carries on with the new index, and
    /// the replaced rebuild changes nothing when it stops.
    @Test func aSearchAtOnceReplacesARebuild() async throws {
        var atOnce: Task<SearchResults, Never>?
        atStep(20) { [index, references] in
            // Not saved, so only the search at once's own index sees it.
            references[0].project?.name = "Hurricane"
            // Runs at the rebuild's next step, as a search from elsewhere would.
            atOnce = Task { index.search(SearchQuery(text: "hurricane")) }
        }

        let waiting = try await index.results(for: SearchQuery(text: "hurricane"))
        #expect(projects(try #require(await atOnce?.value)) == ["Hurricane"])
        #expect(projects(waiting) == ["Hurricane"])

        // The index stays the one the search at once made, kept up to date.
        context.insert(Reference(project: references[1].project!, kind: .note, title: "Intake trunking"))
        try context.save()
        #expect(titles(try await index.results(for: SearchQuery(text: "intake"))) == ["Intake trunking"])
        #expect(projects(try await index.results(for: SearchQuery(text: "hurricane"))) == ["Hurricane"])
        #expect(titles(try await index.results(for: SearchQuery(text: "seat"))) == seats(1...40))
    }
}
