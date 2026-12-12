import BenchBookCore
import BenchBookModel
import Foundation
import SwiftData

/// What search knows about one record: the text it's found by, its tags,
/// the project it's listed under, and the other records that text came from.
/// Plain values only, so searching can run off the main actor.
public nonisolated struct SearchDocument: Sendable {
    public struct Part: Sendable {
        public let kind: SearchMatchKind
        public let field: SearchField

        public init(kind: SearchMatchKind, field: SearchField) {
            self.kind = kind
            self.field = field
        }
    }

    /// Everything it's found by, in reading order.
    public private(set) var parts: [Part] = []
    /// Normalised tag names. Nil for records that can't be tagged, which a
    /// tag token in the search leaves out.
    public var tags: Set<String>?
    /// The project it's listed under, for kinds listed under their project.
    public var projectID: PersistentIdentifier?
    /// Other records its text was built from, such as its tags, image notes
    /// or a project's kits, so a change to one of them updates this record.
    public var sources: Set<PersistentIdentifier> = []

    public init(
        parts: [Part] = [], tags: Set<String>? = nil, projectID: PersistentIdentifier? = nil,
        sources: Set<PersistentIdentifier> = []
    ) {
        self.parts = parts
        self.tags = tags
        self.projectID = projectID
        self.sources = sources
    }

    /// Adds some text, unless it's blank.
    public mutating func add(_ kind: SearchMatchKind, _ text: String?) {
        if let text = text?.trimmedOrNil { parts.append(Part(kind: kind, field: SearchField(text))) }
    }

    /// Adds text that came from another record.
    public mutating func add(_ kind: SearchMatchKind, _ text: String?, from source: some PersistentModel) {
        sources.insert(source.persistentModelID)
        add(kind, text)
    }
}

/// A kind of record search can find. Making a model searchable means
/// conforming it, listing it in `SearchIndex.kinds`, and giving it a row in
/// `SearchResultsView`.
public protocol Searchable: PersistentModel {
    /// Heads its section of results, e.g. "Kits".
    static var searchSectionTitle: String { get }
    /// e.g. "3 kits", for the results' summary.
    static func searchCount(_ count: Int) -> String
    /// Where it's listed among results of its kind.
    /// Whether results that match in the title come before the rest.
    static var ranksTitleMatchesFirst: Bool { get }
    /// Listed under their project, as references are, rather than in a
    /// section of their own. One without a project isn't listed.
    static var isListedUnderProject: Bool { get }
    /// Records of this kind whose text comes partly from `model`, e.g. the
    /// reference an image note is on. Lets a new note update its reference.
    static func searchRecords(relatedTo model: any PersistentModel) -> [Self]

    var searchDocument: SearchDocument { get }
    var searchSortKey: SearchSortKey { get }
}

/// Where a result is listed among others of its kind, as plain values so
/// results can be sorted off the main actor: by `rank`, then `texts` as
/// Finder sorts names, then `dates`.
public nonisolated struct SearchSortKey: Sendable {
    public var rank: Int
    public var texts: [String]
    public var dates: [Date]
    /// Later dates first, as galleries list them.
    public var newestFirst: Bool

    public init(rank: Int = 0, texts: [String] = [], dates: [Date] = [], newestFirst: Bool = false) {
        self.rank = rank
        self.texts = texts
        self.dates = dates
        self.newestFirst = newestFirst
    }

    public static func inOrder(_ lhs: SearchSortKey, _ rhs: SearchSortKey) -> Bool {
        if lhs.rank != rhs.rank { return lhs.rank < rhs.rank }
        for (a, b) in zip(lhs.texts, rhs.texts) {
            let result = a.localizedStandardCompare(b)
            if result != .orderedSame { return result == .orderedAscending }
        }
        for (a, b) in zip(lhs.dates, rhs.dates) where a != b {
            return lhs.newestFirst ? a > b : a < b
        }
        return false
    }
}

extension Searchable {
    public static var ranksTitleMatchesFirst: Bool { false }
    public static var isListedUnderProject: Bool { false }

    public static func searchRecords(relatedTo model: any PersistentModel) -> [Self] { [] }

    /// Every record of this kind, by identifier, so the index can be built a
    /// few at a time.
    public static func identifiersForSearch(in context: ModelContext) -> [PersistentIdentifier] {
        (try? context.fetchIdentifiers(FetchDescriptor<Self>())) ?? []
    }

    /// Some records of this kind, in one fetch rather than one each.
    public static func recordsForSearch(_ ids: [PersistentIdentifier], in context: ModelContext) -> [Self] {
        (try? context.fetch(FetchDescriptor<Self>(predicate: #Predicate { ids.contains($0.persistentModelID) }))) ?? []
    }
}

