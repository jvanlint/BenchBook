import BenchBookModel
import Foundation
import SwiftData
import SwiftUI

/// Starts a project's entry sheet and changes what's on it.
public struct EntrySheetService {
    public let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    /// The project's sheet, starting one if it has none.
    @discardableResult
    public func sheet(for project: Project) throws -> EntrySheet {
        if let sheet = project.entrySheet { return sheet }
        let sheet = EntrySheet(project: project)
        context.insert(sheet)
        project.entrySheet = sheet
        try save()
        return sheet
    }

    /// Adds build photos after those already on the sheet. Photos already on
    /// it, or from another project, are skipped.
    public func add(_ photos: [BuildPhoto], to sheet: EntrySheet) throws {
        var onSheet = Set(sheet.photoItems.compactMap { $0.buildPhoto?.id })
        var position = (sheet.photoItems.map(\.position).max() ?? -1) + 1
        for photo in photos where photo.project === sheet.project && onSheet.insert(photo.id).inserted {
            context.insert(EntrySheetItem(sheet: sheet, buildPhoto: photo, position: position,
                                          caption: EntrySheetRules.caption(for: photo)))
            position += 1
        }
        try save()
    }

    /// Adds reference images after those already on the sheet. Other kinds,
    /// references already on it, or from another project, are skipped.
    public func add(_ references: [Reference], to sheet: EntrySheet) throws {
        var onSheet = Set(sheet.referenceItems.compactMap { $0.reference?.id })
        var position = (sheet.referenceItems.map(\.position).max() ?? -1) + 1
        for reference in references
        where reference.project === sheet.project && EntrySheetRules.canShow(reference) && onSheet.insert(reference.id).inserted {
            context.insert(EntrySheetItem(sheet: sheet, reference: reference, position: position,
                                          caption: EntrySheetRules.caption(for: reference)))
            position += 1
        }
        try save()
    }

    /// Moves items within one section, as `List.onMove` reports it.
    public func move(_ section: [EntrySheetItem], fromOffsets source: IndexSet, toOffset destination: Int) throws {
        var ordered = section
        ordered.move(fromOffsets: source, toOffset: destination)
        for (index, item) in ordered.enumerated() where item.position != index {
            item.position = index
            item.updatedAt = .now
        }
        try save()
    }

    public func remove(_ item: EntrySheetItem) throws {
        context.delete(item)
        try save()
    }

    // MARK: Typing

    /// Changes one of the sheet's optional text fields, such as the category
    /// or the finish notes, storing an emptied field as nil. Doesn't save;
    /// call `save()` once typing pauses.
    public func setText(_ text: String, for field: ReferenceWritableKeyPath<EntrySheet, String?>, on sheet: EntrySheet) {
        let value = text.isEmpty ? nil : text
        guard sheet[keyPath: field] != value else { return }
        context.type(on: sheet, field) { sheet[keyPath: field] = value }
    }

    /// Changes the work done list. An emptied list stays empty; nil goes back
    /// to what the project suggests. Doesn't save; call `save()` once typing pauses.
    public func setWorkDone(_ text: String?, on sheet: EntrySheet) {
        guard sheet.workDone != text else { return }
        context.type(on: sheet, \EntrySheet.workDone) { sheet.workDone = text }
    }

    /// Changes a picture's caption, storing an emptied caption as nil.
    /// Doesn't save; call `save()` once typing pauses.
    public func setCaption(_ text: String, on item: EntrySheetItem) {
        let value = text.isEmpty ? nil : text
        guard item.caption != value else { return }
        context.type(on: item, \EntrySheetItem.caption) { item.caption = value }
    }

    /// Saves edits to the sheet's fields and captions.
    public func save() throws {
        guard context.hasChanges else { return }
        let now = Date.now
        for case let sheet as EntrySheet in context.changedModelsArray { sheet.updatedAt = now }
        for case let item as EntrySheetItem in context.changedModelsArray { item.updatedAt = now }
        try context.saveOrRollback(now: now)
    }
}
