import BenchBookCore
import BenchBookModel
import BenchBookServices
import BenchBookUI
import SwiftData
import SwiftUI

/// Writes a new note into a Project's References, or edits one.
struct NoteEditorView: View {
    enum Request: Identifiable {
        case new(Project)
        case edit(Reference)

        var id: String {
            switch self {
            case .new(let project): "new-\(project.id)"
            case .edit(let reference): reference.id.uuidString
            }
        }
    }

    let request: Request

    @Environment(\.modelContext) private var modelContext
    @Environment(\.assetLibrary) private var assetLibrary
    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var text: String
    @State private var tagsText: String
    @State private var errorMessage: String?
    @State private var selection: TextSelection?
    @AppStorage(MarkdownEditorMode.storageKey) private var mode = MarkdownEditorMode.split
    @FocusState private var focusedField: Field?

    private enum Field { case title, text }

    init(request: Request) {
        self.request = request
        if case .edit(let reference) = request {
            _title = State(initialValue: reference.title ?? "")
            _text = State(initialValue: reference.text ?? "")
            _tagsText = State(initialValue: reference.tags.map(\.name).joined(separator: ", "))
        } else {
            _title = State(initialValue: "")
            _text = State(initialValue: "")
            _tagsText = State(initialValue: "")
        }
    }

    private var isNew: Bool {
        if case .new = request { true } else { false }
    }

    private var isEmpty: Bool {
        title.trimmedOrNil == nil && text.trimmedOrNil == nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(isNew ? "New Note" : "Edit Note")
                .font(.headline)
            TextField("Title", text: $title, prompt: Text("Title (optional)"))
                .textFieldStyle(.roundedBorder)
                .focused($focusedField, equals: .title)
            HStack(spacing: 16) {
                MarkdownFormatBar(text: $text, selection: $selection, mode: $mode)
                NotesPrintButton(notes: text,
                                 title: title.trimmedOrNil ?? String(localized: "Note"),
                                 subtitle: title.trimmedOrNil == nil ? nil : String(localized: "Note"))
            }
            MarkdownPanes(text: $text, selection: $selection, mode: mode, prompt: "Write your note…")
                .focused($focusedField, equals: .text)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator))
            TextField("Tags", text: $tagsText, prompt: Text("Tags, separated with commas"))
                .textFieldStyle(.roundedBorder)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isNew ? "Add Note" : "Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(isEmpty)
            }
        }
        .padding(20)
        .frame(minWidth: 720, idealWidth: 900, minHeight: 440, idealHeight: 600)
        .onAppear { focusedField = isNew ? .text : nil }
        .errorAlert("Couldn't Save Note", message: $errorMessage)
    }

    private func save() {
        let service = ReferenceService(context: modelContext, library: assetLibrary)
        do {
            switch request {
            case .new(let project):
                try service.createNote(in: project, title: title, text: text, tagsText: tagsText)
            case .edit(let reference):
                try service.updateNote(reference, title: title, text: text, tagsText: tagsText)
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
