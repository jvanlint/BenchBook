import BenchBookCore
import BenchBookModel
import Foundation
import SwiftData

/// What search knows about one record: the text it's found by, its tags,
/// the project it's listed under, and the other records that text came from.
struct SearchDocument {
    struct Part {
        let kind: SearchMatchKind
        let field: SearchField
    }

    /// Everything it's found by, in reading order.
    private(set) var parts: [Part] = []
    /// Normalised tag names. Nil for records that can't be tagged, which a
    /// tag token in the search leaves out.
    var tags: Set<String>?
    /// The project it's listed under, for kinds listed under their project.
    var project: Project?
    /// Other records its text was built from, such as its tags, image notes
    /// or a project's kits, so a change to one of them updates this record.
    var sources: Set<PersistentIdentifier> = []

    /// Adds some text, unless it's blank.
    mutating func add(_ kind: SearchMatchKind, _ text: String?) {
        if let text = text?.trimmedOrNil { parts.append(Part(kind: kind, field: SearchField(text))) }
    }

    /// Adds text that came from another record.
    mutating func add(_ kind: SearchMatchKind, _ text: String?, from source: some PersistentModel) {
        sources.insert(source.persistentModelID)
        add(kind, text)
    }
}

/// A kind of record search can find. Making a model searchable means
/// conforming it, listing it in `SearchIndex.kinds`, and giving it a row in
/// `SearchResultsView`.
protocol Searchable: PersistentModel {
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
    static var ranksTitleMatchesFirst: Bool { false }
    static var isListedUnderProject: Bool { false }

    static func searchRecords(relatedTo model: any PersistentModel) -> [Self] { [] }

    static func fetchAllForSearch(in context: ModelContext) -> [Self] {
        (try? context.fetch(FetchDescriptor<Self>())) ?? []
    }
}

