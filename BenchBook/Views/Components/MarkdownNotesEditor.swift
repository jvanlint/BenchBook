import BenchBookCore
import BenchBookUI
import SwiftUI

/// How the notes editor shows a note: the Markdown, the formatted note, or
/// both side by side. Remembered between notes.
enum MarkdownEditorMode: String, CaseIterable, Identifiable {
    case edit, split, preview

    static let storageKey = "notesEditorMode"

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .edit: "Edit"
        case .split: "Split"
        case .preview: "Preview"
        }
    }
}

/// Bold, Italic, Strikethrough, Code and Link buttons that put Markdown
/// round the selection (#129); Heading, list, Quote, Code Block, Table and
/// Rule buttons for the selected lines (#130); and the Edit, Split and
/// Preview switch.
struct MarkdownFormatBar: View {
    @Binding var text: String
    @Binding var selection: TextSelection?
    @Binding var mode: MarkdownEditorMode

    var body: some View {
        HStack {
            ControlGroup {
                button(.bold, "Bold", systemImage: "bold", key: "b")
                button(.italic, "Italic", systemImage: "italic", key: "i")
                button(.strikethrough, "Strikethrough", systemImage: "strikethrough", key: "x", modifiers: [.command, .shift])
                button(.code, "Inline Code", systemImage: "chevron.left.forwardslash.chevron.right", key: "e")
                button(.link, "Link", systemImage: "link", key: "k")
            }
            .fixedSize()
            .disabled(mode == .preview)

            ControlGroup {
                Menu("Heading", systemImage: "textformat.size") {
                    ForEach(1...3, id: \.self) { level in
                        Button("Heading \(level)") { apply(.heading(level)) }
                            .keyboardShortcut(KeyEquivalent(Character("\(level)")), modifiers: [.command, .option])
                    }
                }
                .help("Heading")
                blockButton(.bulletedList, "Bulleted List", systemImage: "list.bullet")
                blockButton(.numberedList, "Numbered List", systemImage: "list.number")
                blockButton(.taskList, "Task List", systemImage: "checklist")
                blockButton(.quote, "Quote", systemImage: "text.quote")
                blockButton(.codeBlock, "Code Block", systemImage: "curlybraces")
                blockButton(.table, "Table", systemImage: "tablecells")
                blockButton(.rule, "Horizontal Rule", systemImage: "minus")
            }
            .fixedSize()
            .disabled(mode == .preview)

            Spacer()

            Picker("View", selection: $mode) {
                ForEach(MarkdownEditorMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        }
    }

    private func button(
        _ format: MarkdownNotes.Format, _ title: LocalizedStringKey, systemImage: String,
        key: KeyEquivalent, modifiers: EventModifiers = .command
    ) -> some View {
        Button(title, systemImage: systemImage) { apply(format) }
            .labelStyle(.iconOnly)
            .keyboardShortcut(key, modifiers: modifiers)
            .help(title)
    }

    private func blockButton(
        _ format: MarkdownNotes.BlockFormat, _ title: LocalizedStringKey, systemImage: String
    ) -> some View {
        Button(title, systemImage: systemImage) { apply(format) }
            .labelStyle(.iconOnly)
            .help(title)
    }

    private func apply(_ format: MarkdownNotes.Format) {
        let result = MarkdownNotes.apply(format, to: text, selection: selectedOffsets,
                                         placeholder: Self.placeholder(for: format))
        show(result)
    }

    private func apply(_ format: MarkdownNotes.BlockFormat) {
        let result = MarkdownNotes.apply(format, to: text, selection: selectedOffsets,
                                         placeholder: Self.placeholder(for: format))
        show(result)
    }

    private func show(_ result: (text: String, selection: Range<Int>)) {
        text = result.text
        let start = text.index(text.startIndex, offsetBy: result.selection.lowerBound)
        let end = text.index(start, offsetBy: result.selection.count)
        selection = TextSelection(range: start..<end)
    }

    /// The selection as character offsets; the end of the note when there's
    /// no selection.
    private var selectedOffsets: Range<Int> {
        var range = text.endIndex..<text.endIndex
        switch selection?.indices {
        case .selection(let selected):
            range = selected
        case .multiSelection(let ranges):
            if let first = ranges.ranges.first { range = first }
        default:
            break
        }
        // The selection can be from before the last change to the text.
        guard range.lowerBound >= text.startIndex, range.upperBound <= text.endIndex else {
            return text.count..<text.count
        }
        let lower = text.distance(from: text.startIndex, to: range.lowerBound)
        return lower..<(lower + text.distance(from: range.lowerBound, to: range.upperBound))
    }

    private static func placeholder(for format: MarkdownNotes.Format) -> String {
        switch format {
        case .bold: String(localized: "bold text", comment: "Typed into notes by the Bold button when nothing is selected.")
        case .italic: String(localized: "italic text", comment: "Typed into notes by the Italic button when nothing is selected.")
        case .strikethrough: String(localized: "struck text", comment: "Typed into notes by the Strikethrough button when nothing is selected.")
        case .code: String(localized: "code", comment: "Typed into notes by the Code button when nothing is selected.")
        case .link: String(localized: "link text", comment: "Typed into notes by the Link button when nothing is selected.")
        }
    }

    private static func placeholder(for format: MarkdownNotes.BlockFormat) -> String {
        switch format {
        case .heading: String(localized: "Heading", comment: "Typed into notes by the Heading button on an empty line.")
        case .bulletedList, .numberedList: String(localized: "List item", comment: "Typed into notes by a list button on an empty line.")
        case .taskList: String(localized: "To do", comment: "Typed into notes by the Task List button on an empty line.")
        case .quote: String(localized: "quoted text", comment: "Typed into notes by the Quote button on an empty line.")
        case .codeBlock: String(localized: "code", comment: "Typed into notes by the Code button when nothing is selected.")
        case .table: String(localized: "Column", comment: "A table column's heading, typed into notes by the Table button.")
        case .rule: ""
        }
    }
}

/// The Markdown beside the formatted note, or either alone.
struct MarkdownPanes: View {
    @Binding var text: String
    @Binding var selection: TextSelection?
    let mode: MarkdownEditorMode
    var prompt: LocalizedStringKey = "Write your notes…"

    /// In Split, the Preview follows the Markdown as it scrolls: the same
    /// way down, from top to bottom.
    @State private var previewPosition = ScrollPosition()
    @State private var previewScrollRange: CGFloat = 0
    @State private var markdownScrolled: CGFloat = 0

    var body: some View {
        HStack(spacing: 0) {
            if mode != .preview {
                pane("Markdown") {
                    TextEditor(text: $text, selection: $selection)
                        .font(.body.monospaced())
                        .scrollContentBackground(.hidden)
                        .overlay(alignment: .topLeading) {
                            if text.isEmpty {
                                Text(prompt)
                                    .foregroundStyle(.tertiary)
                                    .padding(.leading, 5)
                                    .allowsHitTesting(false)
                            }
                        }
                        .accessibilityLabel("Notes")
                        .background {
                            TextEditorScrollReader { fraction in
                                markdownScrolled = fraction
                                followMarkdown()
                            }
                        }
                }
                .background(Color(nsColor: .textBackgroundColor))
            }
            if mode == .split {
                Divider()
            }
            if mode != .edit {
                pane("Preview") {
                    ScrollView {
                        Group {
                            if text.trimmedOrNil == nil {
                                Text("Nothing to preview")
                                    .foregroundStyle(.tertiary)
                            } else {
                                MarkdownNotesView(text)
                                    .textSelection(.enabled)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                    .scrollPosition($previewPosition)
                    .onScrollGeometryChange(for: CGFloat.self) { geometry in
                        max(geometry.contentSize.height + geometry.contentInsets.top + geometry.contentInsets.bottom
                            - geometry.containerSize.height, 0)
                    } action: { _, range in
                        previewScrollRange = range
                        followMarkdown()
                    }
                }
                .background(Color(nsColor: .controlBackgroundColor))
            }
        }
    }

    private func followMarkdown() {
        guard mode == .split else { return }
        previewPosition.scrollTo(y: markdownScrolled * previewScrollRange)
    }

    private func pane(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            content()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// A sheet for writing notes in Markdown, with a live preview. Save puts
/// the text back into `notes`; Cancel leaves it as it was.
struct MarkdownNotesEditor: View {
    /// What the notes belong to, e.g. the project's name.
    let title: String
    /// What kind of notes, e.g. "Project Notes".
    let subtitle: LocalizedStringResource
    @Binding var notes: String

    @Environment(\.dismiss) private var dismiss
    @AppStorage(MarkdownEditorMode.storageKey) private var mode = MarkdownEditorMode.split
    @State private var text: String
    @State private var selection: TextSelection?

    init(title: String, subtitle: LocalizedStringResource, notes: Binding<String>) {
        self.title = title
        self.subtitle = subtitle
        _notes = notes
        _text = State(initialValue: notes.wrappedValue)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.headline)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(minWidth: 140, alignment: .leading)
                MarkdownFormatBar(text: $text, selection: $selection, mode: $mode)
                NotesPrintButton(notes: text, title: title, subtitle: String(localized: subtitle))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)

            Divider()
            MarkdownPanes(text: $text, selection: $selection, mode: mode)
            Divider()

            HStack {
                // Markdown itself, so not translated.
                Text(verbatim: "# heading   **bold**   *italic*   ~~strike~~   `code`   [link](url)   - list   1. list   - [ ] task   > quote")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    notes = text
                    dismiss()
                }
                .keyboardShortcut("s", modifiers: .command)
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(minWidth: 720, idealWidth: 1000, minHeight: 440, idealHeight: 640)
    }
}

/// Notes in an editor form: the note formatted, and Edit Notes… to open the
/// Markdown editor.
struct MarkdownNotesField: View {
    @Binding var notes: String
    /// What the notes belong to, shown in the editor's title.
    let title: String
    let subtitle: LocalizedStringResource

    @State private var isEditing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if notes.trimmedOrNil == nil {
                Text("No notes")
                    .foregroundStyle(.tertiary)
            } else {
                // Long notes are cut off here; Edit Notes… shows them all.
                MarkdownNotesView(notes)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, maxHeight: 280, alignment: .topLeading)
                    .clipped()
            }
            Button(notes.trimmedOrNil == nil ? "Add Notes…" : "Edit Notes…") { isEditing = true }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $isEditing) {
            MarkdownNotesEditor(title: title, subtitle: subtitle, notes: $notes)
        }
    }
}
