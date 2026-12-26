import Foundation

/// One row in the search results.
enum SearchResultID: Hashable {
    case project(UUID)
    case kit(UUID)
    case paint(UUID)
    case aftermarket(UUID)
    case reference(UUID)
    /// A box drawn on an image.
    case imageNote(reference: UUID, note: UUID)
    /// A note, highlight or arrow on a PDF.
    case markup(reference: UUID, markup: UUID)
    case moment(reference: UUID, seconds: Double)
    case buildPhoto(UUID)
    /// A box drawn on a build photo.
    case buildPhotoNote(photo: UUID, note: UUID)
    /// An item on a project's checklist (#120).
    case checklistItem(project: UUID, item: UUID)
}
