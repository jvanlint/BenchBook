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
        let container = try Fixtures.makeInMemoryContainer()
        let changes = LibraryChanges(container: container)
        let context = ModelContext(container)
        let before = changes.generation

        let project = Fixtures.makeProject("F-16", in: context)
        #expect(changes.generation > before)

        let afterInsert = changes.generation
        context.delete(project)
        try context.save()
        #expect(changes.generation > afterInsert)
    }

    /// Only the library the windows show (#92).
    @Test func anotherLibrarysSavesAreNotCounted() throws {
        let changes = LibraryChanges(container: try Fixtures.makeInMemoryContainer())
        let other = ModelContext(try Fixtures.makeInMemoryContainer())
        let before = changes.generation
        _ = Fixtures.makeProject("F-16", in: other)
        #expect(changes.generation == before)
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
