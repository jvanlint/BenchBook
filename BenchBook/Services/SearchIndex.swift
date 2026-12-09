import Foundation
import Observation
import SwiftData

/// Where in a Reference a search matched.
enum SearchMatchKind: Equatable {
    case title, fileName, type, tag, link, text, note, channel, site, description
    /// The text of a box drawn on an image.
    case imageNote(id: UUID, number: Int)
    /// The text of a note, highlight or arrow on a PDF.
    case markup(id: UUID, number: Int, kind: MarkupKind)
    /// A named point in a video.
    case moment(seconds: Double)

    /// Shown before the excerpt, e.g. "Box 2" or "Description".
    var label: String {
        switch self {
        case .title: String(localized: "Title")
        case .fileName: String(localized: "File Name")
        case .type: String(localized: "Type")
        case .tag: String(localized: "Tag")
        case .link: String(localized: "Link")
        case .text: String(localized: "Text")
        case .note: String(localized: "Note")
        case .channel: String(localized: "Channel")
        case .site: String(localized: "Site")
        case .description: String(localized: "Description")
        case .imageNote(_, let number): String(localized: "Box \(number)")
        case .markup(_, let number, let kind): "\(kind.displayName) \(number)"
        case .moment(let seconds): VideoLink.format(seconds: seconds)
        }
    }

    /// Matches that need their own line in results; the rest show in the row itself.
    var isShownAsLine: Bool {
        switch self {
        case .title, .type, .tag: false
        default: true
        }
    }
}

struct SearchMatch {
    let kind: SearchMatchKind
    let text: String
}

/// One record a search found, with every part that contains a searched word.
struct SearchHit: Identifiable {
    let record: any Searchable
    /// In reading order.
    let matches: [SearchMatch]
    var id: PersistentIdentifier { record.persistentModelID }
}

/// The hits of one kind, e.g. kits, in the order that kind lists them.
struct SearchSection: Identifiable {
    let kind: any Searchable.Type
    var hits: [SearchHit]
    var id: ObjectIdentifier { ObjectIdentifier(kind) }
}

/// References and build photos found in one project.
struct ProjectSearchGroup: Identifiable {
    let project: Project
    var sections: [SearchSection]
    var id: PersistentIdentifier { project.persistentModelID }

    func hits(of kind: any Searchable.Type) -> [SearchHit] {
        sections.first { $0.kind == kind }?.hits ?? []
    }
}

struct SearchResults {
    /// Records listed in their own section, such as kits, in `SearchIndex.kinds` order.
    var sections: [SearchSection] = []
    /// Records listed under their project, such as references, by project name.
    var projectGroups: [ProjectSearchGroup] = []

    var isEmpty: Bool { sections.isEmpty && projectGroups.isEmpty }

    /// How many records of a kind were found, in sections and projects.
    func count(of kind: any Searchable.Type) -> Int {
        let listed = sections.first { $0.kind == kind }?.hits.count ?? 0
        return listed + projectGroups.reduce(0) { $0 + $1.hits(of: kind).count }
    }

    /// The records of a kind that were found, in the order they're listed.
    func records<T: Searchable>(_ kind: T.Type) -> [T] {
        let listed = sections.first { $0.kind == kind }?.hits ?? []
        return (listed + projectGroups.flatMap { $0.hits(of: kind) }).compactMap { $0.record as? T }
    }

    /// e.g. "2 projects · 5 references", in `SearchIndex.kinds` order.
    var summary: String {
        SearchIndex.kinds.compactMap { kind in
            let count = count(of: kind)
            return count > 0 ? kind.searchCount(count) : nil
        }
        .joined(separator: " · ")
    }
}

/// Searches every kind of `Searchable` record, including the notes drawn on
/// images, build photos and PDFs. The searchable text is prepared once; after
/// each save, only the records the save touched are prepared again, so
/// typing stays fast.
@Observable
final class SearchIndex {
    /// The kinds of record search finds, in the order results list them.
    static let kinds: [any Searchable.Type] = [
        Project.self, Kit.self, Paint.self, AftermarketItem.self, Reference.self, BuildPhoto.self,
    ]

    /// Changes whenever the library is saved, so open results refresh.
    private(set) var generation = 0

    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private var entries: [PersistentIdentifier: Entry] = [:]
    /// For each record a document's text came from, the documents that used it.
    @ObservationIgnored private var users: [PersistentIdentifier: Set<PersistentIdentifier>] = [:]
    /// Everything must be prepared again: at first, and when a save doesn't say what it changed.
    @ObservationIgnored private var needsFullRebuild = true
    /// What saves have changed since the last search.
    @ObservationIgnored private var changed = Changes()
    /// Set once in `init` and read only in `deinit`, so it's never shared
    /// between threads. The observer runs as the library saves, so a search
    /// straight after a save sees the change.
    @ObservationIgnored private nonisolated(unsafe) var saveObserver: NSObjectProtocol?

