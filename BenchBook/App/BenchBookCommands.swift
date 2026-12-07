import SwiftUI

/// Actions the focused window offers to the menu bar.
struct ProjectActions {
    var newProject: () -> Void
    /// Nil when no Project is selected.
    var editProject: (() -> Void)?
    /// Nil when no Project is selected.
    var addFiles: (() -> Void)?
    /// Asks before deleting the selected Project. Nil when none is selected.
    var deleteProject: (() -> Void)?
    /// Nil when no Project is selected.
    var exportProject: (() -> Void)?
    /// Opens the selected Project's entry sheet window. Nil when none is selected.
    var openEntrySheet: (() -> Void)?
    var importProject: () -> Void
}

/// Puts the cursor in the focused window's search field.
struct SearchAction {
    var focus: () -> Void
}

/// Edits the tags of the References selected in the focused window.
struct TagAction {
    var editTags: () -> Void
}

/// Writes a new note in the Project shown in the focused window.
struct NoteAction {
    var newNote: () -> Void
}

/// Shows the welcome sheet in the focused window.
struct WelcomeAction {
    var show: () -> Void
}

extension FocusedValues {
    @Entry var projectActions: ProjectActions?
    @Entry var workspaceSection: Binding<WorkspaceSection>?
    /// Nil when no Project is shown or a note is already open.
    @Entry var noteAction: NoteAction?
    @Entry var searchAction: SearchAction?
    @Entry var welcomeAction: WelcomeAction?
    /// Nil when no References are selected.
    @Entry var tagAction: TagAction?
}

struct BenchBookCommands: Commands {
    @FocusedValue(\.projectActions) private var projectActions
    @FocusedValue(\.workspaceSection) private var workspaceSection
    @FocusedValue(\.noteAction) private var noteAction
    @FocusedValue(\.searchAction) private var searchAction
    @FocusedValue(\.tagAction) private var tagAction
    @FocusedValue(\.welcomeAction) private var welcomeAction

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Project…") {
                projectActions?.newProject()
            }
            .keyboardShortcut("n")
            .disabled(projectActions == nil)

            Button("Add Files to Project…") {
                projectActions?.addFiles?()
            }
            .keyboardShortcut("o")
            .disabled(projectActions?.addFiles == nil)

            Button("New Note…") {
                noteAction?.newNote()
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])
            .disabled(noteAction == nil)

            Divider()
            Button("Import Project…") {
                projectActions?.importProject()
            }
            .disabled(projectActions == nil)
        }

        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Find…") {
                searchAction?.focus()
            }
            .keyboardShortcut("f")
            .disabled(searchAction == nil)
        }

        CommandMenu("Project") {
            Button("Edit Project…") {
                projectActions?.editProject?()
            }
            .keyboardShortcut("i")
            .disabled(projectActions?.editProject == nil)

            Button("Edit Tags…") {
                tagAction?.editTags()
            }
            .keyboardShortcut("t", modifiers: [.command, .control])
            .disabled(tagAction == nil)

            Divider()
            Button("Entry Sheet…") {
                projectActions?.openEntrySheet?()
            }
            .keyboardShortcut("e", modifiers: [.command, .option])
            .disabled(projectActions?.openEntrySheet == nil)

            Button("Export Project…") {
                projectActions?.exportProject?()
            }
            .disabled(projectActions?.exportProject == nil)

            Divider()
            Button("Delete Project…") {
                projectActions?.deleteProject?()
            }
            .disabled(projectActions?.deleteProject == nil)
        }

        // BenchBook has no help book, so the welcome takes Help's place.
        CommandGroup(replacing: .help) {
            Button("Welcome to BenchBook") {
                welcomeAction?.show()
            }
            .disabled(welcomeAction == nil)
        }

        CommandGroup(before: .sidebar) {
            ForEach(WorkspaceSection.allCases) { section in
                Button(section.title) {
                    workspaceSection?.wrappedValue = section
                }
                .keyboardShortcut(section.keyEquivalent)
                .disabled(workspaceSection == nil)
            }
            Divider()
        }
    }
}
