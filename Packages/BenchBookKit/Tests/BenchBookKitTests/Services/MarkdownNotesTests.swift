import BenchBookCore
import Foundation
import Testing

struct MarkdownNotesTests {
    @Test func formatsInlineMarkdown() {
        let notes = MarkdownNotes.attributed("**Wings** done, *two* coats, ~~green~~ `XF-71`, [walkaround](https://example.com)")
        #expect(String(notes.characters) == "Wings done, two coats, green XF-71, walkaround")
        let link = notes.runs.first { $0.link != nil }
        #expect(link?.link == URL(string: "https://example.com"))
        let bold = notes.runs.first { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true }
        #expect(bold.map { String(notes[$0.range].characters) } == "Wings")
    }

    @Test func keepsLinesAndListsAsTyped() {
        let notes = "Decals:\n- sheet B\n- roundels\n\n# Not a heading"
        #expect(MarkdownNotes.plainText(notes) == notes)
    }

    @Test func plainTextDropsMarks() {
        #expect(MarkdownNotes.plainText("Use **XF-71** with `X-20A`") == "Use XF-71 with X-20A")
        #expect(MarkdownNotes.plainText("snake_case_name stays") == "snake_case_name stays")
    }

    @Test(arguments: [
        (MarkdownNotes.Format.bold, "Paint **wings** now", 8..<13),
        (.italic, "Paint *wings* now", 7..<12),
        (.strikethrough, "Paint ~~wings~~ now", 8..<13),
        (.code, "Paint `wings` now", 7..<12),
        (.link, "Paint [wings](https://) now", 14..<22),
    ])
    func wrapsTheSelection(format: MarkdownNotes.Format, expected: String, selection: Range<Int>) {
        let result = MarkdownNotes.apply(format, to: "Paint wings now", selection: 6..<11, placeholder: "text")
        #expect(result.text == expected)
        #expect(result.selection == selection)
    }

    @Test func insertsAPlaceholderWithNothingSelected() {
        let result = MarkdownNotes.apply(.bold, to: "Wings ", selection: 6..<6, placeholder: "bold text")
        #expect(result.text == "Wings **bold text**")
        #expect(result.selection == 8..<17)
    }

    @Test func clampsASelectionPastTheEnd() {
        let result = MarkdownNotes.apply(.italic, to: "ab", selection: 5..<9, placeholder: "x")
        #expect(result.text == "ab*x*")
    }
}
