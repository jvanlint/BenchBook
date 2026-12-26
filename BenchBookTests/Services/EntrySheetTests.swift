import BenchBookCore
import BenchBookModel
import BenchBookServices
import Foundation
import PDFKit
import SwiftData
import Testing
@testable import BenchBook

/// Competition entry sheets (#56).
@Suite(.issue(56))
@MainActor
struct EntrySheetTests {
    let folder: TemporaryFolder
    let library: AssetLibrary
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    var service: EntrySheetService { EntrySheetService(context: context) }
    /// Counts photos made, so each is a different file.
    private final class Counter { var value = 0 }
    private let photos = Counter()

    init() throws {
        folder = try TemporaryFolder()
        library = AssetLibrary(rootURL: folder.url.appending(path: "Library", directoryHint: .isDirectory))
        container = try Fixtures.makeInMemoryContainer()
    }

    private func addPhoto(to project: Project, notes: String? = nil) async throws -> BuildPhoto {
        // Each a different file: the same one twice in a project is refused.
        photos.value += 1
        let file = try Fixtures.writePNG(to: folder.file("\(UUID().uuidString).png"), width: 20 + photos.value, height: 15)
        let before = Set(project.buildPhotos.map(\.id))
        _ = await BuildPhotoService(context: context, library: library).addPhotos([(url: file, filename: "wip.png")], to: project)
        let photo = try #require(project.buildPhotos.first { !before.contains($0.id) })
        photo.notes = notes
        try context.save()
        return photo
    }

    private func addImage(to project: Project, note: String? = nil) async throws -> Reference {
        let file = try Fixtures.writePNG(to: folder.file("\(UUID().uuidString).png"), width: 40, height: 30)
        let before = Set(project.references.map(\.id))
        _ = await ReferenceImporter(context: context, library: library)
            .importItems([.file(url: file, originalFilename: "scheme.png", resourceURL: nil)], into: project, tags: [])
        let reference = try #require(project.references.first { !before.contains($0.id) })
        reference.note = note
        try context.save()
        return reference
    }

    // MARK: Work done

    @Test func suggestsPartsInUseAndKitsWhenThereAreSeveral() throws {
        let project = Fixtures.makeProject("Mosquito", in: context)
        // Owned and WIP or Built is in use (#119).
        for (name, status, owned) in [("Cockpit set", "wip", true), ("Wheels", "built", true), ("Masks", "bnib", true),
                                      ("Seat", "built", false)] {
            let item = AftermarketItem(project: project, productName: name, manufacturer: "Eduard",
                                       typeRaw: name == "Wheels" ? "wheels" : "other",
                                       materialRaw: name == "Cockpit set" ? "photoEtch" : nil, statusRaw: status,
                                       isOwned: owned)
            item.productNumber = name == "Cockpit set" ? "FE123" : nil
            context.insert(item)
        }
        try context.save()
        #expect(EntrySheetRules.suggestedWorkDone(for: project) == "• Eduard Cockpit set (FE123) · Photo-etch\n• Eduard Wheels · Wheels")

        let first = Kit(brand: "Tamiya", name: "Mosquito", scale: "1:48", number: "61062")
        first.project = project
        let second = Kit(brand: "Airfix", name: "Mosquito", scale: "1:48", createdAt: .now.addingTimeInterval(1))
        second.project = project
        context.insert(first)
        context.insert(second)
        try context.save()
        let lines = EntrySheetRules.suggestedWorkDone(for: project).components(separatedBy: "\n")
        #expect(lines.prefix(2) == ["• Parts from Tamiya 1:48 Mosquito (61062)", "• Parts from Airfix 1:48 Mosquito"])
    }

    @Test func workDoneFollowsTheProjectUntilEdited() throws {
        let project = Fixtures.makeProject("Mosquito", in: context)
        let sheet = try service.sheet(for: project)
        #expect(sheet.workDoneText.isEmpty)
        context.insert(AftermarketItem(project: project, productName: "Decals", manufacturer: "Xtradecal",
                                       typeRaw: "decals", materialRaw: nil, statusRaw: "built"))
        #expect(sheet.workDoneText == "• Xtradecal Decals · Decals")

        sheet.workDone = ""
        #expect(sheet.workDoneText.isEmpty)
        sheet.workDone = nil
        #expect(sheet.workDoneText.isEmpty == false)
    }

