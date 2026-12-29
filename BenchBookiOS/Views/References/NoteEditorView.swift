import BenchBookCore
import BenchBookModel
import BenchBookServices
import BenchBookUI
import SwiftData
import SwiftUI

/// Writes a new note for a project, or edits one.
struct NoteEditorView: View {
    let project: Project
    let note: Reference?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.assetLibrary) private var assetLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var text = ""
    @State private var errorMessage: String?
    @FocusState private var isWriting: Bool

    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $title)
                TextField("Note", text: $text, axis: .vertical)
                    .lineLimit(8...)
                    .focused($isWriting)
            }
            .navigationTitle(note == nil ? "New Note" : "Edit Note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", systemImage: "checkmark") { save() }
                        .disabled(text.trimmedOrNil == nil && title.trimmedOrNil == nil)
                }
            }
            .onAppear {
                title = note?.title ?? ""
                text = note?.text ?? ""
                isWriting = true
            }
            .alert("Couldn't Save the Note", isPresented: Binding($errorMessage)) {
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func save() {
        let service = ReferenceService(context: modelContext, library: assetLibrary)
        do {
            if let note {
                let tags = note.tags.map(\.name).joined(separator: ", ")
                try service.updateNote(note, title: title, text: text, tagsText: tags)
            } else {
                _ = try service.createNote(in: project, title: title, text: text, tagsText: "")
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
