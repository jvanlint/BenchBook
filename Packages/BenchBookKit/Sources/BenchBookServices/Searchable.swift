import BenchBookCore
import BenchBookModel
import Foundation
import SwiftData

/// What search knows about one record: the text it's found by, its tags,
/// the project it's listed under, and the other records that text came from.
public struct SearchDocument: Sendable {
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
    public var project: Project?
    /// Other records its text was built from, such as its tags, image notes
    /// or a project's kits, so a change to one of them updates this record.
    public var sources: Set<PersistentIdentifier> = []

    public init(parts: [Part] = [], tags: Set<String>? = nil, project: Project? = nil, sources: Set<PersistentIdentifier> = []) {
        self.parts = parts
        self.tags = tags
        self.project = project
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
    /// The order results are listed in.
    static func searchOrder(_ lhs: Self, _ rhs: Self) -> Bool
    /// Whether results that match in the title come before the rest.
    static var ranksTitleMatchesFirst: Bool { get }
    /// Listed under their project, as references are, rather than in a
    /// section of their own. One without a project isn't listed.
    static var isListedUnderProject: Bool { get }
    /// Records of this kind whose text comes partly from `model`, e.g. the
    /// reference an image note is on. Lets a new note update its reference.
    static func searchRecords(relatedTo model: any PersistentModel) -> [Self]

    var searchDocument: SearchDocument { get }
}

extension Searchable {
    public static var ranksTitleMatchesFirst: Bool { false }
    public static var isListedUnderProject: Bool { false }

    public static func searchRecords(relatedTo model: any PersistentModel) -> [Self] { [] }

    public static func fetchAllForSearch(in context: ModelContext) -> [Self] {
        (try? context.fetch(FetchDescriptor<Self>())) ?? []
    }
}

