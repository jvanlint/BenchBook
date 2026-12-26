import BenchBookCore
import BenchBookModel
import Foundation
import SwiftData

/// Adds, edits, ticks, rearranges and deletes a project's checklist items
/// (#120). Each change saves, and counts as work on the project.
@MainActor
public struct ChecklistService {
    /// The longest an item's text can be.
    public static let maximumLength = 500

    private let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    /// Adds an item at the end of the list. Returns nil for blank text.
    @discardableResult
    public func add(_ text: String, to project: Project) throws -> ChecklistItem? {
        guard let text = Self.cleaned(text) else { return nil }
        let next = (project.checklistItems.map(\.sortIndex).max() ?? -1) + 1
        let item = ChecklistItem(project: project, text: text, sortIndex: next)
        context.insert(item)
        try context.saveOrRollback()
        return item
    }

    /// Changes the text. Clearing it deletes the item, as in Reminders.
    public func setText(_ text: String, on item: ChecklistItem) throws {
        guard let text = Self.cleaned(text) else {
            try delete([item])
            return
        }
        guard text != item.text else { return }
        item.text = text
        item.updatedAt = .now
        try context.saveOrRollback()
    }

    public func setDone(_ isDone: Bool, on item: ChecklistItem) throws {
        guard item.isDone != isDone else { return }
        item.isDone = isDone
        item.updatedAt = .now
        try context.saveOrRollback()
    }

    /// Moves items as a list's drag does: `offsets` and `destination` index
    /// `shown`, the items on screen in order (all of them, or only the
    /// unticked ones). Items not shown keep their places around them.
    public func move(fromOffsets offsets: IndexSet, toOffset destination: Int, shown: [ChecklistItem],
                     in project: Project) throws {
        // As SwiftUI's Array.move: the moved items, in order, go before what
        // was at `destination`.
        let moved = offsets.compactMap { shown.indices.contains($0) ? shown[$0] : nil }
        var visible = shown.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
        let insertAt = destination - offsets.count { $0 < destination }
        visible.insert(contentsOf: moved, at: min(max(insertAt, 0), visible.count))
        // Put the shown items back into the slots they held, in their new order.
        var all = project.sortedChecklist
        let shownIDs = Set(shown.map(\.id))
        var next = visible.makeIterator()
        for index in all.indices where shownIDs.contains(all[index].id) {
            if let item = next.next() { all[index] = item }
        }
        for (index, item) in all.enumerated() where item.sortIndex != index {
            item.sortIndex = index
        }
        try context.saveOrRollback()
    }

    public func delete(_ items: [ChecklistItem]) throws {
        guard !items.isEmpty else { return }
        for item in items { context.delete(item) }
        try context.saveOrRollback()
    }

    /// One line, trimmed and kept to the maximum length; nil when blank.
    static func cleaned(_ text: String) -> String? {
        let line = text.components(separatedBy: .newlines).joined(separator: " ").trimmed
        return line.isEmpty ? nil : String(line.prefix(maximumLength))
    }
}