    private struct Entry {
        let record: any Searchable
        let document: SearchDocument
    }

    private struct Changes {
        var touched = Set<PersistentIdentifier>()
        var deleted = Set<PersistentIdentifier>()
        var isEmpty: Bool { touched.isEmpty && deleted.isEmpty }
    }

    init(context: ModelContext) {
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
    func markStale() {
        needsFullRebuild = true
        generation += 1
    }

    private func recordChanges(touched: [PersistentIdentifier], deleted: [PersistentIdentifier]) {
        changed.touched.formUnion(touched)
        changed.deleted.formUnion(deleted)
        generation += 1
    }

    func search(_ query: SearchQuery) -> SearchResults {
        guard !query.isEmpty else { return SearchResults() }
        prepare()

        var listed: [ObjectIdentifier: [SearchHit]] = [:]
        var byProject: [PersistentIdentifier: (project: Project, hits: [ObjectIdentifier: [SearchHit]])] = [:]
        for entry in entries.values {
            let document = entry.document
            // A tag token leaves only tagged records that have every chosen tag.
            if !query.tags.isEmpty {
                guard let tags = document.tags, query.tags.isSubset(of: tags) else { continue }
            }
            guard query.matchesEveryWord(in: document.parts.map(\.field)) else { continue }
            let matches = document.parts
                .filter { query.matchesAnyWord($0.field) }
                .map { SearchMatch(kind: $0.kind, text: $0.field.text) }
            let hit = SearchHit(record: entry.record, matches: matches)
            let kind = type(of: entry.record)
            if kind.isListedUnderProject {
                guard let project = document.project else { continue }
                byProject[project.persistentModelID, default: (project, [:])].hits[ObjectIdentifier(kind), default: []].append(hit)
            } else {
                listed[ObjectIdentifier(kind), default: []].append(hit)
            }
        }

        var results = SearchResults()
        results.sections = Self.sections(from: listed)
        results.projectGroups = byProject.values
            .sorted { $0.project.name.localizedStandardCompare($1.project.name) == .orderedAscending }
            .map { ProjectSearchGroup(project: $0.project, sections: Self.sections(from: $0.hits)) }
        return results
    }

    private static func sections(from hits: [ObjectIdentifier: [SearchHit]]) -> [SearchSection] {
        kinds.compactMap { kind in
            guard let found = hits[ObjectIdentifier(kind)], !found.isEmpty else { return nil }
            return SearchSection(kind: kind, hits: sorted(found, as: kind))
        }
    }

    private static func sorted<T: Searchable>(_ hits: [SearchHit], as kind: T.Type) -> [SearchHit] {
        hits.sorted { lhs, rhs in
            if T.ranksTitleMatchesFirst {
                let lhsTitle = lhs.matches.contains { $0.kind == .title }
                let rhsTitle = rhs.matches.contains { $0.kind == .title }
                if lhsTitle != rhsTitle { return lhsTitle }
            }
            guard let a = lhs.record as? T, let b = rhs.record as? T else { return false }
            return T.searchOrder(a, b)
        }
    }

    // MARK: Preparing

    private func prepare() {
        if needsFullRebuild {
            needsFullRebuild = false
            changed = Changes()
            entries = [:]
            users = [:]
            for kind in Self.kinds {
                for record in kind.fetchAllForSearch(in: context) { add(record) }
            }
        } else if !changed.isEmpty {
            let changes = changed
            changed = Changes()
            update(changes)
        }
    }

    /// Prepares again just the records a save touched, and those whose text
    /// came from something it touched.
    private func update(_ changes: Changes) {
        var affected = Set<PersistentIdentifier>()
        for id in changes.touched.union(changes.deleted) {
            affected.formUnion(users[id] ?? [])
            if entries[id] != nil { affected.insert(id) }
        }
        for id in changes.touched where !changes.deleted.contains(id) {
            guard let model = liveModel(id) else { continue }
            if model is any Searchable { affected.insert(id) }
            for kind in Self.kinds {
                affected.formUnion(kind.searchRecords(relatedTo: model).map(\.persistentModelID))
            }
        }
        for id in affected {
            remove(id)
            if !changes.deleted.contains(id), let record = liveModel(id) as? any Searchable { add(record) }
        }
    }

    /// The model, unless it's been deleted.
    private func liveModel(_ id: PersistentIdentifier) -> (any PersistentModel)? {
        let model = context.model(for: id)
        return model.isDeleted || model.modelContext == nil ? nil : model
    }

    private func add(_ record: any Searchable) {
        let id = record.persistentModelID
        let document = record.searchDocument
        entries[id] = Entry(record: record, document: document)
        for source in document.sources { users[source, default: []].insert(id) }
    }

    private func remove(_ id: PersistentIdentifier) {
        guard let entry = entries.removeValue(forKey: id) else { return }
        for source in entry.document.sources {
            users[source]?.remove(id)
            if users[source]?.isEmpty == true { users[source] = nil }
        }
    }
}
