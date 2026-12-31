@testable import BenchBook
import Foundation
import Testing

struct NotesCellTests {
    private func summary(_ notes: String?) -> String? {
        NotesCell.summary(of: notes).map { String($0.characters) }
    }

    @Test func showsTheFirstLineAndMarksMore() {
        #expect(summary(nil) == nil)
        #expect(summary("  \n \n") == nil)
        #expect(summary("Bought at the show") == "Bought at the show")
        #expect(summary("Missing decals\nAsk the seller\r\nfor a refund") == "Missing decals…")
        #expect(summary("\n  Starts lower  \n") == "Starts lower")
    }

    @Test func showsBlocksWithoutTheirMarks() {
        #expect(summary("## Decals\nsheet B") == "Decals…")
        #expect(summary("- [ ] mask canopy") == "☐ mask canopy")
        #expect(summary("| Part | Colour |\n|---|---|\n| Wing | XF-71 |") == "Part · Colour…")
    }
}
