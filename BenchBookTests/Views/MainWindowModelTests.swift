import BenchBookCore
import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData
import Testing
@testable import BenchBook

/// One route for the main window: `show(_:)` leaves search, selects the
/// sidebar item and leaves one record for its screen to reveal.
@MainActor
struct MainWindowModelTests {
    let window = MainWindowModel()
    let project = UUID()
    let record = UUID()

    @Test func showingARecordSelectsItsScreenAndEndsSearch() {
        window.searchText = "decals"
        window.searchTokens = [SearchTagToken(normalizedName: "cockpit", name: "Cockpit")]

        window.show(.reference(record, project: project))

        #expect(window.selection == .project(project))
        #expect(window.revealReferenceID == record)
        #expect(window.searchText.isEmpty)
        #expect(window.searchTokens.isEmpty)
    }

    @Test(arguments: [
        (Destination.kit(UUID()), SidebarItem.kits),
        (Destination.paint(UUID()), SidebarItem.paints),
    ])
    func catalogueRecordsOpenTheirCatalogue(destination: Destination, screen: SidebarItem) {
        window.show(destination)
        #expect(window.selection == screen)
    }

    @Test func onlyTheMatchingScreenSeesTheRecord() {
        window.show(.buildPhoto(record, project: project))
        #expect(window.revealBuildPhotoID == record)
        #expect(window.revealReferenceID == nil)
        #expect(window.revealAftermarketID == nil)
        #expect(window.revealKitID == nil)
        #expect(window.revealPaintID == nil)
    }

    @Test func revealingClearsTheRecordButNotTheScreen() {
        window.show(.aftermarketItem(record))
        #expect(window.selection == .aftermarket)
        // Another screen clearing its own binding changes nothing.
        window.revealReferenceID = nil
        #expect(window.revealAftermarketID == record)

        window.revealAftermarketID = nil
        #expect(window.revealAftermarketID == nil)
        #expect(window.selection == .aftermarket)
    }

    @Test func theKitsScreenCanRevealAKitItAdded() {
        window.selection = .kits
        window.revealKitID = record
        #expect(window.revealKitID == record)
        #expect(window.selection == .kits)
    }

    @Test func aRecordOutsideAnyProjectGoesNowhere() throws {
        let context = ModelContext(try Fixtures.makeInMemoryContainer())
        let loose = Reference(project: Fixtures.makeProject("F-16", in: context), kind: .note, title: "Loose")
        context.insert(loose)
        loose.project = nil
        #expect(Destination.reference(loose) == nil)

        window.selection = .tags
        window.show(Destination.reference(loose))
        #expect(window.selection == .tags)
    }
}

/// The Share and Safari extensions' lists follow the library.
@MainActor
struct ShareExtensionFeedTests {
    @Test func projectsAndTagsArePublishedAtOpeningAndAfterEachSave() throws {
        let suite = try TemporaryDefaults()
        let defaults = suite.defaults
        let directory = ProjectDirectory(defaults: defaults)
        let context = ModelContext(try Fixtures.makeInMemoryContainer())
        _ = Fixtures.makeProject("Spitfire", in: context)

        let feed = ShareExtensionFeed(context: context, directory: directory)
        #expect(directory.load().map(\.name) == ["Spitfire"])

        _ = Fixtures.makeProject("F-16", in: context)
        context.insert(Tag(name: "Cockpit", normalizedName: "cockpit"))
        try context.save()
        #expect(directory.load().map(\.name) == ["F-16", "Spitfire"])
        #expect(directory.loadTags() == ["Cockpit"])
        withExtendedLifetime(feed) {}
    }
}

/// The menu bar's commands, through the models the focused window publishes.
@MainActor
struct WindowCommandTests {
    @Test func projectCommandsNeedAProjectAndNoOpenEditor() throws {
        let container = try Fixtures.makeInMemoryContainer()
        let context = container.mainContext
        let window = MainWindowModel()
        #expect(window.canUseCommands)
        #expect(window.canUseProjectCommands == false)

        // With nothing shown, the project commands do nothing.
        window.editSelectedProject()
        window.deleteSelectedProject()
        window.addFilesToSelectedProject()
        #expect(window.editorRequest == nil)
        #expect(window.projectPendingDeletion == nil)
        #expect(window.isAddingFiles == false)

        let project = Fixtures.makeProject("F-16C", in: context)
        window.selectedProject = project
        #expect(window.canUseProjectCommands)
        window.deleteSelectedProject()
        #expect(window.projectPendingDeletion === project)
        window.exportSelectedProject()
        #expect(window.projectToExport === project)
        window.addFilesToSelectedProject()
        #expect(window.isAddingFiles)

        window.editSelectedProject()
        #expect(window.canUseCommands == false)
        #expect(window.canUseProjectCommands == false)
    }

    @Test func movingReferencesReportsInTheWindow() throws {
        let folder = try TemporaryFolder()
        let container = try Fixtures.makeInMemoryContainer()
        let context = container.mainContext
        let from = Fixtures.makeProject("F-16C", in: context)
        let to = Fixtures.makeProject("F-15E", in: context)
        let note = Reference(project: from, kind: .note)
        note.title = "Intakes"
        context.insert(note)
        try context.save()

        let window = MainWindowModel()
        window.transfer([note], to: to, mode: .move, with: ReferenceTransfer(context: context, library: AssetLibrary(rootURL: folder.url)))
        #expect(note.project === to)
        #expect(window.transferNotice?.projectID == to.id)
        #expect(window.transferError == nil)
    }

    @Test func newNoteShowsAllReferencesAndWaitsForTheEditor() throws {
        let container = try Fixtures.makeInMemoryContainer()
        let context = container.mainContext
        let workspace = WorkspaceModel(project: Fixtures.makeProject("F-16C", in: context))
        workspace.section = .paint
        workspace.referenceFilter.kind = .pdf
        #expect(workspace.canAddNote)

        workspace.newNote()
        #expect(workspace.section == .references)
        #expect(workspace.referenceFilter == ReferenceFilter())
        #expect(workspace.noteRequest != nil)
        #expect(workspace.canAddNote == false)
    }

    @Test func editTagsActsOnTheSelectionInGridOrder() {
        let gallery = GallerySelection()
        let ids = [UUID(), UUID(), UUID()]
        gallery.order = ids
        gallery.editTagsOfSelection()
        #expect(gallery.tagEditRequest == nil)

        gallery.selected = [ids[2], ids[0]]
        gallery.editTagsOfSelection()
        #expect(gallery.tagEditRequest == [ids[0], ids[2]])
    }
}
