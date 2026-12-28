import BenchBookCore
import BenchBookModel
import BenchBookServices
import BenchBookUI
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
    @Environment(\.libraryChanges) private var libraryChanges

    /// Where this window is: sidebar selection, search, and what to reveal.
    @State private var window = MainWindowModel()
    /// Bumped once after launch to build the workspace again (see its `.id`).
    @State private var workspaceRebuild = 0
    @FocusState private var isSearchFocused: Bool
    @State private var deletionError: String?
    /// No projects, kits or paints yet. Counted after each save, not each redraw.
    @State private var libraryIsEmpty = false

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
                onDelete: { window.projectPendingDeletion = $0 },
                onExport: { window.projectToExport = $0 }
            )
            .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 360)
        } detail: {
            detail
                .overlay(alignment: .bottom) {
                    if let notice = window.transferNotice {
                        ReferenceTransferBanner(notice: notice) {
                            window.transferNotice = nil
                            window.selection = .project(notice.projectID)
                        } onClose: {
                            window.transferNotice = nil
                        }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .task(id: notice.id) {
                            try? await Task.sleep(for: .seconds(6))
                            if window.transferNotice?.id == notice.id { window.transferNotice = nil }
                        }
                    }
                }
                .animation(.default, value: window.transferNotice)
        }
        .environment(window)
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
        .onChange(of: window.isSearchFocusRequested) { _, requested in
            guard requested else { return }
            isSearchFocused = true
            window.isSearchFocusRequested = false
        }
        .sheet(isPresented: $window.isShowingWelcome) {
            WelcomeView()
        }
        .sheet(item: $window.editorRequest) { request in
            ProjectEditorView(request: request) { project in
                window.selection = .project(project.id)
            }
        }
        .fileImporter(
            isPresented: $window.isAddingFiles,
            allowedContentTypes: ItemProviderReader.fileTypes,
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result, let project = selectedProject {
                captureCoordinator?.capture(fileURLs: urls, into: project)
            }
        }
        .sheet(item: playlistRequest) { request in
            PlaylistImportView(request: request)
        }
        .messageAlert(captureCoordinator?.report) { captureCoordinator?.report = nil }
        .confirmationDialog(
            "Delete “\(window.projectPendingDeletion?.name ?? "")”?",
            isPresented: $window.projectPendingDeletion.isPresent(),
            presenting: window.projectPendingDeletion
        ) { project in
            Button("Delete Project", role: .destructive) { delete(project) }
        } message: { project in
            Text(deletionMessage(for: project))
        }
        .errorAlert("Couldn't Delete Project", message: $deletionError)
        .errorAlert("Couldn't Move or Copy", message: $window.transferError)
        .alert(
            restoreNotice?.outcome.map { Self.restoreTitle($0) } ?? "",
            isPresented: .presenting(restoreNotice?.outcome) { restoreNotice?.dismiss() },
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
            exportRequest: $window.projectToExport,
            isImporting: $window.isImportingProject,
            willReplace: { project in
                if selectedProjectID == project.id { window.selection = nil }
                closeWindows(of: project)
            },
            didImport: { id in window.selection = .project(id) }
        ))
        // The menu bar's commands act on the focused window.
        .focusedSceneValue(window)
        .onChange(of: selectedProject, initial: true) { _, project in window.selectedProject = project }
        .onAppear(perform: restoreSelection)
        .onAppear(perform: offerWelcome)
        .onChange(of: libraryChanges?.generation, initial: true) {
            libraryIsEmpty = Onboarding.libraryIsEmpty(modelContext)
        }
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
        } else if window.selection == .aftermarket {
            AftermarketCatalogueView(revealID: $window.revealAftermarketID)
        } else if window.selection == .paints {
            PaintCatalogueView(revealID: $window.revealPaintID)
        } else if window.selection == .shoppingList {
            ShoppingListView()
        } else if let project = selectedProject {
            ProjectWorkspaceView(
                project: project,
                revealReferenceID: $window.revealReferenceID,
                revealBuildPhotoID: $window.revealBuildPhotoID
            )
            // A fresh workspace per Project, so each one opens on References.
            // Built once more just after the window opens: tiles in the
            // workspace built while it's being restored never get drops, so
            // they couldn't be dragged into order or have tags dropped on
            // them until another project was chosen (#116).
            .id("\(project.id)-\(workspaceRebuild)")
            .task {
                guard workspaceRebuild == 0 else { return }
                try? await Task.sleep(for: .milliseconds(800))
                workspaceRebuild = 1
            }
        } else if projects.isEmpty, libraryIsEmpty {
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

    private func deletionMessage(for project: Project) -> String {
        let contents = project.deletionSummary
        let kept = switch (project.kits.isEmpty, project.aftermarketItems.isEmpty) {
        case (true, true):
            String(localized: "Paints in your catalogue and your tags are kept. This can't be undone.")
        case (false, true):
            String(localized: "Its kits stay in your Kits catalogue, not in a project. Paints in your catalogue and your tags are kept. This can't be undone.")
        case (true, false):
            String(localized: "Its aftermarket parts stay in your Aftermarket catalogue, not in a project. Paints in your catalogue and your tags are kept. This can't be undone.")
        case (false, false):
            String(localized: "Its kits and aftermarket parts stay in your catalogues, not in a project. Paints in your catalogue and your tags are kept. This can't be undone.")
        }
        return contents.isEmpty
            ? String(localized: "The project is empty. \(kept)")
            : String(localized: "Its \(contents) will be deleted. \(kept)")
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
        window.isShowingWelcome = true
    }

    /// The first playlist link waiting for the user to choose its videos.
    private var playlistRequest: Binding<PlaylistRequest?> {
        Binding {
            captureCoordinator?.playlistRequests.first
        } set: { request in
            guard request == nil, let captureCoordinator, !captureCoordinator.playlistRequests.isEmpty else { return }
            captureCoordinator.playlistRequests.removeFirst()
        }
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
