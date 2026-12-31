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

    @Test func keepsLinesAsTyped() {
        #expect(MarkdownNotes.plainText("Wings done\nTail next\n\nDecals") == "Wings done\nTail next\nDecals")
    }

    @Test func plainTextFlattensBlocks() {
        let notes = "# Decals\n- sheet B\n- [x] roundels\n\n1. prime\n2. paint\n\n| Part | Colour |\n|---|---|\n| Wing | XF-71 |\n\n---\n\n> check fit"
        #expect(MarkdownNotes.plainText(notes)
            == "Decals\n• sheet B\n☑ roundels\n1. prime\n2. paint\nPart · Colour\nWing · XF-71\ncheck fit")
    }

    @Test func readsHeadingsAndParagraphs() {
        let blocks = MarkdownNotes.blocks("## Cockpit\nGrey **XF-54**\nthen wash")
        #expect(blocks.count == 2)
        guard case .heading(let level, let title) = blocks[0], case .paragraph(let text) = blocks[1] else {
            Issue.record("Expected a heading and a paragraph")
            return
        }
        #expect(level == 2)
        #expect(String(title.characters) == "Cockpit")
        #expect(String(text.characters) == "Grey XF-54\nthen wash")
    }

    @Test func readsNestedAndTaskLists() {
        let blocks = MarkdownNotes.blocks("- [ ] mask canopy\n  - inside too\n- [x] prime\n\n3. three\n4. four")
        guard case .list(let tasks) = blocks.first, case .list(let numbered) = blocks.last else {
            Issue.record("Expected two lists")
            return
        }
        #expect(tasks.map(\.task) == [.toDo, .done])
        #expect(tasks[0].blocks.count == 2)
        if case .paragraph(let text) = tasks[0].blocks[0] { #expect(String(text.characters) == "mask canopy") }
        if case .list(let nested) = tasks[0].blocks[1] { #expect(nested.map(\.marker) == ["•"]) }
        #expect(numbered.map(\.number) == [3, 4])
    }

    @Test func readsQuotesCodeAndRules() {
        let blocks = MarkdownNotes.blocks("> from the forum\n\n```swift\nlet x = 1\n```\n\n***")
        #expect(blocks.count == 3)
        if case .quote(let inner) = blocks[0] { #expect(inner.count == 1) } else { Issue.record("Expected a quote") }
        #expect(blocks[1] == .code(language: "swift", "let x = 1"))
        #expect(blocks[2] == .rule)
    }

    @Test func readsTablesWithAlignment() {
        let blocks = MarkdownNotes.blocks("| Part | Colour | Coats |\n|:--|:-:|--:|\n| Wing | XF-71 | 2 |\n| Tail |")
        guard case .table(let table) = blocks.first else {
            Issue.record("Expected a table")
            return
        }
        #expect(table.alignments == [.leading, .center, .trailing])
        #expect(table.header.map { String($0.characters) } == ["Part", "Colour", "Coats"])
        #expect(table.rows.map { $0.map { String($0.characters) } } == [["Wing", "XF-71", "2"], ["Tail", "", ""]])
    }

    @Test func imagesBecomeLinks() {
        guard case .paragraph(let text) = MarkdownNotes.blocks("![box art](https://example.com/box.jpg)").first else {
            Issue.record("Expected a paragraph")
            return
        }
        #expect(String(text.characters) == "box art")
        #expect(text.runs.first?.link == URL(string: "https://example.com/box.jpg"))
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

    // MARK: Blocks

    @Test func makesLinesIntoAList() {
        let result = MarkdownNotes.apply(.bulletedList, to: "Decals\nsheet B\nroundels", selection: 9..<17, placeholder: "item")
        #expect(result.text == "Decals\n- sheet B\n- roundels")
        #expect(result.selection == 7..<27)
    }

    @Test func numbersLinesAndTakesNumbersOff() {
        let numbered = MarkdownNotes.apply(.numberedList, to: "prime\n\npaint", selection: 0..<12, placeholder: "item")
        #expect(numbered.text == "1. prime\n\n2. paint")
        let plain = MarkdownNotes.apply(.numberedList, to: numbered.text, selection: 0..<3, placeholder: "item")
        #expect(plain.text == "prime\n\n2. paint")
        let all = MarkdownNotes.apply(.numberedList, to: numbered.text, selection: 0..<numbered.text.count, placeholder: "item")
        #expect(all.text == "prime\n\npaint")
    }

    @Test func changesAHeadingLevelOrTakesItOff() {
        #expect(MarkdownNotes.apply(.heading(2), to: "# Cockpit", selection: 3..<3, placeholder: "Heading").text == "## Cockpit")
        #expect(MarkdownNotes.apply(.heading(2), to: "## Cockpit", selection: 3..<3, placeholder: "Heading").text == "Cockpit")
        #expect(MarkdownNotes.apply(.taskList, to: "- prime", selection: 0..<0, placeholder: "task").text == "- [ ] prime")
        #expect(MarkdownNotes.apply(.quote, to: "  quoted", selection: 4..<4, placeholder: "quote").text == "  > quoted")
    }

    @Test func putsAPlaceholderOnAnEmptyLine() {
        let result = MarkdownNotes.apply(.taskList, to: "Jobs\n", selection: 5..<5, placeholder: "task")
        #expect(result.text == "Jobs\n- [ ] task")
        #expect(result.selection == 11..<15)
    }

    @Test func wrapsLinesInACodeBlock() {
        let result = MarkdownNotes.apply(.codeBlock, to: "Mix\n3:1 XF-2\nthen", selection: 4..<8, placeholder: "code")
        #expect(result.text == "Mix\n\n```\n3:1 XF-2\n```\n\nthen")
        #expect(result.selection == 9..<17)
    }

    @Test func insertsATableAfterTheLine() {
        let result = MarkdownNotes.apply(.table, to: "Colours here", selection: 3..<3, placeholder: "Column")
        #expect(result.text == "Colours here\n\n| Column | Column |\n| --- | --- |\n|  |  |")
        #expect(result.selection == 16..<22)
        guard case .table = MarkdownNotes.blocks(result.text).last else {
            Issue.record("Expected a table")
            return
        }
    }

    @Test func insertsARuleAsItsOwnBlock() {
        let result = MarkdownNotes.apply(.rule, to: "Above\nBelow", selection: 2..<2, placeholder: "")
        #expect(result.text == "Above\n\n---\n\nBelow")
        #expect(MarkdownNotes.blocks(result.text).contains(.rule))
    }
}