    // MARK: Choosing pictures

    @Test func onePerProjectStartedOnce() throws {
        let project = Fixtures.makeProject("Mosquito", in: context)
        let sheet = try service.sheet(for: project)
        #expect(try service.sheet(for: project) === sheet)
        #expect(sheet.entryClass == .open && sheet.showsProjectPhoto && sheet.mentionsInstructions)
        #expect(sheet.displayModelName == "Mosquito")
        sheet.modelName = "  "
        #expect(sheet.displayModelName == "Mosquito")
    }

    @Test func addsPicturesWithCaptionsAndSkipsOthers() async throws {
        let project = Fixtures.makeProject("Mosquito", in: context)
        let other = Fixtures.makeProject("Spitfire", in: context)
        let photo = try await addPhoto(to: project, notes: "Cockpit painted\nUsed Mr Color 351")
        let image = try await addImage(to: project, note: "RAF 2nd TAF, 1944")
        let elsewhere = try await addPhoto(to: other)
        let note = Reference(project: project, kind: .note, title: "Plan", text: "Prime first")
        context.insert(note)
        let sheet = try service.sheet(for: project)

        try service.add([photo, photo, elsewhere], to: sheet)
        try service.add([image, note], to: sheet)
        try service.add([photo], to: sheet)
        #expect(sheet.photoItems.map(\.buildPhoto) == [photo])
        #expect(sheet.photoItems.first?.caption == "Cockpit painted")
        #expect(sheet.referenceItems.map(\.reference) == [image])
        #expect(sheet.referenceItems.first?.caption == "RAF 2nd TAF, 1944")
    }

    @Test func reordersWithinASection() async throws {
        let project = Fixtures.makeProject("Mosquito", in: context)
        let a = try await addPhoto(to: project, notes: "A")
        let b = try await addPhoto(to: project, notes: "B")
        let c = try await addPhoto(to: project, notes: "C")
        let sheet = try service.sheet(for: project)
        try service.add([a, b, c], to: sheet)
        try service.move(sheet.photoItems, fromOffsets: IndexSet(integer: 2), toOffset: 0)
        #expect(sheet.photoItems.compactMap(\.caption) == ["C", "A", "B"])
    }

    @Test func deletedPicturesDropOffAndTheSheetGoesWithItsProject() async throws {
        let project = Fixtures.makeProject("Mosquito", in: context)
        let photo = try await addPhoto(to: project)
        let image = try await addImage(to: project)
        let sheet = try service.sheet(for: project)
        try service.add([photo], to: sheet)
        try service.add([image], to: sheet)

        try BuildPhotoService(context: context, library: library).delete([photo])
        try ReferenceService(context: context, library: library).delete(image)
        #expect(sheet.items.isEmpty)
        #expect(try context.fetch(FetchDescriptor<EntrySheetItem>()).isEmpty)

        try ProjectService(context: context).delete(project, library: library)
        #expect(try context.fetch(FetchDescriptor<EntrySheet>()).isEmpty)
    }

    @Test(.issue(91)) func typingStoresEmptiedFieldsAsNilAndSavesWithTheDate() async throws {
        let project = Fixtures.makeProject("Mosquito", in: context)
        let sheet = try service.sheet(for: project)
        try service.add([try await addPhoto(to: project, notes: "Seat belts from Eduard")], to: sheet)
        let item = try #require(sheet.photoItems.first)
        let created = sheet.updatedAt

        service.setText("A12", for: \.category, on: sheet)
        service.setText("", for: \.entrantName, on: sheet)
        service.setCaption("", on: item)
        #expect(sheet.category == "A12")
        #expect(sheet.entrantName == nil)
        #expect(item.caption == nil)

        service.setWorkDone("", on: sheet)
        #expect(sheet.workDone == "")
        service.setWorkDone(nil, on: sheet)
        #expect(sheet.workDone == nil)

        // Typing doesn't save; the sheet saves once typing pauses.
        #expect(context.hasChanges)
        try service.save()
        #expect(!context.hasChanges)
        #expect(sheet.updatedAt > created)
        #expect(item.updatedAt >= sheet.updatedAt)

        // Typing what's already there changes nothing.
        service.setText("A12", for: \.category, on: sheet)
        service.setCaption("", on: item)
        #expect(!context.hasChanges)
    }

