@testable import BenchBook
import Testing

struct NotesCellTests {
    @Test func showsTheFirstLineAndMarksMore() {
        #expect(NotesCell.summary(of: nil) == nil)
        #expect(NotesCell.summary(of: "  \n \n") == nil)
        #expect(NotesCell.summary(of: "Bought at the show") == "Bought at the show")
        #expect(NotesCell.summary(of: "Missing decals\nAsk the seller\r\nfor a refund") == "Missing decals…")
        #expect(NotesCell.summary(of: "\n  Starts lower  \n") == "Starts lower")
    }
}
