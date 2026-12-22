import BenchBookCore
import BenchBookModel
import Foundation
import SwiftData

/// Owns Reference edits, tags and deletion, including cleanup of stored files.
public struct ReferenceService {
    public let context: ModelContext
    public let library: AssetLibrary

    public init(context: ModelContext, library: AssetLibrary) {
        self.context = context
        self.library = library
    }

    public func updateDetails(_ reference: Reference, title: String, note: String, tagsText: String) throws {
        reference.title = title.trimmedOrNil
        reference.note = note.trimmedOrNil
        try setTags(TagNames.parse(tagsText), on: reference)
        reference.updatedAt = .now
        try context.saveOrRollback()
    }

    /// Adds a note the user wrote to `project`. Needs a title or some text.
    @discardableResult
    public func createNote(in project: Project, title: String, text: String, tagsText: String) throws -> Reference {
        guard title.trimmedOrNil != nil || text.trimmedOrNil != nil else { throw NoteError.empty }
        let reference = Reference(project: project, kind: .note)
        context.insert(reference)
        try fillNote(reference, title: title, text: text, tagsText: tagsText)
        return reference
    }

    public func updateNote(_ reference: Reference, title: String, text: String, tagsText: String) throws {
        guard title.trimmedOrNil != nil || text.trimmedOrNil != nil else { throw NoteError.empty }
        try fillNote(reference, title: title, text: text, tagsText: tagsText)
    }

    private func fillNote(_ reference: Reference, title: String, text: String, tagsText: String) throws {
        reference.title = title.trimmedOrNil
        // Keep the writer's line breaks and indentation; only trim the ends.
        reference.text = text.trimmedOrNil.map { String($0.prefix(ReferenceImporter.maxTextLength)) }
        reference.updatedAt = .now
        do {
            try setTags(TagNames.parse(tagsText), on: reference)
        } catch {
            context.rollbackKeepingTyping()
            throw error
        }
        try context.saveOrRollback()
    }

    /// Replaces the Reference's tags, reusing library Tags by normalized name.
    /// Does not save.
    public func setTags(_ names: [String], on reference: Reference) throws {
        let wanted = Dictionary(names.map { (TagNames.normalize($0), $0) }, uniquingKeysWith: { first, _ in first })

        for link in reference.tagLinks where !wanted.keys.contains(link.tag?.normalizedName ?? "") {
            context.delete(link)
        }
        let existing = Set(reference.tagLinks.compactMap { $0.tag?.normalizedName })
        let missing = wanted.filter { !existing.contains($0.key) }
        guard !missing.isEmpty else { return }

        let normalizedNames = Array(missing.keys)
        let found = try context.fetch(FetchDescriptor<Tag>(
            predicate: #Predicate { normalizedNames.contains($0.normalizedName) }
        ))
        var tagsByName = Dictionary(found.map { ($0.normalizedName, $0) }, uniquingKeysWith: { first, _ in first })

        for (normalized, name) in missing.sorted(by: { $0.key < $1.key }) {
            let tag = tagsByName[normalized] ?? {
                let tag = Tag(name: name, normalizedName: normalized)
                context.insert(tag)
                tagsByName[normalized] = tag
                return tag
            }()
            context.insert(ReferenceTag(reference: reference, tag: tag))
        }
    }

    /// Shows an image reference in its project's header and sidebar row, or
    /// none when nil.
    public func setProjectPhoto(_ reference: Reference?, for project: Project) throws {
        if let reference, !ProjectPhoto.canBe(reference) { return }
        project.projectPhotoID = reference?.id
        project.updatedAt = .now
        try context.saveOrRollback()
    }

    /// Deletes the Reference, then its stored file if nothing else uses it.
    /// A project photo stops being one.
    public func delete(_ reference: Reference) throws {
        let asset = reference.asset
        let posterURL = library.posterURL(referenceID: reference.id)
        if let project = reference.project, project.projectPhotoID == reference.id {
            project.projectPhotoID = nil
        }
        context.delete(reference)
        try context.saveOrRollback()
        try? FileManager.default.removeItem(at: posterURL)
        if let asset {
            try AssetCleanup(context: context, library: library).removeIfUnused(asset)
        }
    }

}

public enum NoteError: LocalizedError, Equatable {
    case empty

    public var errorDescription: String? {
        String(localized: "Write a title or some text for the note.", bundle: #bundle)
    }
}
