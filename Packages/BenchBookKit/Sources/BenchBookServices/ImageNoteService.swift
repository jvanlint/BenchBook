import BenchBookModel
import CoreGraphics
import Foundation
import SwiftData

/// Owns creating, moving, editing and deleting image notes, on reference
/// images and build photos. They're Markup notes whose box is in fractions
/// of the image, from its top-left corner.
public struct ImageNoteService {
    public let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    /// Adds a note for a box drawn in image pixels. Returns nil for boxes too
    /// small to be deliberate.
    @discardableResult
    public func addNote(to reference: Reference, pixelRect: CGRect, imageSize: CGSize,
                        shape: MarkupShape = .box) throws -> Markup? {
        try addNote(to: .reference(reference), pixelRect: pixelRect, imageSize: imageSize, shape: shape)
    }

    @discardableResult
    public func addNote(to image: ViewerImage, pixelRect: CGRect, imageSize: CGSize,
                        shape: MarkupShape = .box) throws -> Markup? {
        let rect = NoteGeometry.clamp(pixelRect, to: imageSize)
        guard NoteGeometry.isLargeEnough(rect) else { return nil }
        let f = NoteGeometry.fractions(of: rect, in: imageSize)
        let note = switch image {
        case .reference(let reference):
            Markup.imageNote(on: reference, x: f.x, y: f.y, width: f.width, height: f.height, shape: shape)
        case .buildPhoto(let photo):
            Markup.imageNote(on: photo, x: f.x, y: f.y, width: f.width, height: f.height, shape: shape)
        }
        context.insert(note)
        try context.saveOrRollback()
        return note
    }

    public func move(_ note: Markup, toPixelRect pixelRect: CGRect, imageSize: CGSize) throws {
        let f = NoteGeometry.fractions(of: pixelRect, in: imageSize)
        note.x = f.x
        note.y = f.y
        note.width = f.width
        note.height = f.height
        note.updatedAt = .now
        try context.saveOrRollback()
    }

    /// Changes a box to an oval or back, keeping its place, number and note.
    public func setShape(_ shape: MarkupShape, on note: Markup) throws {
        guard note.shape != shape else { return }
        note.kindRaw = shape.kindRaw
        note.updatedAt = .now
        try context.saveOrRollback()
    }

    /// Updates the text without saving; call `commit()` when editing ends.
    public func setText(_ text: String, on note: Markup) {
        guard note.text != text else { return }
        context.type(on: note, \Markup.text) {
            note.text = text
            note.updatedAt = .now
        }
    }

    public func delete(_ note: Markup) throws {
        context.delete(note)
        try context.saveOrRollback()
    }

    /// Saves pending edits, such as typed note text.
    public func commit() throws {
        guard context.hasChanges else { return }
        try context.saveOrRollback()
    }

}

extension Markup {
    /// A note on an image, with its box or oval in fractions of the image.
    public static func imageNote(on reference: Reference, x: Double, y: Double, width: Double, height: Double,
                          text: String = "", shape: MarkupShape = .box, createdAt: Date = .now) -> Markup {
        Markup(reference: reference, pageIndex: 0, kindRaw: shape.kindRaw,
               colorName: MarkupKind.note.defaultColor.rawValue,
               x: x, y: y, width: width, height: height, text: text, createdAt: createdAt)
    }

    /// A note on a build photo, with its box or oval in fractions of the photo.
    public static func imageNote(on photo: BuildPhoto, x: Double, y: Double, width: Double, height: Double,
                          text: String = "", shape: MarkupShape = .box, createdAt: Date = .now) -> Markup {
        Markup(buildPhoto: photo, pageIndex: 0, kindRaw: shape.kindRaw,
               colorName: MarkupKind.note.defaultColor.rawValue,
               x: x, y: y, width: width, height: height, text: text, createdAt: createdAt)
    }

    /// The reference image or build photo this note is on.
    public var imageID: UUID? { reference?.id ?? buildPhoto?.id }
}
