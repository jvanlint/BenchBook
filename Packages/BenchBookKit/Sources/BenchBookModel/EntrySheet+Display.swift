import BenchBookCore
import Foundation

/// The competition class an entry is in. Stored as `EntrySheet.entryClassRaw`.
public nonisolated enum EntryClass: String, CaseIterable, Identifiable, Sendable {
    /// No limits on changes or aftermarket parts.
    case open
    /// Built from one kit's parts, with only the changes the show allows.
    case outOfBox

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .open: String(localized: "Open", bundle: #bundle)
        case .outOfBox: String(localized: "Out of Box", bundle: #bundle)
        }
    }
}

extension EntrySheet {
    /// Unknown values, e.g. from a newer version, read as Open and are kept.
    public var entryClass: EntryClass {
        get { EntryClass(rawValue: entryClassRaw) ?? .open }
        set { entryClassRaw = newValue.rawValue }
    }

    /// The name on the cover: the sheet's own, or the project's.
    public var displayModelName: String {
        modelName?.trimmedOrNil ?? project?.name ?? ""
    }

    /// The build photos chosen, in the order they're printed.
    public var photoItems: [EntrySheetItem] {
        items.filter { $0.buildPhoto != nil }.sorted(by: EntrySheetItem.inOrder)
    }

    /// The reference images chosen, in the order they're printed.
    public var referenceItems: [EntrySheetItem] {
        items.filter { $0.reference != nil }.sorted(by: EntrySheetItem.inOrder)
    }

    /// The work done list as printed: as the user wrote it, or, until they
    /// edit it, what the project suggests.
    @MainActor
    public var workDoneText: String {
        workDone ?? project.map(EntrySheetRules.suggestedWorkDone(for:)) ?? ""
    }
}

extension EntrySheetItem {
    /// By position, then when added.
    public static func inOrder(_ lhs: EntrySheetItem, _ rhs: EntrySheetItem) -> Bool {
        if lhs.position != rhs.position { return lhs.position < rhs.position }
        if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}

/// What an entry sheet starts with, kept apart from the views so it's testable.
public enum EntrySheetRules {
    /// One line per aftermarket part fitted or being fitted (owned, WIP or Built), and
    /// one per kit when it builds from more than one, e.g.
    /// "• Eduard Cockpit set (FE1234) · Cockpit and interior, Photo-etch".
    /// Empty when there's nothing to list.
    public static func suggestedWorkDone(for project: Project) -> String {
        var lines: [String] = []
        let kits = project.sortedKits
        if kits.count > 1 {
            lines += kits.map { String(localized: "Parts from \($0.displayName)", bundle: #bundle) }
        }
        for item in project.sortedAftermarketItems where item.isInUse {
            var line = item.displayName
            if let number = item.productNumber?.trimmedOrNil { line += " (\(number))" }
            var details: [String] = []
            if let type = item.type, type != .other { details.append(type.displayName) }
            if !item.materialName.isEmpty { details.append(item.materialName) }
            if !details.isEmpty { line += " · " + details.joined(separator: ", ") }
            lines.append(line)
        }
        return lines.map { "• " + $0 }.joined(separator: "\n")
    }

    /// A new item's caption: the first line of a build photo's notes, or a
    /// reference's note.
    public static func caption(for photo: BuildPhoto) -> String? { photo.caption }

    /// The reference's note without its Markdown marks (#129).
    public static func caption(for reference: Reference) -> String? {
        reference.note.flatMap { MarkdownNotes.plainText($0).trimmedOrNil }
    }

    /// Only images can be printed on the sheet.
    public static func canShow(_ reference: Reference) -> Bool { reference.kind == .image && reference.asset != nil }
}
