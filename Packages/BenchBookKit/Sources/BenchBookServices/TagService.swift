import BenchBookCore
import BenchBookModel
import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Whether a tag is on all, some or none of a set of References or build photos.
public enum TagState {
    case all, some, none
}

public enum TagError: LocalizedError, Equatable {
    case emptyName

    public var errorDescription: String? {
        String(localized: "A tag needs a name.", bundle: #bundle)
    }
}

/// Owns library-wide tag changes: renaming, merging, colours, deleting,
/// and adding or removing a tag on many References or build photos at once.
public struct TagService {
    public let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    // MARK: Finding

    /// The tag with this name, ignoring case and spacing, if one exists.
    public func existingTag(named name: String) throws -> Tag? {
        let normalized = TagNames.normalize(name)
        return try context.fetch(FetchDescriptor<Tag>(predicate: #Predicate { $0.normalizedName == normalized })).first
    }

    /// The tag with this name, created if needed. Does not save.
    public func tag(named name: String) throws -> Tag {
        let cleaned = TagNames.parse(name).first ?? ""
        guard !cleaned.isEmpty else { throw TagError.emptyName }
        if let existing = try existingTag(named: cleaned) { return existing }
        let tag = Tag(name: cleaned, normalizedName: TagNames.normalize(cleaned))
        context.insert(tag)
        return tag
    }

    /// Creates an unused tag, e.g. to drag onto references later.
    @discardableResult
    public func createTag(named name: String) throws -> Tag {
        let tag = try tag(named: name)
        try save()
        return tag
    }

    // MARK: Library-wide changes

    /// Renames the tag. If another tag already has the new name, the two
    /// are merged into that one, which takes the new spelling.
    @discardableResult
    public func rename(_ tag: Tag, to newName: String) throws -> Tag {
        guard let cleaned = TagNames.parse(newName).first else { throw TagError.emptyName }
        if let existing = try existingTag(named: cleaned), existing.id != tag.id {
            existing.name = cleaned
            try merge([tag], into: existing)
            return existing
        }
        tag.name = cleaned
        tag.normalizedName = TagNames.normalize(cleaned)
        tag.updatedAt = .now
        try save()
        return tag
    }

    /// Moves every Reference and build photo from `tags` onto `target`,
    /// then deletes them. The target keeps its colour, or takes the first one it finds.
    public func merge(_ tags: [Tag], into target: Tag) throws {
        for source in tags where source.id != target.id {
            for link in Array(source.referenceLinks) {
                if let reference = link.reference, !has(target, reference) {
                    context.insert(ReferenceTag(reference: reference, tag: target))
                    reference.updatedAt = .now
                }
                context.delete(link)
            }
            for link in Array(source.buildPhotoLinks) {
                if let photo = link.photo, !has(target, photo) {
                    context.insert(BuildPhotoTag(photo: photo, tag: target))
                    photo.updatedAt = .now
                }
                context.delete(link)
            }
            if target.colorName == nil { target.colorName = source.colorName }
            context.delete(source)
        }
        target.updatedAt = .now
        try save()
    }

    /// Deletes tags and removes them from every Reference and build photo,
    /// which stay.
    public func delete(_ tags: [Tag]) throws {
        for tag in tags {
            for reference in tag.references { reference.updatedAt = .now }
            for photo in tag.buildPhotos { photo.updatedAt = .now }
            context.delete(tag)
        }
        try save()
    }

    public func setColor(_ color: TagColor?, for tags: [Tag]) throws {
        for tag in tags {
            tag.colorName = color?.rawValue
            tag.updatedAt = .now
        }
        try save()
    }

    /// Deletes tags no Reference or build photo uses. Returns how many were removed.
    @discardableResult
    public func removeUnused() throws -> Int {
        let unused = try context.fetch(FetchDescriptor<Tag>()).filter(\.isUnused)
        for tag in unused { context.delete(tag) }
        try save()
        return unused.count
    }

    // MARK: Tagging References

    public func state(of tag: Tag, on references: [Reference]) -> TagState {
        let count = references.filter { has(tag, $0) }.count
        return count == 0 ? .none : count == references.count ? .all : .some
    }

    /// Adds the tag to every Reference that doesn't have it.
    public func add(_ tag: Tag, to references: [Reference]) throws {
        for reference in references where !has(tag, reference) {
            context.insert(ReferenceTag(reference: reference, tag: tag))
            reference.updatedAt = .now
        }
        try save(touchingProjects: true)
    }

    /// Adds tags by name (comma-separated text allowed), creating new ones.
    public func addTags(named text: String, to references: [Reference]) throws {
        for name in TagNames.parse(text) {
            let tag = try tag(named: name)
            for reference in references where !has(tag, reference) {
                context.insert(ReferenceTag(reference: reference, tag: tag))
                reference.updatedAt = .now
            }
        }
        try save(touchingProjects: true)
    }

    public func remove(_ tag: Tag, from references: [Reference]) throws {
        let ids = Set(references.map(\.id))
        for link in Array(tag.referenceLinks) {
            if let reference = link.reference, ids.contains(reference.id) {
                context.delete(link)
                reference.updatedAt = .now
            }
        }
        try save(touchingProjects: true)
    }

    /// Removes the tag if every Reference has it; otherwise adds it to all.
    public func toggle(_ tag: Tag, on references: [Reference]) throws {
        if state(of: tag, on: references) == .all {
            try remove(tag, from: references)
        } else {
            try add(tag, to: references)
        }
    }

    private func has(_ tag: Tag, _ reference: Reference) -> Bool {
        reference.tagLinks.contains { $0.tag?.id == tag.id }
    }

    // MARK: Tagging build photos

    public func state(of tag: Tag, on photos: [BuildPhoto]) -> TagState {
        let count = photos.filter { has(tag, $0) }.count
        return count == 0 ? .none : count == photos.count ? .all : .some
    }

    /// Adds the tag to every build photo that doesn't have it.
    public func add(_ tag: Tag, to photos: [BuildPhoto]) throws {
        for photo in photos where !has(tag, photo) {
            context.insert(BuildPhotoTag(photo: photo, tag: tag))
            photo.updatedAt = .now
        }
        try save(touchingProjects: true)
    }

    /// Adds tags by name (comma-separated text allowed), creating new ones.
    public func addTags(named text: String, to photos: [BuildPhoto]) throws {
        for name in TagNames.parse(text) {
            let tag = try tag(named: name)
            for photo in photos where !has(tag, photo) {
                context.insert(BuildPhotoTag(photo: photo, tag: tag))
                photo.updatedAt = .now
            }
        }
        try save(touchingProjects: true)
    }

    public func remove(_ tag: Tag, from photos: [BuildPhoto]) throws {
        let ids = Set(photos.map(\.id))
        for link in Array(tag.buildPhotoLinks) {
            if let photo = link.photo, ids.contains(photo.id) {
                context.delete(link)
                photo.updatedAt = .now
            }
        }
        try save(touchingProjects: true)
    }

    /// Removes the tag if every build photo has it; otherwise adds it to all.
    public func toggle(_ tag: Tag, on photos: [BuildPhoto]) throws {
        if state(of: tag, on: photos) == .all {
            try remove(tag, from: photos)
        } else {
            try add(tag, to: photos)
        }
    }

    private func has(_ tag: Tag, _ photo: BuildPhoto) -> Bool {
        photo.tagLinks.contains { $0.tag?.id == tag.id }
    }

    /// Tagging References or build photos counts as working on their projects;
    /// changing tags themselves, such as renaming one, doesn't.
    private func save(touchingProjects: Bool = false) throws {
        try context.saveOrRollback(touchingProjects: touchingProjects)
    }
}

// MARK: - Dragging tags and References inside BenchBook
