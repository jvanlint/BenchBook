import Foundation
import SwiftData

/// An image the viewer and comparison window can show: a reference image
/// or a build photo. Both keep their original in a ManagedAsset and can have
/// numbered note boxes. Windows open by ID, which can be either.
public enum ViewerImage: Identifiable {
    case reference(Reference)
    case buildPhoto(BuildPhoto)

    public var id: UUID {
        switch self {
        case .reference(let reference): reference.id
        case .buildPhoto(let photo): photo.id
        }
    }

    public var displayTitle: String {
        switch self {
        case .reference(let reference): reference.displayTitle
        case .buildPhoto(let photo): photo.displayTitle
        }
    }

    public var project: Project? {
        switch self {
        case .reference(let reference): reference.project
        case .buildPhoto(let photo): photo.project
        }
    }

    public var asset: ManagedAsset? {
        switch self {
        case .reference(let reference): reference.asset
        case .buildPhoto(let photo): photo.asset
        }
    }

    /// Note boxes in the order they were added, which is also their number.
    public var sortedImageNotes: [Markup] {
        switch self {
        case .reference(let reference): reference.sortedImageNotes
        case .buildPhoto(let photo): photo.sortedImageNotes
        }
    }

    public var tags: [Tag] {
        switch self {
        case .reference(let reference): reference.tags
        case .buildPhoto(let photo): photo.tags
        }
    }

    /// When it was added to BenchBook.
    public var addedAt: Date {
        switch self {
        case .reference(let reference): reference.capturedAt
        case .buildPhoto(let photo): photo.createdAt
        }
    }

    /// The images to step through with previous and next, in the order the
    /// project shows them: its reference images in the References tab's
    /// sort order, or its build photos in gallery order.
    public var siblingIDs: [UUID] {
        switch self {
        case .reference(let reference):
            if let project = reference.project {
                ReferenceOrder.sorted(
                    project.references.filter { $0.kind == .image },
                    by: project.referenceSort, ascending: project.referencesAscending
                ).map(\.id)
            } else {
                [reference.id]
            }
        case .buildPhoto(let photo):
            (photo.project?.sortedBuildPhotos ?? []).map(\.id)
        }
    }

    // MARK: Finding

    /// The image with this ID: a reference image or a build photo.
    @MainActor
    public static func find(_ id: UUID, in context: ModelContext) -> ViewerImage? {
        find([id], in: context).first
    }

    /// The images among `ids`, in that order. IDs of references that
    /// aren't images, or of deleted items, are left out.
    @MainActor
    public static func find(_ ids: [UUID], in context: ModelContext) -> [ViewerImage] {
        guard !ids.isEmpty else { return [] }
        let references = (try? context.fetch(FetchDescriptor<Reference>(predicate: #Predicate { ids.contains($0.id) }))) ?? []
        let photos = (try? context.fetch(FetchDescriptor<BuildPhoto>(predicate: #Predicate { ids.contains($0.id) }))) ?? []
        var byID: [UUID: ViewerImage] = [:]
        for reference in references where reference.kind == .image { byID[reference.id] = .reference(reference) }
        for photo in photos { byID[photo.id] = .buildPhoto(photo) }
        return ids.compactMap { byID[$0] }
    }
}
