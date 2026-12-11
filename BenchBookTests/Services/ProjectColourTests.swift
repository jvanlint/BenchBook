import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData
import Testing
@testable import BenchBook

struct PaintSearchTests {
    private func matches(_ query: String, standard: String) -> Bool {
        PaintIdentity.matches(query, brand: "Mr. Color", range: "Lacquer", code: "C307", name: "Gray", standard: standard)
    }

    @Test func standardsIgnoreSpacingAndPunctuation() {
        #expect(matches("FS 36270", standard: "FS36270"))
        #expect(matches("fs36270", standard: "FS 36270 / BS 637"))
        #expect(matches("FS-36270", standard: "FS 36270"))
        #expect(matches("FS 36270", standard: "FS 36320") == false)
        #expect(matches("FS 36270", standard: "") == false)
    }

    @Test func otherFieldsStillMatch() {
        #expect(matches("", standard: ""))
        #expect(matches("gray", standard: ""))
        #expect(matches("C307", standard: ""))
        #expect(matches("Tamiya", standard: "") == false)
    }
}

@MainActor
struct ProjectColourTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    var service: PaintService { PaintService(context: context) }

    init() throws {
        container = try Fixtures.makeInMemoryContainer()
    }

    private func paint(_ brand: String, _ code: String, standard: String = "", owned: Bool = false) throws -> Paint {
        var draft = PaintDraft()
        draft.brand = brand
        draft.code = code
        draft.setStandard(standard)
        draft.isOwned = owned
        return try service.createPaint(from: draft)
    }

    @Test func colourWaitsForAPaintThenTakesOne() throws {
        let f16 = Fixtures.makeProject("F-16C", in: context)
        let black = try paint("Tamiya", "XF-1")
        try service.add([black], to: f16)
        let lower = try service.addColour(.fs(" 36375 "), usedFor: "lower surfaces", to: f16)
        let upper = try service.addColour(.fs("36270"), to: f16)

        #expect(lower.standard == "36375")
        #expect(lower.standardText == "FS 36375")
        #expect(upper.usedFor == nil)
        #expect(lower.selectedPaint == nil && upper.selectedPaint == nil)
        // Colours without a paint come first, by standard.
        #expect(f16.sortedPaintRequirements.map(\.id) == [upper.id, lower.id, f16.sortedPaintRequirements[2].id])
        #expect(f16.sortedPaintRequirements.last?.selectedPaint?.id == black.id)

        let grey = try paint("Mr. Color", "C307", standard: "FS 36270")
        try service.choose(grey, for: upper)
        #expect(upper.selectedPaint?.id == grey.id)
        #expect(upper.standardText == "FS 36270")
        #expect(grey.projectNames == ["F-16C"])
        #expect(lower.selectedPaint == nil)

        // Changing the paint frees the old one.
        let other = try paint("Gunze", "H308", standard: "FS 36270")
        try service.choose(other, for: upper)
        #expect(grey.projectSelections.isEmpty)
        #expect(other.projectNames == ["F-16C"])
    }

    @Test func standardCanBeEditedOnAnyRow() throws {
        let f16 = Fixtures.makeProject("F-16C", in: context)
        let grey = try paint("Mr. Color", "C307")
        try service.add([grey], to: f16)
        let row = try #require(f16.paintRequirements.first)
        try service.setStandardSystem(.fs595, on: row)
        service.setStandardCode("36270", on: row)
        try service.commit()
        #expect(row.standardText == "FS 36270")
        service.setStandardCode("", on: row)
        #expect(row.standard == nil)
        #expect(row.standardText == "FS 595")
        // No system clears the code.
        service.setStandardCode("36270", on: row)
        try service.setStandardSystem(nil, on: row)
        #expect(row.standard == nil)
        #expect(row.guideStandard == nil)
    }

    @Test func shoppingListShowsColoursWithoutPaint() throws {
        let f16 = Fixtures.makeProject("F-16C", in: context)
        let done = Fixtures.makeProject("Mustang", in: context)
        try ProjectService(context: context).setStatus(.completed, for: done)
        try service.addColour(.fs("36270"), usedFor: "upper surfaces", to: f16)
        try service.addColour(.fs("34092"), to: done)

        let list = PaintShoppingList(selections: try context.fetch(FetchDescriptor<ProjectPaint>()))
        #expect(list.isEmpty == false)
        #expect(list.items.isEmpty)
        #expect(list.unchosen.map(\.standard) == ["FS 36270"])
        #expect(list.unchosen.first?.useLine == "F-16C (upper surfaces)")
        #expect(list.summary == "1 colour without paint")
        #expect(list.text().contains("No Paint Chosen\n☐ FS 36270\n    F-16C (upper surfaces)\n"))
    }
}
