import BenchBookModel
import Foundation

/// One project's workspace: the section showing, the References filter and
/// a note being written. The menu bar reaches it as the focused workspace,
/// for View › Kits…Build Photos and File › New Note….
@Observable
final class WorkspaceModel {
    let project: Project
    var section: WorkspaceSection = .references
    /// Kept here so it survives switching sections.
    var referenceFilter = ReferenceFilter()
    /// The note editor, while it's open.
    var noteRequest: NoteEditorView.Request?

    init(project: Project) {
        self.project = project
    }

    /// Not while a note is already open.
    var canAddNote: Bool { noteRequest == nil }

    /// Shows References with no filters, so the new note is visible.
    func newNote() {
        section = .references
        referenceFilter = ReferenceFilter()
        noteRequest = .new(project)
    }

    /// Shows every Reference, so new ones are visible.
    func showAllReferences() {
        section = .references
        referenceFilter = ReferenceFilter()
    }
}
