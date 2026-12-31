import Foundation

/// Notes are plain text that may hold Markdown: **bold**, *italic*,
/// ~~strikethrough~~, `code` and links (#129), and headings, lists, task
/// lists, quotes, code blocks, tables and rules (#130). Apple's parser reads
/// it; `blocks(_:)` gives the blocks for the notes view to draw.
public nonisolated enum MarkdownNotes {
    /// A format the editor's toolbar applies to the selection.
    public nonisolated enum Format: CaseIterable, Sendable {
        case bold, italic, strikethrough, code, link
    }

    /// The notes as blocks: headings, paragraphs, lists, quotes, code,
    /// tables and rules. Lines in a paragraph stay on their own lines.
    public nonisolated static func blocks(_ notes: String) -> [MarkdownBlock] {
        let options = AttributedString.MarkdownParsingOptions(
            allowsExtendedAttributes: false,
            interpretedSyntax: .full,
            failurePolicy: .returnPartiallyParsedIfPossible
        )
        guard let parsed = try? AttributedString(markdown: notes, options: options) else {
            return notes.isEmpty ? [] : [.paragraph(AttributedString(notes))]
        }
        return MarkdownBlockBuilder.blocks(from: parsed)
    }

    /// The notes formatted as one piece of text, for places with room for a
    /// few lines: headings bold, list items with their bullet or number,
    /// table rows with their cells side by side.
    public nonisolated static func attributed(_ notes: String) -> AttributedString {
        var result = AttributedString()
        for (index, line) in compactLines(blocks(notes), depth: 0).enumerated() {
            if index > 0 { result.append(AttributedString("\n")) }
            result.append(line)
        }
        return result
    }

    /// The notes as they read, without their Markdown marks, for search,
    /// tooltips and places that show plain text.
    public nonisolated static func plainText(_ notes: String) -> String {
        String(attributed(notes).characters)
    }

    private nonisolated static func compactLines(_ blocks: [MarkdownBlock], depth: Int) -> [AttributedString] {
        let indent = String(repeating: "    ", count: depth)
        var lines: [AttributedString] = []
        for block in blocks {
            switch block {
            case .paragraph(let text):
                lines.append(AttributedString(indent) + text)
            case .heading(_, var text):
                text.inlinePresentationIntent = (text.inlinePresentationIntent ?? []).union(.stronglyEmphasized)
                lines.append(AttributedString(indent) + text)
            case .list(let items):
                for item in items {
                    let first = item.blocks.first.map { compactLines([$0], depth: 0) } ?? []
                    for (index, line) in (first.isEmpty ? [AttributedString()] : first).enumerated() {
                        let lead = index == 0 ? item.marker + " " : "    "
                        lines.append(AttributedString(indent + lead) + line)
                    }
                    // Nested lists and later paragraphs sit under the item.
                    lines += compactLines(Array(item.blocks.dropFirst()), depth: depth + 1)
                }
            case .quote(let children):
                lines += compactLines(children, depth: depth)
            case .code(_, let code):
                for line in code.split(separator: "\n", omittingEmptySubsequences: false) {
                    var text = AttributedString(indent + line)
                    text.inlinePresentationIntent = .code
                    lines.append(text)
                }
            case .table(let table):
                for (index, row) in ([table.header] + table.rows).enumerated() {
                    var line = AttributedString(indent)
                    for (column, cell) in row.enumerated() {
                        if column > 0 { line.append(AttributedString(" · ")) }
                        var cell = cell
                        if index == 0 {
                            cell.inlinePresentationIntent = (cell.inlinePresentationIntent ?? []).union(.stronglyEmphasized)
                        }
                        line.append(cell)
                    }
                    lines.append(line)
                }
            case .rule:
                break
            }
        }
        return lines
    }

    /// Applies a format to the characters in `selection` (offsets in
    /// characters), or inserts a placeholder to type over when nothing is
    /// selected. Returns the new text and what to select next: the
    /// formatted words, or the link's address.
    public nonisolated static func apply(
        _ format: Format, to text: String, selection: Range<Int>, placeholder: String
    ) -> (text: String, selection: Range<Int>) {
        let count = text.count
        let lower = min(max(selection.lowerBound, 0), count)
        let upper = min(max(selection.upperBound, lower), count)
        let start = text.index(text.startIndex, offsetBy: lower)
        let end = text.index(start, offsetBy: upper - lower)
        let selected = String(text[start..<end])
        let inner = selected.isEmpty ? placeholder : selected

        let open: String, close: String
        switch format {
        case .bold: (open, close) = ("**", "**")
        case .italic: (open, close) = ("*", "*")
        case .strikethrough: (open, close) = ("~~", "~~")
        case .code: (open, close) = ("`", "`")
        case .link: (open, close) = ("[", "](https://)")
        }

        var result = text
        result.replaceSubrange(start..<end, with: open + inner + close)
        if format == .link {
            // Select the address, ready to paste over.
            let address = lower + open.count + inner.count + 2
            return (result, address..<(address + "https://".count))
        }
        let innerStart = lower + open.count
        return (result, innerStart..<(innerStart + inner.count))
    }
}