    /// A failed save elsewhere rolls back, but keeps typing still in progress (#90).
    @Test(.issue(90)) func typingSurvivesARollbackOfOtherChanges() throws {
        let project = Fixtures.makeProject("Mosquito", in: context)
        let sheet = try service.sheet(for: project)
        service.setText("A12", for: \.category, on: sheet)
        service.setWorkDone("Resin seats", on: sheet)
        project.name = "Mosquito FB.VI"

        context.rollbackKeepingTyping()

        #expect(sheet.category == "A12")
        #expect(sheet.workDone == "Resin seats")
        #expect(project.name == "Mosquito")
    }

    @Test func editingTheSheetUpdatesTheProject() throws {
        let project = Fixtures.makeProject("Mosquito", in: context)
        let sheet = try service.sheet(for: project)
        project.updatedAt = .distantPast
        try context.save()
        sheet.category = "A12"
        try service.save()
        #expect(project.updatedAt > .distantPast)
        #expect(sheet.updatedAt > sheet.createdAt || sheet.updatedAt == project.updatedAt)
    }

    // MARK: PDF

    private func pdf(_ content: EntrySheetContent) throws -> PDFDocument {
        let data = try #require(EntrySheetPDF.data(for: content, pageSize: CGSize(width: 595, height: 842)))
        return try #require(PDFDocument(data: data))
    }

    private func text(_ document: PDFDocument) -> String {
        (0..<document.pageCount).compactMap { document.page(at: $0)?.string }.joined(separator: "\n")
    }

    @Test func printsTheCoverAndWorkDone() throws {
        var content = EntrySheetContent(modelName: "Mosquito FB Mk.VI", entryClass: "Out of Box")
        content.kits = [.init(manufacturer: "Tamiya", name: "Mosquito FB Mk.VI", scale: "1:48", number: "61062")]
        content.category = "A12"
        content.history = "No. 487 Squadron RNZAF, Amiens raid."
        content.workDone = "• Eduard seatbelts"
        let document = try pdf(content)
        let printed = text(document)
        #expect(document.pageCount == 2)
        for expected in ["Mosquito FB Mk.VI", "Manufacturer: Tamiya", "Kit: Mosquito FB Mk.VI", "Scale: 1:48",
                         "Kit number: 61062", "Out of Box", "A12", "Amiens raid", "instructions are enclosed",
                         "Work Done", "Eduard seatbelts", "Page 2 of 2"] {
            #expect(printed.contains(expected), "\(expected)")
        }
        // Blank details aren't printed, so an anonymous sheet has no name line.
        #expect(printed.contains("Entrant") == false)
        #expect(printed.contains("Colour Scheme") == false)
    }

    @Test func outOfTheBoxReplacesTheList() throws {
        var content = EntrySheetContent(modelName: "Spitfire", entryClass: "Open")
        content.isBuiltOutOfBox = true
        content.workDone = "• Resin wheels"
        content.mentionsInstructions = false
        let printed = text(try pdf(content))
        #expect(printed.contains("no changes or additions"))
        #expect(printed.contains("Resin wheels") == false)
        #expect(printed.contains("instructions") == false)
    }

