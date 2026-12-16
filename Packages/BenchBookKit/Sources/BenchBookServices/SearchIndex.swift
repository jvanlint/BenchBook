import BenchBookCore
import BenchBookModel
import Foundation
import Observation
import SwiftData

/// Searches every kind of `Searchable` record, including the notes drawn on
/// images, build photos and PDFs. The searchable text is prepared once; after
/// each save, only the records the save touched are prepared again.
///
/// Records can only be read on the main actor, so the index is prepared
/// there, a few milliseconds at a time so the window keeps responding.
/// Searching itself works on plain values, off the main actor, and
/// `results(for:)` stops when its task is cancelled, as it is by the next
/// keystroke (#87).
@Observable
public final class SearchIndex {
    /// The kinds of record search finds, in the order results list them.
    public static let kinds: [any Searchable.Type] = [
        Project.self, Kit.self, Paint.self, AftermarketItem.self, Reference.self, BuildPhoto.self,
    ]

    /// Changes whenever the library is saved, so open results refresh.
    public private(set) var generation = 0

    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private var contents = Contents()
    /// Everything must be prepared again: at first, and when a save doesn't say what it changed.
    @ObservationIgnored private var needsFullRebuild = true
    /// The rebuild under way in steps, which every search waits for.
    @ObservationIgnored private var rebuild: Task<Void, Never>?
    /// Counts rebuilds, so one that's been replaced doesn't clear `rebuild`.
    @ObservationIgnored private var rebuildNumber = 0
    /// What saves have changed since the last search.
    @ObservationIgnored private var changed = Changes()
    /// Set once in `init` and read only in `deinit`, so it's never shared
    /// between threads. The observer runs as the library saves, so a search
    /// straight after a save sees the change.
    @ObservationIgnored private nonisolated(unsafe) var saveObserver: NSObjectProtocol?

    /// How long a step of a rebuild holds the main actor. Tests make it
    /// zero, so every record is its own step.
    @ObservationIgnored var stepDuration = Duration.milliseconds(8)
    /// Runs each time a rebuild in steps takes the main actor back, so tests
    /// can save or search at a known point part-way through.
    @ObservationIgnored var afterStep: (() -> Void)?
    /// How many records a rebuild fetches at once.
    static let batchSize = 50

    /// How each kind is listed, by position in `kinds`, for the matcher.
    static let listing = SearchMatcher.Listing(
        underProject: Set(kinds.indices.filter { kinds[$0].isListedUnderProject }),
        titleMatchesFirst: Set(kinds.indices.filter { kinds[$0].ranksTitleMatchesFirst })
    )

    /// Every record's document, and for each record a document's text came
    /// from, the documents that used it.
    private struct Contents {
        var entries: [PersistentIdentifier: SearchEntry] = [:]
        var users: [PersistentIdentifier: Set<PersistentIdentifier>] = [:]

        mutating func add(_ record: any Searchable, kind: Int) {
            let id = record.persistentModelID
            let document = record.searchDocument
            entries[id] = SearchEntry(kind: kind, document: document, sortKey: record.searchSortKey)
            for source in document.sources { users[source, default: []].insert(id) }
        }

        mutating func remove(_ id: PersistentIdentifier) {
            guard let entry = entries.removeValue(forKey: id) else { return }
            for source in entry.document.sources {
                users[source]?.remove(id)
                if users[source]?.isEmpty == true { users[source] = nil }
            }
        }
    }

    private struct Changes {
        var touched = Set<PersistentIdentifier>()
        var deleted = Set<PersistentIdentifier>()
        var isEmpty: Bool { touched.isEmpty && deleted.isEmpty }
    }

