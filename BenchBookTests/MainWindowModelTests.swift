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
        window.show(.aftermarketItem(record, project: project))
        // Another screen clearing its own binding changes nothing.
        window.revealReferenceID = nil
        #expect(window.revealAftermarketID == record)

        window.revealAftermarketID = nil
        #expect(window.revealAftermarketID == nil)
        #expect(window.selection == .project(project))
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
        let suite = "BenchBookTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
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
