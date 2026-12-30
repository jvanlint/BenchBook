import Foundation

/// Notes are plain text that may hold the Markdown SwiftUI's `Text` shows
/// natively: **bold**, *italic*, ~~strikethrough~~, `code` and links.
/// Anything else, such as headings and lists, shows as typed (#129).
public nonisolated enum MarkdownNotes {
    /// A format the editor's toolbar applies to the selection.
    public nonisolated enum Format: CaseIterable, Sendable {
        case bold, italic, strikethrough, code, link
    }

    /// The notes with their Markdown formatted. Line breaks and spacing
    /// stay as typed. Text that isn't valid Markdown shows as it is.
    public nonisolated static func attributed(_ notes: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(
            allowsExtendedAttributes: false,
            interpretedSyntax: .inlineOnlyPreservingWhitespace,
            failurePolicy: .returnPartiallyParsedIfPossible
        )
        return (try? AttributedString(markdown: notes, options: options)) ?? AttributedString(notes)
    }

    /// The notes as they read, without their Markdown marks, for search,
    /// tooltips and places that show plain text.
    public nonisolated static func plainText(_ notes: String) -> String {
        String(attributed(notes).characters)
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