    public init(context: ModelContext) {
        self.context = context
        saveObserver = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: nil, queue: .main) { [weak self] note in
            let userInfo = note.userInfo ?? [:]
            func ids(_ key: ModelContext.NotificationKey) -> [PersistentIdentifier]? {
                userInfo[key.rawValue] as? [PersistentIdentifier]
            }
            let inserted = ids(.insertedIdentifiers)
            let updated = ids(.updatedIdentifiers)
            let deleted = ids(.deletedIdentifiers)
            let invalidatedAll = userInfo[ModelContext.NotificationKey.invalidatedAllIdentifiers.rawValue] != nil
            nonisolated(unsafe) let saver = note.object as? ModelContext
            MainActor.assumeIsolated {
                guard let self else { return }
                // Only this library's saves; their records can be looked up here.
                guard saver == nil || saver?.container === self.context.container else { return }
                if invalidatedAll || (inserted == nil && updated == nil && deleted == nil) {
                    self.markStale()
                } else {
                    self.recordChanges(touched: (inserted ?? []) + (updated ?? []), deleted: deleted ?? [])
                }
            }
        }
    }

    deinit {
        if let saveObserver { NotificationCenter.default.removeObserver(saveObserver) }
    }

    /// Prepares everything again at the next search.
    public func markStale() {
        needsFullRebuild = true
        generation += 1
    }

    private func recordChanges(touched: [PersistentIdentifier], deleted: [PersistentIdentifier]) {
        changed.touched.formUnion(touched)
        changed.deleted.formUnion(deleted)
        generation += 1
    }

    // MARK: Searching

    /// Searches without holding the main actor for more than a moment.
    /// Throws `CancellationError` if the task is cancelled first, so a
    /// newer search can take its place.
    public func results(for query: SearchQuery) async throws -> SearchResults {
        guard !query.isEmpty else { return SearchResults() }
        await prepareInSteps()
        try Task.checkCancellation()
        let entries = contents.entries
        let listing = Self.listing
        let found = try await BlockingWork.run { try SearchMatcher.find(query, in: entries, listing: listing) }
        try Task.checkCancellation()
        return resolve(found)
    }

    /// Searches straight away, on the main actor, preparing the whole
    /// index first if it needs it. For tests and small libraries.
    public func search(_ query: SearchQuery) -> SearchResults {
        guard !query.isEmpty else { return SearchResults() }
        prepareAtOnce()
        // Only stops early if the caller's task is cancelled, which finds nothing.
        return resolve((try? SearchMatcher.find(query, in: contents.entries, listing: Self.listing)) ?? SearchMatcher.Found())
    }

    /// Turns what was found into records, leaving out any deleted since.
    private func resolve(_ found: SearchMatcher.Found) -> SearchResults {
        func hits(_ found: [SearchMatcher.Hit]) -> [SearchHit] {
            found.compactMap { hit in
                guard let record = liveModel(hit.id) as? any Searchable else { return nil }
                return SearchHit(record: record, matches: hit.matches)
            }
        }
        func sections(_ found: [SearchMatcher.Section]) -> [SearchSection] {
            found.compactMap { section in
                let found = hits(section.hits)
                return found.isEmpty ? nil : SearchSection(kind: Self.kinds[section.kind], hits: found)
            }
        }
        var results = SearchResults()
        results.sections = sections(found.sections)
        results.projectGroups = found.projectGroups.compactMap { group in
            guard let project = liveModel(group.project) as? Project else { return nil }
            let found = sections(group.sections)
            return found.isEmpty ? nil : ProjectSearchGroup(project: project, sections: found)
        }
        return results
    }

    // MARK: Preparing

    /// Brings the index up to date, rebuilding it in steps if it needs it.
    private func prepareInSteps() async {
        while true {
            if let rebuild {
                await rebuild.value
                continue
            }
            guard needsFullRebuild else { break }
            // Not part of the caller's task, so the next keystroke doesn't
            // cancel it: the next search carries on where it is.
            rebuildNumber += 1
            let number = rebuildNumber
            rebuild = Task {
                await self.rebuildInSteps()
                if self.rebuildNumber == number { self.rebuild = nil }
            }
        }
        applyChanges()
    }

    private func prepareAtOnce() {
        // A rebuild in steps that's under way is replaced by this one.
        if needsFullRebuild || rebuild != nil {
            rebuild?.cancel()
            rebuild = nil
            rebuildNumber += 1
            needsFullRebuild = false
            changed = Changes()
            var built = Contents()
            for (kind, type) in Self.kinds.enumerated() {
                for batch in type.identifiersForSearch(in: context).chunks(of: Self.batchSize) {
                    for record in type.recordsForSearch(Array(batch), in: context) { built.add(record, kind: kind) }
                }
            }
            contents = built
        }
        applyChanges()
    }

    /// Prepares every record again, giving the main actor back every few
    /// milliseconds. Saves made meanwhile are recorded as usual and applied
    /// once it's done.
    private func rebuildInSteps() async {
        needsFullRebuild = false
        changed = Changes()
        var built = Contents()
        let clock = ContinuousClock()
        var stepStarted = clock.now
        for (kind, type) in Self.kinds.enumerated() {
            for batch in type.identifiersForSearch(in: context).chunks(of: Self.batchSize) {
                for record in type.recordsForSearch(Array(batch), in: context) where !record.isDeleted {
                    built.add(record, kind: kind)
                    if clock.now - stepStarted >= stepDuration {
                        await Task.yield()
                        afterStep?()
                        // Replaced by a search that couldn't wait.
                        if Task.isCancelled { return }
                        stepStarted = clock.now
                    }
                }
            }
        }
        contents = built
    }

    private func applyChanges() {
        guard !changed.isEmpty else { return }
        let changes = changed
        changed = Changes()
        update(changes)
    }

    /// Prepares again just the records a save touched, and those whose text
    /// came from something it touched.
    private func update(_ changes: Changes) {
        var affected = Set<PersistentIdentifier>()
        for id in changes.touched.union(changes.deleted) {
            affected.formUnion(contents.users[id] ?? [])
            if contents.entries[id] != nil { affected.insert(id) }
        }
        for id in changes.touched where !changes.deleted.contains(id) {
            guard let model = liveModel(id) else { continue }
            if model is any Searchable { affected.insert(id) }
            for kind in Self.kinds {
                affected.formUnion(kind.searchRecords(relatedTo: model).map(\.persistentModelID))
            }
        }
        for id in affected {
            contents.remove(id)
            guard !changes.deleted.contains(id), let record = liveModel(id) as? any Searchable,
                  let kind = Self.kinds.firstIndex(where: { ObjectIdentifier($0) == ObjectIdentifier(type(of: record)) })
            else { continue }
            contents.add(record, kind: kind)
        }
    }

    /// The model, unless it's been deleted.
    private func liveModel(_ id: PersistentIdentifier) -> (any PersistentModel)? {
        let model = context.model(for: id)
        return model.isDeleted || model.modelContext == nil ? nil : model
    }
}

