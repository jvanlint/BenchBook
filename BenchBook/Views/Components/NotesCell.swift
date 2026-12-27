import SwiftUI

/// A table cell showing the first line of some notes, ending in "…" when
/// there's more. Hovering shows the whole note.
struct NotesCell: View {
    let notes: String?

    var body: some View {
        if let summary = Self.summary(of: notes) {
            Text(summary)
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundStyle(.secondary)
                .help(notes?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "")
        }
    }

    /// The first non-empty line, with "…" added when more lines follow.
    /// Nil when there are no notes.
    static func summary(of notes: String?) -> String? {
        let lines = (notes ?? "")
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard let first = lines.first else { return nil }
        return lines.count > 1 ? first + "…" : first
    }
}
