import BenchBookModel
import Foundation

/// A note box as the canvas draws it, in image pixels.
struct NoteBox: Equatable {
    let id: UUID
    var rect: CGRect
    let number: Int
    var shape: MarkupShape = .box
}