    @Test func picturesFlowOverPagesWithCaptionsAndNotes() throws {
        let image = try Fixtures.writePNG(to: folder.file("photo.png"), width: 300, height: 200)
        var content = EntrySheetContent(modelName: "Mosquito", entryClass: "Open")
        let note = EntrySheetContent.Picture.Note(x: 0.1, y: 0.1, width: 0.3, height: 0.2, number: 1, text: "Scratch-built aerial")
        var oval = note
        oval.shape = .oval
        content.buildPhotos = (1...5).map {
            EntrySheetContent.Picture(fileURL: image, caption: "Step \($0)", notes: [$0.isMultiple(of: 2) ? oval : note])
        }
        content.finishNotes = "Ocean Grey and Dark Green, from the squadron's photos."
        content.references = [EntrySheetContent.Picture(fileURL: image, caption: "MM417 in 1944")]
        // A missing file is left out rather than failing the sheet.
        content.references.append(EntrySheetContent.Picture(fileURL: folder.file("gone.png"), caption: "Gone"))
        let document = try pdf(content)
        let printed = text(document)
        #expect(document.pageCount >= 4)
        #expect(printed.contains("Step 5") && printed.contains("1. Scratch-built aerial"))
        #expect(printed.contains("Colour Scheme and Markings") && printed.contains("MM417 in 1944"))
        #expect(printed.contains("Gone") == false)
        #expect(printed.contains("Page \(document.pageCount) of \(document.pageCount)"))
    }

    @Test func longTextRunsOntoMorePages() throws {
        var content = EntrySheetContent(modelName: "Mosquito", entryClass: "Open")
        content.workDone = (1...200).map { "• Change number \($0)" }.joined(separator: "\n")
        let printed = text(try pdf(content))
        #expect(printed.contains("Change number 1\n") || printed.contains("Change number 1 "))
        #expect(printed.contains("Change number 200"))
    }

    @Test func snapshotTakesTheSheetsChoices() async throws {
        let project = Fixtures.makeProject("Mosquito", in: context)
        let photo = try await addPhoto(to: project, notes: "Cover shot")
        project.projectPhotoID = photo.id
        context.insert(Markup(buildPhoto: photo, pageIndex: 0, kindRaw: "ellipse", colorName: "yellow",
                              x: 0.1, y: 0.1, width: 0.2, height: 0.2, text: "Seam filled"))
        let sheet = try service.sheet(for: project)
        try service.add([photo], to: sheet)
        sheet.entrantName = "Sam"
        sheet.category = " "

        let content = EntrySheetContent(sheet, library: library)
        #expect(content.modelName == "Mosquito" && content.entrantName == "Sam" && content.category.isEmpty)
        #expect(content.kits.isEmpty)
        let kit = Kit(brand: "Tamiya ", name: "Mosquito FB Mk.VI", scale: "1:48", number: " ")
        kit.project = project
        context.insert(kit)
        #expect(EntrySheetContent(sheet, library: library).kits
            == [.init(manufacturer: "Tamiya", name: "Mosquito FB Mk.VI", scale: "1:48", number: "")])
        #expect(content.coverPhoto?.notes.isEmpty == true)
        #expect(content.buildPhotos.first?.caption == "Cover shot")
        #expect(content.buildPhotos.first?.notes.map(\.text) == ["Seam filled"])
        // An oval prints as an oval (#108).
        #expect(content.buildPhotos.first?.notes.map(\.shape) == [.oval])
        sheet.showsProjectPhoto = false
        #expect(EntrySheetContent(sheet, library: library).coverPhoto == nil)
    }

    // MARK: Project files

    @Test func aSheetPointingOutsideTheFileIsRefused() throws {
        var records = LibraryRecords(schemaVersion: "8.0.0")
        let project = ProjectRecord(id: UUID(), createdAt: .now, updatedAt: .now, name: "Mosquito", subject: "")
        records.projects = [project]
        let sheet = EntrySheetRecord(id: UUID(), createdAt: .now, updatedAt: .now, projectId: project.id, entryClass: "open",
                                     builtOutOfBox: false, showsProjectPhoto: true, mentionsInstructions: true)
        records.entrySheets = [sheet]
        #expect(ProjectFile.isComplete(records, files: []))
        records.entrySheetItems = [EntrySheetItemRecord(id: UUID(), createdAt: .now, updatedAt: .now, entrySheetId: sheet.id,
                                                        buildPhotoId: UUID(), position: 0)]
        #expect(ProjectFile.isComplete(records, files: []) == false)
        records.entrySheetItems = []
        records.entrySheets.append(sheet)
        #expect(ProjectFile.isComplete(records, files: []) == false)
    }
}
