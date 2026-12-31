import Foundation

extension MarkdownNotes {
    /// A block the editor's toolbar makes of the selected lines, or inserts.
    public nonisolated enum BlockFormat: Equatable, Sendable {
        /// Level 1 to 6.
        case heading(Int)
        case bulletedList, numberedList, taskList, quote
        case codeBlock, table, rule
    }

    /// Makes the lines the selection touches into headings, list items or a
    /// quote, or back into plain lines when they all are already; wraps
    /// them in a code block; or inserts a table or rule as a block of its
    /// own after the caret's line. With nothing to work on, inserts
    /// `placeholder` to type over. Returns the new text and what to select.
    public nonisolated static func apply(
        _ format: BlockFormat, to text: String, selection: Range<Int>, placeholder: String
    ) -> (text: String, selection: Range<Int>) {
        let chars = Array(text)
        let lower = min(max(selection.lowerBound, 0), chars.count)
        let upper = min(max(selection.upperBound, lower), chars.count)
        // Whole lines: back to the line's start, on to its end.
        var start = lower
        while start > 0, chars[start - 1] != "\n" { start -= 1 }
        var end = upper > lower && upper > start && chars[upper - 1] == "\n" ? upper - 1 : upper
        while end < chars.count, chars[end] != "\n" { end += 1 }

        switch format {
        case .heading, .bulletedList, .numberedList, .taskList, .quote:
            return prefixLines(format, chars: chars, lines: start..<end, placeholder: placeholder)
        case .codeBlock:
            let selected = String(chars[start..<end])
            let isEmpty = selected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let body = isEmpty ? placeholder : selected
            let range = isEmpty ? end..<end : start..<end
            return insertBlock("```\n" + body + "\n```", into: chars, replacing: range,
                               select: 4..<(4 + body.count))
        case .table:
            let row = "| \(placeholder) | \(placeholder) |"
            let table = row + "\n| --- | --- |\n|  |  |"
            return insertBlock(table, into: chars, replacing: end..<end, select: 2..<(2 + placeholder.count))
        case .rule:
            return insertBlock("---", into: chars, replacing: end..<end, select: 3..<3)
        }
    }

    // MARK: Lines

    private nonisolated enum LineKind: Equatable {
        case heading(Int), bullet, number, task, quote
    }

    /// The marker opening a line, after any indent: "## ", "- ", "3. ",
    /// "- [ ] " or "> ".
    private nonisolated static func marker(of line: Substring) -> (indent: Substring, kind: LineKind?, rest: Substring) {
        let indent = line.prefix { $0 == " " || $0 == "\t" }
        let body = line.dropFirst(indent.count)
        for task in ["- [ ] ", "- [x] ", "- [X] ", "* [ ] ", "* [x] ", "+ [ ] "] where body.hasPrefix(task) {
            return (indent, .task, body.dropFirst(task.count))
        }
        for bullet in ["- ", "* ", "+ "] where body.hasPrefix(bullet) {
            return (indent, .bullet, body.dropFirst(2))
        }
        if body.hasPrefix("> ") { return (indent, .quote, body.dropFirst(2)) }
        if body.hasPrefix(">") { return (indent, .quote, body.dropFirst(1)) }
        let hashes = body.prefix { $0 == "#" }
        if (1...6).contains(hashes.count), body.dropFirst(hashes.count).hasPrefix(" ") {
            return (indent, .heading(hashes.count), body.dropFirst(hashes.count + 1))
        }
        let digits = body.prefix(while: \.isNumber)
        if (1...9).contains(digits.count) {
            let after = body.dropFirst(digits.count)
            if after.hasPrefix(". ") || after.hasPrefix(") ") {
                return (indent, .number, after.dropFirst(2))
            }
        }
        return (indent, nil, body)
    }

    private nonisolated static func prefixLines(
        _ format: BlockFormat, chars: [Character], lines range: Range<Int>, placeholder: String
    ) -> (text: String, selection: Range<Int>) {
        let kind: LineKind = switch format {
        case .heading(let level): .heading(min(max(level, 1), 6))
        case .bulletedList: .bullet
        case .numberedList: .number
        case .taskList: .task
        default: .quote
        }
        var lines = String(chars[range]).split(separator: "\n", omittingEmptySubsequences: false)
        let parsed = lines.map(marker)
        let filled = parsed.enumerated().filter { !lines[$0.offset].trimmingCharacters(in: .whitespaces).isEmpty }
        // Every line already this kind: take the markers off.
        let removing = !filled.isEmpty && filled.allSatisfy { $0.element.kind == kind }

        var selection: Range<Int>?
        var number = 0
        for (index, line) in parsed.enumerated() {
            let isBlank = lines[index].trimmingCharacters(in: .whitespaces).isEmpty
            if removing {
                if !isBlank { lines[index] = line.indent + line.rest }
                continue
            }
            if isBlank && parsed.count > 1 { continue }
            number += 1
            let prefix: String = switch kind {
            case .heading(let level): String(repeating: "#", count: level) + " "
            case .bullet: "- "
            case .number: "\(number). "
            case .task: "- [ ] "
            case .quote: "> "
            }
            var rest = String(line.rest)
            if isBlank {
                // An empty line: a placeholder to type over.
                rest = placeholder
                let at = range.lowerBound + line.indent.count + prefix.count
                selection = at..<(at + placeholder.count)
            }
            lines[index] = line.indent + Substring(prefix + rest)
        }
        let replacement = lines.joined(separator: "\n")
        var result = chars
        result.replaceSubrange(range, with: Array(replacement))
        return (String(result), selection ?? range.lowerBound..<(range.lowerBound + replacement.count))
    }

    /// Puts `block` in place of `range`, with a blank line before and after
    /// it so it stands apart from the text round it. `select` is within
    /// `block`.
    private nonisolated static func insertBlock(
        _ block: String, into chars: [Character], replacing range: Range<Int>, select: Range<Int>
    ) -> (text: String, selection: Range<Int>) {
        let before = chars[..<range.lowerBound]
        let after = chars[range.upperBound...]
        var lead = ""
        if !before.isEmpty {
            if before.last != "\n" { lead = "\n\n" } else if before.dropLast().last != "\n" { lead = "\n" }
        }
        var trail = ""
        if !after.isEmpty {
            if after.first != "\n" { trail = "\n\n" } else if after.dropFirst().first != "\n" { trail = "\n" }
        }
        let text = String(before) + lead + block + trail + String(after)
        let offset = before.count + lead.count
        return (text, (offset + select.lowerBound)..<(offset + select.upperBound))
    }
}
