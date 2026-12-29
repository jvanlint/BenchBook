import CoreGraphics
import Foundation

/// A note box as a viewer draws it: where it is on the image, its number and
/// its outline. Both apps draw these over reference images and build photos.
public nonisolated struct NoteBox: Equatable, Sendable {
    public let id: UUID
    public var rect: CGRect
    public let number: Int
    public var shape: MarkupShape

    public init(id: UUID, rect: CGRect, number: Int, shape: MarkupShape = .box) {
        self.id = id
        self.rect = rect
        self.number = number
        self.shape = shape
    }
}

extension NoteBox {
    /// The numbered boxes and ovals for an image's notes, in an image of
    /// `imageSize` (pixels on the Mac, the image view's points on iOS).
    @MainActor
    public static func boxes(for notes: [Markup], in imageSize: CGSize) -> [NoteBox] {
        notes.enumerated().map { index, note in
            NoteBox(
                id: note.id,
                rect: NoteGeometry.pixelRect(x: note.x, y: note.y, width: note.width, height: note.height, in: imageSize),
                number: index + 1,
                shape: note.shape
            )
        }
    }
}
