import BenchBookCore
import BenchBookModel
import Foundation
import SwiftData

/// Where in a Reference a search matched.
public nonisolated enum SearchMatchKind: Equatable, Sendable {
    case title, fileName, type, tag, link, text, note, channel, site, description
    /// The text of a box drawn on an image.
    case imageNote(id: UUID, number: Int)
    /// The text of a note, highlight or arrow on a PDF.
    case markup(id: UUID, number: Int, kind: MarkupKind)
    /// A named point in a video.
    case moment(seconds: Double)

    /// Shown before the excerpt, e.g. "Box 2" or "Description".
    @MainActor public var label: String {
        switch self {
        case .title: String(localized: "Title", bundle: #bundle)
        case .fileName: String(localized: "File Name", bundle: #bundle)
        case .type: String(localized: "Type", bundle: #bundle)
        case .tag: String(localized: "Tag", bundle: #bundle)
        case .link: String(localized: "Link", bundle: #bundle)
        case .text: String(localized: "Text", bundle: #bundle)
        case .note: String(localized: "Note", bundle: #bundle)
        case .channel: String(localized: "Channel", bundle: #bundle)
        case .site: String(localized: "Site", bundle: #bundle)
        case .description: String(localized: "Description", bundle: #bundle)
        case .imageNote(_, let number): String(localized: "Box \(number)", bundle: #bundle)
        case .markup(_, let number, let kind): String(localized: "\(kind.displayName) \(number)", bundle: #bundle, comment: "A PDF markup: its kind, such as Arrow or Note, then its number on the page.")
        case .moment(let seconds): VideoLink.format(seconds: seconds)
        }
    }

    /// Matches that need their own line in results; the rest show in the row itself.
    public var isShownAsLine: Bool {
        switch self {
        case .title, .type, .tag: false
        default: true
        }
    }
}

public nonisolated struct SearchMatch: Sendable {
    public let kind: SearchMatchKind
    public let text: String

    public init(kind: SearchMatchKind, text: String) {
        self.kind = kind
        self.text = text
    }
}

/// One record a search found, with every part that contains a searched word.
public struct SearchHit: Identifiable, Sendable {
    public let record: any Searchable
    /// In reading order.
    public let matches: [SearchMatch]

    public init(record: any Searchable, matches: [SearchMatch]) {
        self.record = record
        self.matches = matches
    }
    public var id: PersistentIdentifier { record.persistentModelID }
}

/// The hits of one kind, e.g. kits, in the order that kind lists them.
public struct SearchSection: Identifiable, Sendable {
    public let kind: any Searchable.Type
    public var hits: [SearchHit]

    public init(kind: any Searchable.Type, hits: [SearchHit]) {
        self.kind = kind
        self.hits = hits
    }
    public var id: ObjectIdentifier { ObjectIdentifier(kind) }
}

/// References and build photos found in one project.
public struct ProjectSearchGroup: Identifiable, Sendable {
    public let project: Project
    public var sections: [SearchSection]

    public init(project: Project, sections: [SearchSection]) {
        self.project = project
        self.sections = sections
    }
    public var id: PersistentIdentifier { project.persistentModelID }

    public func hits(of kind: any Searchable.Type) -> [SearchHit] {
        sections.first { $0.kind == kind }?.hits ?? []
    }
}

public struct SearchResults: Sendable {
    /// Records listed in their own section, such as kits, in `SearchIndex.kinds` order.
    public var sections: [SearchSection] = []
    /// Records listed under their project, such as references, by project name.
    public var projectGroups: [ProjectSearchGroup] = []

    public init(sections: [SearchSection] = [], projectGroups: [ProjectSearchGroup] = []) {
        self.sections = sections
        self.projectGroups = projectGroups
    }

    public var isEmpty: Bool { sections.isEmpty && projectGroups.isEmpty }

    /// Without records deleted since the search, which can't be shown.
    public func removingDeleted() -> SearchResults {
        func live(_ sections: [SearchSection]) -> [SearchSection] {
            sections.compactMap { section in
                var section = section
                section.hits.removeAll { $0.record.isDeleted || $0.record.modelContext == nil }
                return section.hits.isEmpty ? nil : section
            }
        }
        var results = self
        results.sections = live(sections)
        results.projectGroups = projectGroups.compactMap { group in
            guard !group.project.isDeleted, group.project.modelContext != nil else { return nil }
            var group = group
            group.sections = live(group.sections)
            return group.sections.isEmpty ? nil : group
        }
        return results
    }

    /// How many records of a kind were found, in sections and projects.
    public func count(of kind: any Searchable.Type) -> Int {
        let listed = sections.first { $0.kind == kind }?.hits.count ?? 0
        return listed + projectGroups.reduce(0) { $0 + $1.hits(of: kind).count }
    }

    /// The records of a kind that were found, in the order they're listed.
    public func records<T: Searchable>(_ kind: T.Type) -> [T] {
        let listed = sections.first { $0.kind == kind }?.hits ?? []
        return (listed + projectGroups.flatMap { $0.hits(of: kind) }).compactMap { $0.record as? T }
    }

    /// e.g. "2 projects · 5 references", in `SearchIndex.kinds` order.
    public var summary: String {
        SearchIndex.kinds.compactMap { kind in
            let count = count(of: kind)
            return count > 0 ? kind.searchCount(count) : nil
        }
        .joined(separator: " · ")
    }
}
