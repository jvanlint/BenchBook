import CoreTransferable
import Foundation
import UniformTypeIdentifiers

extension UTType {
    /// Declared in Info.plist. Private to BenchBook, so a dragged tag is
    /// never mistaken for text to capture.
    nonisolated static let benchBookTag = UTType(exportedAs: "com.jasonvanlint.benchbook.tag")
    nonisolated static let benchBookReferences = UTType(exportedAs: "com.jasonvanlint.benchbook.references")
}

/// A tag being dragged from the sidebar.
nonisolated struct TagDragItem: Codable, Transferable {
    let tagID: UUID

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .benchBookTag)
    }
}

/// References being dragged from the grid.
nonisolated struct ReferencesDragItem: Codable, Transferable {
    let referenceIDs: [UUID]

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .benchBookReferences)
    }
}
