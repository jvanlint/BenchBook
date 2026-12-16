import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData
import Testing

/// The one way the app and its services hear about saves (#92).
@MainActor
@Suite(.issue(92))
struct LibrarySaveObserverTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try Fixtures.makeInMemoryContainer()
    }

    private final class Saves { var list: [LibrarySaveObserver.Save] = [] }

    @Test func reportsWhatEachSaveChangedAsItHappens() throws {
        let saves = Saves()
        let observer = LibrarySaveObserver(container: container) { saves.list.append($0) }

        let project = Fixtures.makeProject("F-16", in: context)
        let id = project.persistentModelID
        #expect(saves.list.count == 1)
        #expect(saves.list.last?.saysWhatChanged == true)
        #expect(saves.list.last?.inserted.count == 1)

        project.name = "F-16CJ"
        try context.save()
        #expect(saves.list.last?.updated == [id])

        context.delete(project)
        try context.save()
        #expect(saves.list.last?.deleted == [id])
        withExtendedLifetime(observer) {}
    }

    @Test func aLibraryHearsAllItsContextsButNoOtherLibrary() throws {
        let saves = Saves()
        let observer = LibrarySaveObserver(container: container) { saves.list.append($0) }

        _ = Fixtures.makeProject("F-16", in: ModelContext(container))
        #expect(saves.list.count == 1)
        _ = Fixtures.makeProject("Mustang", in: ModelContext(try Fixtures.makeInMemoryContainer()))
        #expect(saves.list.count == 1)
        withExtendedLifetime(observer) {}
    }

    @Test func aContextHearsOnlyItsOwnSaves() throws {
        let saves = Saves()
        let observer = LibrarySaveObserver(context: context) { saves.list.append($0) }

        _ = Fixtures.makeProject("F-16", in: ModelContext(container))
        #expect(saves.list.isEmpty)
        _ = Fixtures.makeProject("Mustang", in: context)
        #expect(saves.list.count == 1)
        withExtendedLifetime(observer) {}
    }

    @Test func releasingTheObserverStopsIt() throws {
        let saves = Saves()
        var observer: LibrarySaveObserver? = LibrarySaveObserver(container: container) { saves.list.append($0) }
        _ = Fixtures.makeProject("F-16", in: context)
        observer = nil
        _ = Fixtures.makeProject("Mustang", in: context)
        #expect(saves.list.count == 1)
        #expect(observer == nil)
    }

    @Test func aSaveThatDoesNotSayWhatChangedSaysSo() {
        let save = LibrarySaveObserver.Save([
            ModelContext.NotificationKey.invalidatedAllIdentifiers.rawValue: [PersistentIdentifier](),
        ])
        #expect(!save.saysWhatChanged)
        #expect(!LibrarySaveObserver.Save([:]).saysWhatChanged)
    }
}
