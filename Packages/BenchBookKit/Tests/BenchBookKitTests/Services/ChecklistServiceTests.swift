import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData
import Testing

@MainActor
@Suite(.issue(120))
struct ChecklistServiceTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    var service: ChecklistService { ChecklistService(context: context) }
    let project: Project

    init() throws {
        container = try Fixtures.makeInMemoryContainer()
        project = Fixtures.makeProject("F-16", in: container.mainContext)
        try container.mainContext.save()
    }

    private var texts: [String] { project.sortedChecklist.map(\.text) }

    @discardableResult
    private func add(_ texts: String...) throws -> [ChecklistItem] {
        try texts.compactMap { try service.add($0, to: project) }
    }

    @Test func itemsAreAddedAtTheEndAsOneTrimmedLine() throws {
        try add("  Research paint ", "Check\naftermarket", "   ")
        #expect(texts == ["Research paint", "Check aftermarket"])
        #expect(project.sortedChecklist.map(\.sortIndex) == [0, 1])
        let long = try #require(try service.add(String(repeating: "x", count: 600), to: project))
        #expect(long.text.count == ChecklistService.maximumLength)
    }

    @Test func tickingAndEditingCountAsWorkOnTheProject() throws {
        let item = try #require(try add("Research paint").first)
        project.updatedAt = .distantPast
        try context.save()
        try service.setDone(true, on: item)
        #expect(item.isDone && project.openChecklistCount == 0)
        #expect(project.updatedAt > .distantPast)
        try service.setText(" Research XF-1 ", on: item)
        #expect(item.text == "Research XF-1")
    }

    @Test func clearingAnItemsTextDeletesIt() throws {
        let item = try #require(try add("Research paint").first)
        try service.setText("  ", on: item)
        #expect(project.checklistItems.isEmpty)
    }

    @Test func movingRenumbersTheList() throws {
        try add("A", "B", "C", "D")
        // Drag A to after C, as a list does: A's offset to before D's.
        try service.move(fromOffsets: [0], toOffset: 3, shown: project.sortedChecklist, in: project)
        #expect(texts == ["B", "C", "A", "D"])
        #expect(project.sortedChecklist.map(\.sortIndex) == [0, 1, 2, 3])
        try service.move(fromOffsets: [3], toOffset: 0, shown: project.sortedChecklist, in: project)
        #expect(texts == ["D", "B", "C", "A"])
    }

    @Test func movingWithTickedItemsHiddenKeepsThemInPlace() throws {
        let items = try add("A", "B", "C", "D")
        try service.setDone(true, on: items[1])
        let shown = project.sortedChecklist.filter { !$0.isDone }  // A, C, D
        // Drag D to the top of what's shown.
        try service.move(fromOffsets: [2], toOffset: 0, shown: shown, in: project)
        #expect(texts == ["D", "B", "A", "C"])
    }

    @Test func deletingTheProjectDeletesItsChecklist() throws {
        try add("A", "B")
        context.delete(project)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<ChecklistItem>()) == 0)
    }
}
