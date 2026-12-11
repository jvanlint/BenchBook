import CoreTransferable
import Foundation
import UniformTypeIdentifiers

extension UTType {
    /// Declared in Info.plist. Private to BenchBook, so a dragged tag is
    /// never mistaken for text to capture.
    public nonisolated static let benchBookTag = UTType(exportedAs: "com.jasonvanlint.benchbook.tag")
    public nonisolated static let benchBookReferences = UTType(exportedAs: "com.jasonvanlint.benchbook.references")
}

/// A tag being dragged from the sidebar.
public nonisolated struct TagDragItem: Codable, Transferable, Sendable {
    public let tagID: UUID

    public init(tagID: UUID) {
        self.tagID = tagID
    }

    public static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .benchBookTag)
    }
}

/// References being dragged from the grid.
public nonisolated struct ReferencesDragItem: Codable, Transferable, Sendable {
    public let referenceIDs: [UUID]

    public init(referenceIDs: [UUID]) {
        self.referenceIDs = referenceIDs
    }

    public static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .benchBookReferences)
    }
}
