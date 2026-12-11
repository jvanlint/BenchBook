import BenchBookCore
import BenchBookModel
import Foundation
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
