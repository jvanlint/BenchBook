import BenchBookCore
import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData
import Testing
@testable import BenchBook

/// The one save helper every service uses, and the one asset clean-up path.
@MainActor
struct SavingTests {
    let folder: TemporaryFolder
    let library: AssetLibrary
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    private static let longAgo = Date(timeIntervalSince1970: 1_000_000)

    init() throws {
        folder = try TemporaryFolder()
        library = AssetLibrary(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
        container = try Fixtures.makeInMemoryContainer()
    }

    private func agedProject() throws -> (Project, Reference) {
        let project = Fixtures.makeProject("F-16", in: context)
        let note = Reference(project: project, kind: .note, title: "Cockpit")
        context.insert(note)
        project.updatedAt = Self.longAgo
        try context.save()
        return (project, note)
    }

    private func makeAsset(_ name: String) -> ManagedAsset {
        let asset = ManagedAsset(
            id: UUID(), originalRelativePath: "Originals/\(name)", originalFilename: name,
            mimeType: "image/jpeg", byteCount: 10, sha256: name
        )
        context.insert(asset)
        return asset
    }

    @Test func savingTheUsersEditsUpdatesTheProject() throws {
        let (project, note) = try agedProject()
        note.title = "Cockpit grey"
        try context.saveOrRollback()
        #expect(project.updatedAt > Self.longAgo)
        #expect(context.hasChanges == false)
    }

    @Test func backgroundSavesLeaveTheProjectAlone() throws {
        let (project, note) = try agedProject()
        note.title = "Fetched title"
        try context.saveOrRollback(touchingProjects: false)
        #expect(project.updatedAt == Self.longAgo)
        #expect(context.hasChanges == false)
    }

    @Test func theGivenTimeIsUsedForTheProject() throws {
        let (project, note) = try agedProject()
        let now = Date(timeIntervalSince1970: 2_000_000)
        note.title = "Cockpit grey"
        try context.saveOrRollback(now: now)
        #expect(project.updatedAt == now)
    }

    /// Editing a kit doesn't change its project's last updated date (spec).
    @Test func editingAKitLeavesItsProjectAlone() throws {
        let project = Fixtures.makeProject("F-16", in: context)
        let kit = try KitService(context: context, library: library).create(from: {
            var draft = KitDraft()
            draft.brand = "Tamiya"
            draft.name = "F-16CJ"
            return draft
        }(), in: project)
        project.updatedAt = Self.longAgo
        try context.save()

        var draft = KitDraft(kit: kit)
        draft.notes = "Wild Weasel"
        try KitService(context: context, library: library).update(kit, from: draft)
        #expect(project.updatedAt == Self.longAgo)
    }

    @Test func assetsGoOnlyWhenNothingUsesThem() throws {
        let used = makeAsset("box.jpg")
        let unused = makeAsset("old.jpg")
        let kit = Kit(brand: "Italeri", name: "Super Cobra")
        kit.picture = used
        context.insert(kit)
        try context.save()

        // The same asset twice, as when several deleted records shared it.
        try AssetCleanup(context: context, library: library).removeIfUnused([unused, used, unused])
        #expect(try context.fetch(FetchDescriptor<ManagedAsset>()).map(\.originalFilename) == ["box.jpg"])
    }

    @Test(arguments: [("  Wild Weasel \n", "Wild Weasel"), ("\t \n", nil), ("F-16", "F-16")] as [(String, String?)])
    func textIsTrimmedOrNil(text: String, expected: String?) {
        #expect(text.trimmedOrNil == expected)
        #expect(text.trimmed == (expected ?? ""))
    }
}
