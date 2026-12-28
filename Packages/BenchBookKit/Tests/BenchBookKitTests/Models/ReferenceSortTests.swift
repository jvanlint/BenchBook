import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData
import Testing

@MainActor
@Suite(.issue(116))
struct ReferenceSortTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    let project: Project
    let refs: [Reference]

    /// Four notes, added a day apart: "Decal 10", "decal 2", "Canopy", "Wheels".
    init() throws {
        container = try Fixtures.makeInMemoryContainer()
        let context = container.mainContext
        let project = Fixtures.makeProject("F-16", in: context)
        self.project = project
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        refs = ["Decal 10", "decal 2", "Canopy", "Wheels"].enumerated().map { index, title in
            let reference = Reference(project: project, kind: .note, title: title, text: "x",
                                      capturedAt: start.addingTimeInterval(Double(index) * 86_400))
            context.insert(reference)
            return reference
        }
        try context.save()
    }

    private func titles(_ sort: ReferenceSort, ascending: Bool) -> [String] {
        ReferenceOrder.sorted(project.references, by: sort, ascending: ascending).map(\.displayTitle)
    }

    @Test func newProjectsSortByDateAddedNewestFirst() {
        #expect(project.referenceSort == .dateAdded)
        #expect(project.referencesAscending == false)
        #expect(titles(.dateAdded, ascending: false) == ["Wheels", "Canopy", "decal 2", "Decal 10"])
        #expect(titles(.dateAdded, ascending: true) == ["Decal 10", "decal 2", "Canopy", "Wheels"])
    }

    @Test func namesSortAsFinderDoes() {
        #expect(titles(.name, ascending: true) == ["Canopy", "decal 2", "Decal 10", "Wheels"])
        #expect(titles(.name, ascending: false) == ["Wheels", "Decal 10", "decal 2", "Canopy"])
    }

    @Test func unplacedReferencesFollowThePlacedOnesOldestFirst() {
        refs[3].sortIndex = 0
        refs[1].sortIndex = 1
        #expect(titles(.custom, ascending: false) == ["Wheels", "decal 2", "Decal 10", "Canopy"])
    }

    @Test func theImageViewerStepsThroughImagesInTheProjectsOrder() throws {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let images = ["Cockpit", "Ailerons", "Bomb bay"].enumerated().map { index, title in
            let image = Reference(project: project, kind: .image, title: title,
                                  capturedAt: start.addingTimeInterval(Double(index) * 86_400))
            context.insert(image)
            return image
        }
        try context.save()
        func steps() -> [String] {
            let ids = ViewerImage.reference(images[0]).siblingIDs
            return ids.compactMap { id in images.first { $0.id == id }?.displayTitle }
        }
        // Only images, newest first by default, and the notes are skipped.
        #expect(ViewerImage.reference(images[0]).siblingIDs.count == 3)
        #expect(steps() == ["Bomb bay", "Ailerons", "Cockpit"])

        let service = ProjectService(context: context)
        try service.setReferenceSort(.name, for: project)
        #expect(steps() == ["Ailerons", "Bomb bay", "Cockpit"])

        try service.setReferenceSort(.custom, for: project)
        images[2].sortIndex = 0
        images[0].sortIndex = 1
        images[1].sortIndex = 2
        #expect(steps() == ["Bomb bay", "Cockpit", "Ailerons"])
    }

    @Test func pdfsStepThroughOnlyPDFsInTheProjectsOrder() throws {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let pdfs = ["Instructions", "Decal sheet"].enumerated().map { index, title in
            let pdf = Reference(project: project, kind: .pdf, title: title,
                                capturedAt: start.addingTimeInterval(Double(index) * 86_400))
            context.insert(pdf)
            return pdf
        }
        try context.save()
        #expect(pdfs[0].projectSiblings.map(\.displayTitle) == ["Decal sheet", "Instructions"])
        try ProjectService(context: context).setReferenceSort(.name, for: project)
        #expect(pdfs[0].projectSiblings.map(\.displayTitle) == ["Decal sheet", "Instructions"])
        try ProjectService(context: context).setReferencesAscending(false, for: project)
        #expect(pdfs[1].projectSiblings.map(\.displayTitle) == ["Instructions", "Decal sheet"])
    }

    @Test func choosingASortStartsInItsOwnDirection() throws {
        let service = ProjectService(context: context)
        let updated = project.updatedAt
        try service.setReferenceSort(.name, for: project)
        #expect(project.referenceSortRaw == "name" && project.referencesAscending)
        try service.setReferencesAscending(false, for: project)
        #expect(project.referenceSortAscending == false)
        // Choosing the same sort again keeps its direction.
        try service.setReferenceSort(.name, for: project)
        #expect(project.referencesAscending == false)
        try service.setReferenceSort(.dateAdded, for: project)
        #expect(project.referenceSortRaw == nil && project.referenceSortAscending == nil)
        // Arranging isn't work on the build.
        #expect(project.updatedAt == updated)
    }

    @Test func arrangingNumbersEveryReferenceAndSortsByCustom() throws {
        let service = ProjectService(context: context)
        try service.arrangeReferences(of: project, in: [refs[2].id, refs[0].id])
        #expect(project.referenceSort == .custom)
        // The two left out follow in their old custom order: oldest added first.
        #expect(titles(.custom, ascending: true) == ["Canopy", "Decal 10", "decal 2", "Wheels"])
        #expect(refs.map(\.sortIndex) == [1, 2, 0, 3])
    }

    @Test func movedTilesLandBesideTheTarget() {
        let (a, b, c, d, e) = (UUID(), UUID(), UUID(), UUID(), UUID())
        let order = [a, b, c, d, e]
        #expect(ReferenceOrder.moving([a], .after(c), in: order) == [b, c, a, d, e])
        #expect(ReferenceOrder.moving([d, b], .before(a), in: order) == [b, d, a, c, e])
        // Dropped on itself, or where it already is: nothing changes.
        #expect(ReferenceOrder.moving([b], .before(b), in: order) == nil)
        #expect(ReferenceOrder.moving([b], .before(c), in: order) == nil)
        // While filtered, hidden c stays put between the visible ones.
        #expect(ReferenceOrder.moving([e], .after(b), in: order) == [a, b, e, c, d])
    }

    @Test func moveToStartAndEndUseTheVisibleTiles() {
        let (a, b, c, d) = (UUID(), UUID(), UUID(), UUID())
        let order = [a, b, c, d]
        #expect(ReferenceOrder.moving([c], toEnd: false, visible: order, in: order) == [c, a, b, d])
        #expect(ReferenceOrder.moving([a], toEnd: true, visible: order, in: order) == [b, c, d, a])
        // Filtered to b and d: Move to Start puts d before b, after hidden a.
        #expect(ReferenceOrder.moving([d], toEnd: false, visible: [b, d], in: order) == [a, d, b, c])
        #expect(ReferenceOrder.moving([a, b, c, d], toEnd: true, visible: order, in: order) == nil)
    }

    @Test func aMovedReferenceJoinsTheEndOfItsNewProject() throws {
        refs[0].sortIndex = 0
        let other = Fixtures.makeProject("Spitfire", in: context)
        let library = AssetLibrary(rootURL: URL(filePath: NSTemporaryDirectory()).appending(path: UUID().uuidString))
        _ = try ReferenceTransfer(context: context, library: library).transfer([refs[0]], to: other, mode: .move)
        #expect(refs[0].sortIndex == nil)
    }
}
