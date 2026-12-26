import BenchBookCore
import BenchBookModel
import Foundation
import SwiftData

// What each kind of record is found by. Search lists the kinds in
// `SearchIndex.kinds`; each has a row in `SearchResultsView`.

extension Project: Searchable {
    public static var searchSectionTitle: String { String(localized: "Projects", bundle: #bundle) }
    public static func searchCount(_ count: Int) -> String { String(localized: "\(count) projects", bundle: #bundle) }

    public var searchSortKey: SearchSortKey { SearchSortKey(texts: [name]) }

    /// A project's kits are found through it, as its references are.
    public static func searchRecords(relatedTo model: any PersistentModel) -> [Project] {
        if let kit = model as? Kit { return kit.project.map { [$0] } ?? [] }
        return []
    }

    public var searchDocument: SearchDocument {
        var document = SearchDocument()
        document.add(.title, name)
        document.add(.text, subject)
        for kit in sortedKits {
            for text in [kit.brand, kit.name, kit.scale, kit.number] { document.add(.text, text, from: kit) }
        }
        document.add(.text, markingsScheme)
        document.add(.note, notes)
        return document
    }
}

extension Kit: Searchable {
    public static var searchSectionTitle: String { String(localized: "Kits", bundle: #bundle) }
    public static func searchCount(_ count: Int) -> String { String(localized: "\(count) kits", bundle: #bundle) }

    /// By brand, name and number. Copies of a kit are each listed, oldest first.
    public var searchSortKey: SearchSortKey {
        SearchSortKey(texts: [brand, name, number ?? ""], dates: [createdAt])
    }

    public var searchDocument: SearchDocument {
        var document = SearchDocument()
        document.add(.title, brand)
        document.add(.title, name)
        document.add(.text, number)
        document.add(.note, notes)
        return document
    }
}

extension Paint: Searchable {
    public static var searchSectionTitle: String { String(localized: "Paints", bundle: #bundle) }
    public static func searchCount(_ count: Int) -> String { String(localized: "\(count) paints", bundle: #bundle) }

    public var searchSortKey: SearchSortKey { SearchSortKey(texts: [brand, code]) }

    public var searchDocument: SearchDocument {
        var document = SearchDocument()
        for text in [brand, range, code, name] { document.add(.title, text) }
        document.add(.text, searchableStandard)
        document.add(.note, notes)
        return document
    }
}

extension AftermarketItem: Searchable {
    public static var searchSectionTitle: String { String(localized: "Aftermarket", bundle: #bundle) }
    public static func searchCount(_ count: Int) -> String { String(localized: "\(count) parts", bundle: #bundle) }

    public var searchSortKey: SearchSortKey { SearchSortKey(texts: [displayName]) }

    public var searchDocument: SearchDocument {
        var document = SearchDocument()
        for text in [productName, manufacturer, productNumber] { document.add(.title, text) }
        for text in [typeName, materialName, scaleCompatibility] { document.add(.type, text) }
        document.add(.note, notes)
        document.add(.link, productURL?.host())
        return document
    }
}

extension Reference: Searchable {
    public static var searchSectionTitle: String { String(localized: "References", bundle: #bundle) }
    public static func searchCount(_ count: Int) -> String { String(localized: "\(count) references", bundle: #bundle) }

    /// Title matches first, then newest first, as in the gallery.
    public static var ranksTitleMatchesFirst: Bool { true }
    public static var isListedUnderProject: Bool { true }

    public var searchSortKey: SearchSortKey { SearchSortKey(dates: [capturedAt], newestFirst: true) }

    public static func searchRecords(relatedTo model: any PersistentModel) -> [Reference] {
        switch model {
        case let link as ReferenceTag: link.reference.map { [$0] } ?? []
        case let markup as Markup: markup.reference.map { [$0] } ?? []
        case let moment as VideoMoment: moment.reference.map { [$0] } ?? []
        case let asset as ManagedAsset: asset.references
        default: []
        }
    }

    public var searchDocument: SearchDocument {
        var document = SearchDocument()
        document.projectID = project?.persistentModelID
        document.tags = Set(tags.map(\.normalizedName))
        document.add(.title, displayTitle)
        document.add(.type, kind?.displayName)
        for link in tagLinks {
            document.sources.insert(link.persistentModelID)
        }
        for tag in tags { document.add(.tag, tag.name, from: tag) }
        if let asset {
            document.sources.insert(asset.persistentModelID)
            if let filename = asset.originalFilename, filename != displayTitle { document.add(.fileName, filename) }
        }
        document.add(.link, sourcePageURL?.absoluteString)
        document.add(.text, text.flatMap { $0 == displayTitle ? nil : $0 })
        document.add(.note, note)
        document.add(.channel, videoChannel)
        document.add(.site, linkSiteName)
        document.add(.description, videoDescription ?? linkDescription)
        for (index, note) in sortedImageNotes.enumerated() {
            document.add(.imageNote(id: note.id, number: index + 1), note.text, from: note)
        }
        for (index, markup) in (kind == .image ? [] : sortedMarkups).enumerated() {
            document.add(.markup(id: markup.id, number: index + 1, kind: markup.kind), markup.text, from: markup)
        }
        for markup in markups { document.sources.insert(markup.persistentModelID) }
        for moment in sortedVideoMoments {
            document.add(.moment(seconds: moment.offsetSeconds), [moment.title, moment.note].compactMap { $0 }.joined(separator: " — "),
                         from: moment)
        }
        return document
    }
}

extension BuildPhoto: Searchable {
    public static var searchSectionTitle: String { String(localized: "Build Photos", bundle: #bundle) }
    public static func searchCount(_ count: Int) -> String { String(localized: "\(count) build photos", bundle: #bundle) }

    public static var isListedUnderProject: Bool { true }

    /// As the gallery lists them: completed first, then newest first.
    public var searchSortKey: SearchSortKey {
        SearchSortKey(rank: stage == .completed ? 0 : 1, dates: [takenAt, createdAt], newestFirst: true)
    }

    public static func searchRecords(relatedTo model: any PersistentModel) -> [BuildPhoto] {
        switch model {
        case let link as BuildPhotoTag: link.photo.map { [$0] } ?? []
        case let markup as Markup: markup.buildPhoto.map { [$0] } ?? []
        case let asset as ManagedAsset: asset.buildPhotos
        default: []
        }
    }

    public var searchDocument: SearchDocument {
        var document = SearchDocument()
        document.projectID = project?.persistentModelID
        document.tags = Set(tags.map(\.normalizedName))
        document.add(.title, caption)
        document.add(.type, String(localized: "Build Photo", bundle: #bundle))
        document.add(.type, stage.displayName)
        for link in tagLinks {
            document.sources.insert(link.persistentModelID)
        }
        for tag in tags { document.add(.tag, tag.name, from: tag) }
        if let asset {
            document.sources.insert(asset.persistentModelID)
            document.add(.fileName, asset.originalFilename)
        }
        // The whole note, when it's more than the first line shown as the title.
        if let notes, notes.trimmedOrNil != caption { document.add(.note, notes) }
        for (index, note) in sortedImageNotes.enumerated() {
            document.add(.imageNote(id: note.id, number: index + 1), note.text, from: note)
        }
        return document
    }
}

extension ChecklistItem: Searchable {
    public static var searchSectionTitle: String { String(localized: "Checklist", bundle: #bundle) }
    public static func searchCount(_ count: Int) -> String {
        String(localized: "\(count) checklist items", bundle: #bundle)
    }

    /// Listed under its project, in checklist order.
    public static var isListedUnderProject: Bool { true }

    public var searchSortKey: SearchSortKey { SearchSortKey(rank: sortIndex, dates: [createdAt]) }

    public var searchDocument: SearchDocument {
        var document = SearchDocument()
        document.projectID = project?.persistentModelID
        document.add(.title, text)
        return document
    }
}
