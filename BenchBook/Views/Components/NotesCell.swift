import BenchBookCore
import SwiftUI

/// A table cell showing the first line of some notes, formatted, ending in
/// "…" when there's more. Hovering shows the whole note without its
/// Markdown marks.
struct NotesCell: View {
    let notes: String?

    var body: some View {
        if let summary = Self.summary(of: notes) {
            Text(summary)
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundStyle(.secondary)
                .help(MarkdownNotes.plainText(notes ?? "").trimmed)
        }
    }

    /// The first non-empty line of the formatted notes, so a heading shows
    /// without its "#", with "…" added when more lines follow. Nil when
    /// there are no notes.
    static func summary(of notes: String?) -> AttributedString? {
        let formatted = MarkdownNotes.attributed(notes ?? "")
        var lines: [AttributedString] = []
        var start = formatted.startIndex
        for index in formatted.characters.indices where formatted.characters[index].isNewline {
            lines.append(AttributedString(formatted[start..<index]))
            start = formatted.characters.index(after: index)
        }
        lines.append(AttributedString(formatted[start..<formatted.endIndex]))
        let filled = lines.filter { !String($0.characters).trimmingCharacters(in: .whitespaces).isEmpty }
        guard var first = filled.first else { return nil }
        // Leading spaces, such as a nested item's indent, aren't wanted here.
        while first.characters.first?.isWhitespace == true {
            first.removeSubrange(first.startIndex..<first.characters.index(after: first.startIndex))
        }
        while first.characters.last?.isWhitespace == true {
            first.removeSubrange(first.characters.index(before: first.endIndex)..<first.endIndex)
        }
        if filled.count > 1 { first.append(AttributedString("…")) }
        return first
    }
}