/// One record in the index, as plain values.
nonisolated struct SearchEntry: Sendable {
    /// Its position in `SearchIndex.kinds`.
    let kind: Int
    let document: SearchDocument
    let sortKey: SearchSortKey
}

/// Finds the records that match a search, in the order results list them.
/// Works only on plain values, so it runs off the main actor.
nonisolated enum SearchMatcher {
    struct Hit: Sendable {
        let id: PersistentIdentifier
        let matches: [SearchMatch]
    }

    struct Section: Sendable {
        let kind: Int
        let hits: [Hit]
    }

    struct ProjectGroup: Sendable {
        let project: PersistentIdentifier
        let sections: [Section]
    }

    struct Found: Sendable {
        var sections: [Section] = []
        var projectGroups: [ProjectGroup] = []
    }

    /// How each kind is listed, by position in `SearchIndex.kinds`.
    struct Listing: Sendable {
        /// Listed under their project, as references are.
        let underProject: Set<Int>
        /// Matches in the title come first.
        let titleMatchesFirst: Set<Int>
    }

    private typealias Candidate = (hit: Hit, sortKey: SearchSortKey, titleMatch: Bool)

    /// Throws `CancellationError` when its task is cancelled, checking as it goes.
    static func find(_ query: SearchQuery, in entries: [PersistentIdentifier: SearchEntry], listing: Listing) throws -> Found {
        var listed: [Int: [Candidate]] = [:]
        var byProject: [PersistentIdentifier: [Int: [Candidate]]] = [:]
        for (checked, (id, entry)) in entries.enumerated() {
            if checked.isMultiple(of: 500) { try Task.checkCancellation() }
            let document = entry.document
            // A tag token leaves only tagged records that have every chosen tag.
            if !query.tags.isEmpty {
                guard let tags = document.tags, query.tags.isSubset(of: tags) else { continue }
            }
            guard query.matchesEveryWord(in: document.parts.map(\.field)) else { continue }
            let matches = document.parts
                .filter { query.matchesAnyWord($0.field) }
                .map { SearchMatch(kind: $0.kind, text: $0.field.text) }
            let candidate = (
                hit: Hit(id: id, matches: matches), sortKey: entry.sortKey,
                titleMatch: matches.contains { $0.kind == .title }
            )
            if listing.underProject.contains(entry.kind) {
                guard let project = document.projectID else { continue }
                byProject[project, default: [:]][entry.kind, default: []].append(candidate)
            } else {
                listed[entry.kind, default: []].append(candidate)
            }
        }
        try Task.checkCancellation()

        func projectName(_ id: PersistentIdentifier) -> String {
            entries[id]?.sortKey.texts.first ?? ""
        }
        var found = Found()
        found.sections = sections(from: listed, listing: listing)
        found.projectGroups = byProject
            .map { (project: $0.key, name: projectName($0.key), hits: $0.value) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            .map { ProjectGroup(project: $0.project, sections: sections(from: $0.hits, listing: listing)) }
        return found
    }

    private static func sections(from candidates: [Int: [Candidate]], listing: Listing) -> [Section] {
        candidates.keys.sorted().compactMap { kind in
            guard let found = candidates[kind], !found.isEmpty else { return nil }
            let titleFirst = listing.titleMatchesFirst.contains(kind)
            let sorted = found.sorted { lhs, rhs in
                if titleFirst, lhs.titleMatch != rhs.titleMatch { return lhs.titleMatch }
                return SearchSortKey.inOrder(lhs.sortKey, rhs.sortKey)
            }
            return Section(kind: kind, hits: sorted.map(\.hit))
        }
    }
}

private extension Array {
    func chunks(of size: Int) -> [ArraySlice<Element>] {
        stride(from: 0, to: count, by: size).map { self[$0..<Swift.min($0 + size, count)] }
    }
}
