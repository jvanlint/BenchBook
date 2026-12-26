import BenchBookModel
import SwiftUI

/// The menu bar's commands. Each acts on a model the focused window
/// publishes: the window (`MainWindowModel`), the project's workspace
/// (`WorkspaceModel`) and the gallery showing (`GallerySelection`).
struct BenchBookCommands: Commands {
    @FocusedValue(MainWindowModel.self) private var window
    @FocusedValue(WorkspaceModel.self) private var workspace
    @FocusedValue(GallerySelection.self) private var gallery
    @AppStorage(ChecklistPanel.isShownKey) private var showsChecklist = false
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openURL) private var openURL

    var body: some Commands {
        let canUseWindow = window?.canUseCommands ?? false
        let canUseProject = window?.canUseProjectCommands ?? false

        CommandGroup(replacing: .newItem) {
            Button("New Project…") { window?.newProject() }
                .keyboardShortcut("n")
                .disabled(!canUseWindow)

            Button("Add Files to Project…") { window?.addFilesToSelectedProject() }
                .keyboardShortcut("o")
                .disabled(!canUseProject)

            Button("New Note…") { workspace?.newNote() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(!(workspace?.canAddNote ?? false))

            Divider()
            Button("Import Project…") { window?.importProject() }
                .disabled(!canUseWindow)
        }

        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Find…") { window?.focusSearch() }
                .keyboardShortcut("f")
                .disabled(window == nil)
        }

        CommandMenu("Project") {
            Button("Edit Project…") { window?.editSelectedProject() }
                .keyboardShortcut("i")
                .disabled(!canUseProject)

            Button("Edit Tags…") { gallery?.editTagsOfSelection() }
                .keyboardShortcut("t", modifiers: [.command, .control])
                .disabled(gallery?.selected.isEmpty ?? true)

            Button(window?.selectedProject?.isFavorite == true ? "Remove from Favourites" : "Add to Favourites") {
                window?.toggleFavoriteOfSelectedProject()
            }
            .disabled(!canUseProject)

            Divider()
            Button("Entry Sheet…") {
                if let id = window?.selectedProject?.id { openWindow(id: EntrySheetWindow.id, value: id) }
            }
            .keyboardShortcut("e", modifiers: [.command, .option])
            .disabled(!canUseProject)

            Button("Export Project…") { window?.exportSelectedProject() }
                .disabled(!canUseProject)

            Divider()
            Button("Delete Project…") { window?.deleteSelectedProject() }
                .disabled(!canUseProject)
        }

        // BenchBook has no help book, so the welcome takes Help's place,
        // with an email to support for anything it doesn't answer.
        CommandGroup(replacing: .help) {
            Button("Welcome to BenchBook") { window?.showWelcome() }
                .disabled(window == nil)
            Divider()
            Button("Send Feedback…") { openURL(FeedbackEmail.url) }
        }

        CommandGroup(before: .sidebar) {
            ForEach(WorkspaceSection.allCases) { section in
                Button(section.title) { workspace?.section = section }
                    .keyboardShortcut(section.keyEquivalent)
                    .disabled(workspace == nil)
            }
            Divider()
            // The References tab's sort (#116), as in its Sort menu.
            Menu("Sort By") {
                if let workspace {
                    ReferenceSortPicker(workspace: workspace)
                }
            }
            .disabled(workspace?.section != .references)
            Button(showsChecklist ? "Hide Checklist" : "Show Checklist") { showsChecklist.toggle() }
                .keyboardShortcut("k", modifiers: [.command, .shift])
                .disabled(workspace == nil)
            Divider()
        }
    }
}
