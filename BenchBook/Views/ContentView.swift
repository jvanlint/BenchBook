import SwiftData
import SwiftUI

struct ContentView: View {
    @Query(sort: [SortDescriptor(\Project.name, comparator: .localizedStandard)])
    private var projects: [Project]
    @Query(sort: [SortDescriptor(\Tag.name, comparator: .localizedStandard)])
    private var tags: [Tag]

    @Environment(\.captureCoordinator) private var captureCoordinator
    @Environment(\.projectDirectory) private var projectDirectory
    @Environment(\.assetLibrary) private var assetLibrary
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.openWindow) private var openWindow
    @Environment(\.restoreNotice) private var restoreNotice

    /// Where this window is: sidebar selection, search, and what to reveal.
    @State private var window = MainWindowModel()
    @State private var isAddingFiles = false
    @FocusState private var isSearchFocused: Bool
    @State private var projectPendingDeletion: Project?
    @State private var deletionError: String?
    @State private var transferNotice: ReferenceTransferNotice?
    @State private var transferError: String?
    @State private var projectToExport: Project?
    @State private var isImportingProject = false
    @State private var isShowingWelcome = false

    private var searchQuery: SearchQuery {
        SearchQuery(text: window.searchText, tags: Set(window.searchTokens.map(\.normalizedName)))
    }

    private var selectedProjectID: UUID? { window.selection?.projectID }

    private var selectedProject: Project? {
        projects.first { $0.id == selectedProjectID }
    }

    var body: some View {
        NavigationSplitView {
            ProjectSidebar(
                projects: projects,
                selection: $window.selection,
                onAdd: { window.editorRequest = .new },
                onEdit: { window.editorRequest = .edit($0) },
                onDelete: { projectPendingDeletion = $0 },
                onExport: { projectToExport = $0 }
            )
            .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 360)
        } detail: {
            detail
                .overlay(alignment: .bottom) {
                    if let notice = transferNotice {
                        ReferenceTransferBanner(notice: notice) {
                            transferNotice = nil
                            window.selection = .project(notice.projectID)
                        } onClose: {
                            transferNotice = nil
                        }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .task(id: notice.id) {
                            try? await Task.sleep(for: .seconds(6))
                            if transferNotice?.id == notice.id { transferNotice = nil }
                        }
                    }
                }
                .animation(.default, value: transferNotice)
        }
        .environment(window)
        .environment(\.transferReferences, ReferenceTransferAction(perform: transfer))
        .frame(minWidth: 760, minHeight: 480)
        .searchable(text: $window.searchText, tokens: $window.searchTokens, placement: .toolbar, prompt: "Search All Projects") { token in
            Label(token.name, systemImage: "tag")
        }
        .searchSuggestions {
            ForEach(tagSuggestions) { token in
                Label(token.name, systemImage: "tag")
                    .searchCompletion(token)
            }
        }
        .searchFocused($isSearchFocused)
        .onChange(of: window.searchTokens) { old, new in
            // Choosing a tag suggestion replaces the word typed to find it.
            guard new.count > old.count, let added = new.last, let typed = lastWord,
                  SearchField.fold(added.name).contains(SearchField.fold(typed))
            else { return }
            window.searchText = String(window.searchText.dropLast(typed.count)).trimmingCharacters(in: .whitespaces)
        }
        .focusedSceneValue(\.searchAction, SearchAction { isSearchFocused = true })
        .sheet(isPresented: $isShowingWelcome) {
            WelcomeView()
        }
        .sheet(item: $window.editorRequest) { request in
            ProjectEditorView(request: request) { project in
                window.selection = .project(project.id)
            }
        }
        .fileImporter(
            isPresented: $isAddingFiles,
            allowedContentTypes: ItemProviderReader.fileTypes,
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result, let project = selectedProject {
                captureCoordinator?.capture(fileURLs: urls, into: project)
            }
        }
        .alert(
            captureCoordinator?.report?.title ?? "",
            isPresented: Binding(
                get: { captureCoordinator?.report != nil },
                set: { if !$0 { captureCoordinator?.report = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(captureCoordinator?.report?.message ?? "")
        }
        .confirmationDialog(
            "Delete “\(projectPendingDeletion?.name ?? "")”?",
            isPresented: Binding(get: { projectPendingDeletion != nil }, set: { if !$0 { projectPendingDeletion = nil } }),
            presenting: projectPendingDeletion
        ) { project in
            Button("Delete Project", role: .destructive) { delete(project) }
        } message: { project in
            Text(deletionMessage(for: project))
        }
        .alert(
            "Couldn't Delete Project",
            isPresented: Binding(get: { deletionError != nil }, set: { if !$0 { deletionError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(deletionError ?? "")
        }
        .alert(
            "Couldn't Move or Copy",
            isPresented: Binding(get: { transferError != nil }, set: { if !$0 { transferError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(transferError ?? "")
        }
        .alert(
            restoreNotice?.outcome.map { Self.restoreTitle($0) } ?? "",
            isPresented: Binding(get: { restoreNotice?.outcome != nil }, set: { if !$0 { restoreNotice?.dismiss() } }),
            presenting: restoreNotice?.outcome
        ) { outcome in
            if case .restored(_, let previous) = outcome {
                Button("Show Earlier Library") { NSWorkspace.shared.activateFileViewerSelecting([previous]) }
            }
            Button("OK", role: .cancel) {}
        } message: { outcome in
            Text(Self.restoreMessage(outcome))
        }
        .modifier(ProjectTransferModifier(
            exportRequest: $projectToExport,
            isImporting: $isImportingProject,
            willReplace: { project in
                if selectedProjectID == project.id { window.selection = nil }
                closeWindows(of: project)
            },
            didImport: { id in window.selection = .project(id) }
        ))
        .focusedSceneValue(\.projectActions, window.editorRequest == nil ? projectActions : nil)
        .onAppear(perform: restoreSelection)
        .onAppear(perform: offerWelcome)
        .focusedSceneValue(\.welcomeAction, WelcomeAction { isShowingWelcome = true })
        // Choosing something in the sidebar leaves search.
        .onChange(of: window.selection) { window.endSearch() }
        .onChange(of: window.selection?.projectID) { _, id in
            if let id { projectDirectory?.activeProjectID = id }
        }
    }

    /// The tag chosen in the sidebar, if any.
    private var selectedTag: Tag? {
        guard case .tag(let id) = window.selection else { return nil }
        return tags.first { $0.id == id }
    }

    @ViewBuilder
    private var detail: some View {
        if case .tag = window.selection {
            if let tag = selectedTag {
                // Typing in the search field narrows the tag's references.
                searchResults(
                    SearchQuery(text: window.searchText, tags: Set(window.searchTokens.map(\.normalizedName) + [tag.normalizedName])),
                    title: tag.name
                )
            } else {
                ContentUnavailableView("Tag Not Found", systemImage: "tag.slash",
                                       description: Text("This tag may have been deleted or merged."))
            }
        } else if !searchQuery.isEmpty {
            searchResults(searchQuery, title: String(localized: "Search"))
        } else if window.selection == .tags {
            TagManagerView { tag in window.selection = .tag(tag.id) }
        } else if window.selection == .kits {
            KitCatalogueView(revealID: $window.revealKitID)
        } else if window.selection == .paints {
            PaintCatalogueView(revealID: $window.revealPaintID)
        } else if window.selection == .shoppingList {
            ShoppingListView()
        } else if let project = selectedProject {
            ProjectWorkspaceView(
                project: project,
                onEdit: { window.editorRequest = .edit(project) },
                onAddFiles: { isAddingFiles = true },
                revealReferenceID: $window.revealReferenceID,
                revealAftermarketID: $window.revealAftermarketID,
                revealBuildPhotoID: $window.revealBuildPhotoID
            )
            // A fresh workspace per Project, so each one opens on References.
            .id(project.id)
        } else if projects.isEmpty, Onboarding.libraryIsEmpty(modelContext) {
            // A new library: start with a build, the stash or the paint rack.
            ContentUnavailableView {
                Label("Get Started", systemImage: "hammer")
            } description: {
                Text("Start a project for a build you're researching, or begin with the kits in your stash or the paints on your rack.")
            } actions: {
                Button("New Project") { window.editorRequest = .new }
                    .buttonStyle(.borderedProminent)
                Button("Add Kits") { window.selection = .kits }
                Button("Add Paints") { window.selection = .paints }
            }
        } else if projects.isEmpty {
            ContentUnavailableView {
                Label("No Projects", systemImage: "hammer")
            } description: {
                Text("Create a project for each build to keep its references, paint and aftermarket parts together.")
            } actions: {
                Button("New Project") { window.editorRequest = .new }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            ContentUnavailableView(
                "No Project Selected",
                systemImage: "sidebar.left",
                description: Text("Select a project in the sidebar.")
            )
        }
    }

    private func searchResults(_ query: SearchQuery, title: String) -> some View {
        SearchResultsView(query: query, title: title)
    }

    /// The word being typed, used to suggest tags.
    private var lastWord: String? {
        guard let last = window.searchText.last, !last.isWhitespace else { return nil }
        return window.searchText.split(whereSeparator: \.isWhitespace).last.map(String.init)
    }

    /// Tags matching the word being typed, not already chosen.
    private var tagSuggestions: [SearchTagToken] {
        guard let word = lastWord.map(SearchField.fold) else { return [] }
        let chosen = Set(window.searchTokens.map(\.normalizedName))
        return tags
            .filter { !chosen.contains($0.normalizedName) && SearchField.fold($0.name).contains(word) }
            .prefix(8)
            .map { SearchTagToken(normalizedName: $0.normalizedName, name: $0.name) }
    }

    private var projectActions: ProjectActions {
        ProjectActions(
            newProject: { window.editorRequest = .new },
            editProject: selectedProject.map { project in { window.editorRequest = .edit(project) } },
            addFiles: selectedProject.map { _ in { isAddingFiles = true } },
            deleteProject: selectedProject.map { project in { projectPendingDeletion = project } },
            exportProject: selectedProject.map { project in { projectToExport = project } },
            openEntrySheet: selectedProject.map { project in { openWindow(id: EntrySheetWindow.id, value: project.id) } },
            importProject: { isImportingProject = true }
        )
    }

    private func deletionMessage(for project: Project) -> String {
        let contents = project.deletionSummary
        let kept = project.kits.isEmpty
            ? String(localized: "Paints in your catalogue and your tags are kept. This can't be undone.")
            : String(localized: "Its kits stay in your Kits catalogue, not in a project. Paints in your catalogue and your tags are kept. This can't be undone.")
        return contents.isEmpty
            ? String(localized: "The project is empty. \(kept)")
            : String(localized: "Its \(contents) will be deleted. \(kept)")
    }

    private func transfer(_ references: [Reference], to project: Project, mode: ReferenceTransfer.Mode) {
        do {
            let result = try ReferenceTransfer(context: modelContext, library: assetLibrary)
                .transfer(references, to: project, mode: mode)
            guard !result.transferred.isEmpty || !result.duplicates.isEmpty else { return }
            let notice = ReferenceTransferNotice(result: result, mode: mode, project: project)
            transferNotice = notice
            AccessibilityNotification.Announcement(notice.message).post()
        } catch {
            transferError = error.localizedDescription
        }
    }

    private static func restoreTitle(_ outcome: LibraryRestore.Outcome) -> String {
        switch outcome {
        case .restored: String(localized: "Library Restored")
        case .failed: String(localized: "Restore Didn't Finish")
        case .deleted: String(localized: "Library Deleted")
        case .deleteFailed: String(localized: "Couldn't Delete Library")
        }
    }

    private static func restoreMessage(_ outcome: LibraryRestore.Outcome) -> String {
        switch outcome {
        case .restored(let date, let previous):
            String(localized: "Your library is back as it was on \(date.formatted(date: .long, time: .shortened)). The library you had before is kept in “\(previous.lastPathComponent)”, also listed in Settings › Backup.")
        case .failed(let message), .deleteFailed(let message):
            message
        case .deleted:
            String(localized: "BenchBook has started again with a new, empty library. Your backups, and any libraries kept from earlier restores, haven't been touched.")
        }
    }

    private func delete(_ project: Project) {
        // Leave the project and close its image and PDF windows before its records go.
        if selectedProjectID == project.id { window.selection = nil }
        closeWindows(of: project)
        do {
            try ProjectService(context: modelContext).delete(project, library: assetLibrary)
        } catch {
            deletionError = error.localizedDescription
        }
    }

    private func closeWindows(of project: Project) {
        dismissWindow(id: EntrySheetWindow.id, value: project.id)
        for photo in project.buildPhotos {
            dismissWindow(id: ImageViewerWindow.id, value: photo.id)
        }
        for reference in project.references {
            switch reference.kind {
            case .image: dismissWindow(id: ImageViewerWindow.id, value: reference.id)
            case .pdf: dismissWindow(id: PDFViewerWindow.id, value: reference.id)
            default: break
            }
        }
    }

    /// Shows the welcome the first time a new, empty library opens.
    private func offerWelcome() {
        guard !Onboarding.isQuiet,
              Onboarding.takeWelcome(libraryIsEmpty: Onboarding.libraryIsEmpty(modelContext))
        else { return }
        isShowingWelcome = true
    }

    /// Reopens the project last used in the app or share sheet.
    private func restoreSelection() {
        guard window.selection == nil, let id = projectDirectory?.activeProjectID,
              projects.contains(where: { $0.id == id })
        else { return }
        window.selection = .project(id)
    }
}

#Preview {
    ContentView()
        .modelContainer(for: Project.self, inMemory: true)
}
