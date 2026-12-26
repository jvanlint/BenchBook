import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData
import SwiftUI

/// Somewhere the main window can show: a sidebar item, optionally with one
/// record in it to reveal (scrolled to and selected).
enum Destination: Equatable {
    case project(UUID)
    case reference(UUID, project: UUID)
    case buildPhoto(UUID, project: UUID)
    /// A part in the Aftermarket catalogue (#119).
    case aftermarketItem(UUID)
    case kit(UUID)
    case paint(UUID)
    case tag(UUID)

    /// The sidebar item that shows it.
    var sidebarItem: SidebarItem {
        switch self {
        case .project(let id), .reference(_, let id), .buildPhoto(_, let id): .project(id)
        case .kit: .kits
        case .aftermarketItem: .aftermarket
        case .paint: .paints
        case .tag(let id): .tag(id)
        }
    }

    /// A reference, in the project that holds it. Nil when it has none.
    static func reference(_ reference: Reference) -> Destination? {
        reference.project.map { .reference(reference.id, project: $0.id) }
    }

    static func buildPhoto(_ photo: BuildPhoto) -> Destination? {
        photo.project.map { .buildPhoto(photo.id, project: $0.id) }
    }

}

/// Where one main window is: what the sidebar has selected, the search,
/// the record waiting to be revealed and the project editor. Screens call
/// `show(_:)` to go somewhere instead of each passing a closure back up.
@Observable
final class MainWindowModel {
    var selection: SidebarItem?
    var searchText = ""
    var searchTokens: [SearchTagToken] = []
    /// The project editor sheet, when it's showing.
    var editorRequest: ProjectEditorRequest?
    /// The project shown, kept up to date by the window.
    var selectedProject: Project?

    // Sheets, dialogs and file panels the menu bar can open.
    var isAddingFiles = false
    var projectPendingDeletion: Project?
    var projectToExport: Project?
    var isImportingProject = false
    var isShowingWelcome = false
    /// Find (⌘F) asks for the search field; the window focuses it.
    var isSearchFocusRequested = false

    /// What a move or copy of references did, shown briefly in the window.
    var transferNotice: ReferenceTransferNotice?
    var transferError: String?
    /// Where `show(_:)` went last, until the screen showing it has revealed its record.
    private(set) var pending: Destination?

    /// Leaves search, selects the sidebar item, and asks its screen to
    /// reveal the record.
    func show(_ destination: Destination?) {
        guard let destination else { return }
        endSearch()
        selection = destination.sidebarItem
        pending = destination
    }

    func endSearch() {
        searchText = ""
        searchTokens = []
    }

    // MARK: Commands
    //
    // The menu bar calls these on the focused window. None is available
    // while the project editor is open.

    var canUseCommands: Bool { editorRequest == nil }
    /// A project is shown and the editor isn't open.
    var canUseProjectCommands: Bool { canUseCommands && selectedProject != nil }

    func newProject() { editorRequest = .new }

    func editSelectedProject() {
        if let selectedProject { editorRequest = .edit(selectedProject) }
    }

    func addFilesToSelectedProject() {
        if selectedProject != nil { isAddingFiles = true }
    }

    /// Asks before deleting.
    func deleteSelectedProject() { projectPendingDeletion = selectedProject }

    func exportSelectedProject() { projectToExport = selectedProject }

    /// Adds the shown project to Favourites, or takes it out.
    func toggleFavoriteOfSelectedProject() {
        guard let selectedProject, let context = selectedProject.modelContext else { return }
        try? ProjectService(context: context).setFavorite(!selectedProject.isFavorite, for: selectedProject)
    }

    func importProject() { isImportingProject = true }

    func focusSearch() { isSearchFocusRequested = true }

    func showWelcome() { isShowingWelcome = true }

    // MARK: Moving and copying references

    /// Moves or copies references to another project, then reports the
    /// result in the window.
    func transfer(_ references: [Reference], to project: Project, mode: ReferenceTransfer.Mode, with transfer: ReferenceTransfer) {
        do {
            let result = try transfer.transfer(references, to: project, mode: mode)
            guard !result.transferred.isEmpty || !result.duplicates.isEmpty else { return }
            let notice = ReferenceTransferNotice(result: result, mode: mode, project: project)
            transferNotice = notice
            AccessibilityNotification.Announcement(notice.message).post()
        } catch {
            transferError = error.localizedDescription
        }
    }

    // MARK: Records to reveal
    //
    // Each screen takes a binding to the record it should reveal, and sets
    // it to nil once shown, which clears the pending destination.

    var revealReferenceID: UUID? {
        get { if case .reference(let id, _) = pending { id } else { nil } }
        set { if newValue == nil, revealReferenceID != nil { pending = nil } }
    }

    var revealBuildPhotoID: UUID? {
        get { if case .buildPhoto(let id, _) = pending { id } else { nil } }
        set { if newValue == nil, revealBuildPhotoID != nil { pending = nil } }
    }

    var revealAftermarketID: UUID? {
        get { if case .aftermarketItem(let id) = pending { id } else { nil } }
        set {
            if let newValue {
                // The Aftermarket screen reveals a part it has just added.
                pending = .aftermarketItem(newValue)
            } else if revealAftermarketID != nil {
                pending = nil
            }
        }
    }

    var revealKitID: UUID? {
        get { if case .kit(let id) = pending { id } else { nil } }
        set {
            if let newValue {
                // The Kits screen reveals a kit it has just added.
                pending = .kit(newValue)
            } else if revealKitID != nil {
                pending = nil
            }
        }
    }

    var revealPaintID: UUID? {
        get { if case .paint(let id) = pending { id } else { nil } }
        set { if newValue == nil, revealPaintID != nil { pending = nil } }
    }
}
