import BenchBookCore
import BenchBookModel
import BenchBookServices
import Foundation
import OSLog
import SwiftData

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

    // MARK: Sorting references (#116)

    /// The References tab's sort, for its Sort menu and View › Sort By.
    var referenceSort: ReferenceSort {
        get { project.referenceSort }
        set { arrange { try $0.setReferenceSort(newValue, for: project) } }
    }

    var referencesAscending: Bool {
        get { project.referencesAscending }
        set { arrange { try $0.setReferencesAscending(newValue, for: project) } }
    }

    /// Makes `order` the custom order, which also sorts by it.
    func arrangeReferences(_ order: [UUID]) {
        arrange { try $0.arrangeReferences(of: project, in: order) }
    }

    private func arrange(_ change: (ProjectService) throws -> Void) {
        guard let context = project.modelContext else { return }
        do {
            try change(ProjectService(context: context))
        } catch {
            Logger.library.error("Couldn't sort the references: \(error.localizedDescription, privacy: .public)")
        }
    }
}
