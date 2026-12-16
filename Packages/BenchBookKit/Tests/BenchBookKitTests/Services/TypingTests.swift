import BenchBookCore
import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData
import Testing

/// Typing that isn't saved yet survives a rollback caused by something else
/// (#90). A failed save rolls back through `rollbackKeepingTyping()`, so these
/// tests call it directly: nothing in the schema makes a save fail on demand.
@MainActor
struct TypingTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    var paints: PaintService { PaintService(context: context) }

    init() throws {
        container = try Fixtures.makeInMemoryContainer()
    }

    private func paintRow() throws -> ProjectPaint {
        let project = Fixtures.makeProject("F-16C", in: context)
        let row = try paints.addColour(.fs("36375"), usedFor: "lower surfaces", to: project)
        try context.save()
        return row
    }

    @Test func typingSurvivesARollbackOfOtherChanges() throws {
        let row = try paintRow()
        paints.setNotes("lightened", on: row)
        paints.setUsedFor("upper surfaces", on: row)
        // Something else, as an import in another window might do.
        let project = try #require(row.project)
        project.name = "F-16C Block 50"
        context.insert(Project(name: "Mustang"))

        context.rollbackKeepingTyping()

        #expect(row.notes == "lightened")
        #expect(row.usedFor == "upper surfaces")
        #expect(project.name == "F-16C")
        #expect(try context.fetch(FetchDescriptor<Project>()).map(\.name) == ["F-16C"])
        // Still waiting to be saved, as before.
        try paints.commit()
        #expect(!context.hasChanges)
    }

    @Test func onlyTheLatestTypingIsKept() throws {
        let row = try paintRow()
        paints.setNotes("light", on: row)
        paints.setNotes("lightened 10", on: row)
        context.rollbackKeepingTyping()
        #expect(row.notes == "lightened 10")
    }

    /// Once saved, typing is forgotten, so a later rollback doesn't put back
    /// an old value over a change made since.
    @Test func savedTypingIsForgotten() throws {
        let row = try paintRow()
        paints.setNotes("lightened", on: row)
        try paints.commit()
        // Changed since, other than by typing.
        row.notes = "darkened"
        try context.save()

        context.insert(Project(name: "Mustang"))
        context.rollbackKeepingTyping()
        #expect(row.notes == "darkened")
    }

    @Test func plainRollbackStillDiscardsTyping() throws {
        let row = try paintRow()
        paints.setNotes("lightened", on: row)
        context.rollback()
        #expect(row.notes == nil)
    }

    /// Typing on a record that the rollback removes isn't made again.
    @Test func typingOnARemovedRecordIsDropped() throws {
        let project = Fixtures.makeProject("F-16C", in: context)
        try context.save()
        let row = try paints.addColour(.fs("36375"), to: project)
        // addColour saves, so a row that isn't saved yet is made by hand.
        let unsaved = ProjectPaint(project: project, standard: "34092", usedFor: nil)
        context.insert(unsaved)
        paints.setNotes("new row", on: unsaved)

        context.rollbackKeepingTyping()

        #expect(try context.fetch(FetchDescriptor<ProjectPaint>()).map(\.id) == [row.id])
    }
}
