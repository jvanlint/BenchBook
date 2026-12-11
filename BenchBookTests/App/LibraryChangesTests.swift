import BenchBookModel
import Foundation
import SwiftData
import Testing
@testable import BenchBook

/// Viewer windows redraw after saves, so they learn about deletions without
/// being told.
@MainActor
struct LibraryChangesTests {
    @Test func everySaveIsCounted() throws {
        let changes = LibraryChanges()
        let context = ModelContext(try Fixtures.makeInMemoryContainer())
        let before = changes.generation

        let project = Fixtures.makeProject("F-16", in: context)
        #expect(changes.generation > before)

        let afterInsert = changes.generation
        context.delete(project)
        try context.save()
        #expect(changes.generation > afterInsert)
    }

    @Test func aDeletedImageIsNoLongerFound() throws {
        let context = ModelContext(try Fixtures.makeInMemoryContainer())
        let project = Fixtures.makeProject("F-16", in: context)
        let image = Reference(project: project, kind: .image, title: "Intake")
        context.insert(image)
        try context.save()
        #expect(ViewerImage.find(image.id, in: context) != nil)

        let id = image.id
        context.delete(image)
        try context.save()
        #expect(ViewerImage.find(id, in: context) == nil)
        #expect(ViewerImage.find([id], in: context).isEmpty)
    }
}
