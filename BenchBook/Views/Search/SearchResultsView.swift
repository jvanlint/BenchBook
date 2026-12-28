import BenchBookCore
import BenchBookModel
import BenchBookServices
import BenchBookUI
import QuickLook
import SwiftData
import SwiftUI

/// Results for a search across every Project: projects, kits, paints,
/// aftermarket parts, then
/// references grouped by project. Matching image boxes and video moments
/// get their own rows so they can be opened directly.
struct SearchResultsView: View {
    let query: SearchQuery
    var title: String = String(localized: "Search")

    @Environment(\.searchIndex) private var searchIndex
    @Environment(\.assetLibrary) private var assetLibrary
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openURL) private var openURL
    @Environment(\.viewerRequests) private var viewerRequests
    @Environment(MainWindowModel.self) private var window: MainWindowModel?

    @State private var selection: SearchResultID?
    @State private var quickLookURL: URL?
    @State private var detailsReference: Reference?
    @AppStorage(ChecklistPanel.isShownKey) private var showsChecklist = false
    @State private var kitEditor: KitEditorView.Request?
    @State private var paintEditor: PaintEditorRequest?
    @State private var aftermarketEditor: AftermarketEditorView.Request?
    @State private var detailsPhoto: BuildPhoto?
    @State private var errorMessage: String?
    /// The latest results, kept on screen while the next search runs.
    @State private var shown: SearchResults?

    /// Searched again when the query changes and after every save.
    private struct SearchRequest: Equatable {
        let query: SearchQuery
        let generation: Int
    }

    var body: some View {
        // Records deleted since the search are left out until it runs again.
        let results = shown?.removingDeleted() ?? SearchResults()

        Group {
            if shown == nil {
                SearchProgressView()
            } else if results.isEmpty, query.words.isEmpty {
                ContentUnavailableView(
                    "No References",
                    systemImage: "tag",
                    description: Text("Nothing has this tag yet. Drag references or build photos onto it in the sidebar.")
                )
            } else if results.isEmpty {
                ContentUnavailableView.search(text: query.words.map(\.text).joined(separator: " "))
            } else {
                list(results)
            }
        }
        .navigationTitle(title)
        .navigationSubtitle(results.summary)
        // Off the main actor; the next keystroke cancels it (#87).
        .task(id: SearchRequest(query: query, generation: searchIndex?.generation ?? 0)) {
            guard let searchIndex else { return }
            if let found = try? await searchIndex.results(for: query) { shown = found }
        }
        .quickLookPreview($quickLookURL)
        .sheet(item: $detailsReference) { reference in
            if reference.kind == .note {
                NoteEditorView(request: .edit(reference))
            } else {
                ReferenceDetailsView(reference: reference)
            }
        }
        .sheet(item: $kitEditor) { request in
            NavigationStack { KitEditorView(request: request) }
        }
        .sheet(item: $paintEditor) { request in
            PaintEditorView(request: request)
        }
        .sheet(item: $aftermarketEditor) { request in
            NavigationStack { AftermarketEditorView(request: request) }
        }
        .sheet(item: $detailsPhoto) { photo in
            BuildPhotoDetailsView(photo: photo)
        }
        .errorAlert(message: $errorMessage)
    }

    private func list(_ results: SearchResults) -> some View {
        List(selection: $selection) {
            ForEach(results.sections) { section in
                Section(section.kind.searchSectionTitle) {
                    ForEach(section.hits) { hit in rows(for: hit) }
                }
            }
            ForEach(results.projectGroups) { group in
                Section {
                    ForEach(group.sections) { section in
                        ForEach(section.hits) { hit in rows(for: hit) }
                    }
                } header: {
                    Text("\(group.project.name) — \(Self.groupSummary(group))")
                }
            }
        }
        .contextMenu(forSelectionType: SearchResultID.self) { ids in
            if let id = ids.first, ids.count == 1 {
                menu(for: id, in: results)
            }
        } primaryAction: { ids in
            if let id = ids.first { activate(id, in: results) }
        }
    }

    /// A found record's row, and rows for the boxes, markups and moments in
    /// it that matched. Each searchable kind has its row here.
    @ViewBuilder
    private func rows(for hit: SearchHit) -> some View {
        switch hit.record {
        case let project as Project:
            projectRow(project).tag(SearchResultID.project(project.id))
        case let kit as Kit:
            kitRow(kit).tag(SearchResultID.kit(kit.id))
        case let paint as Paint:
            paintRow(paint).tag(SearchResultID.paint(paint.id))
        case let item as AftermarketItem:
            aftermarketRow(item).tag(SearchResultID.aftermarket(item.id))
        case let reference as Reference:
            referenceRow(reference, matches: hit.matches).tag(SearchResultID.reference(reference.id))
            ForEach(Array(hit.matches.enumerated()), id: \.offset) { _, match in
                childRow(match, in: reference)
            }
        case let photo as BuildPhoto:
            photoRow(photo, matches: hit.matches).tag(SearchResultID.buildPhoto(photo.id))
            ForEach(Array(hit.matches.enumerated()), id: \.offset) { _, match in
                if case .imageNote(let noteID, _) = match.kind {
                    matchRow(match, systemImage: "rectangle.dashed")
                        .tag(SearchResultID.buildPhotoNote(photo: photo.id, note: noteID))
                        .help("Open the photo at this box")
                }
            }
        case let item as ChecklistItem:
            if let project = item.project {
                checklistRow(item).tag(SearchResultID.checklistItem(project: project.id, item: item.id))
            }
        default:
            EmptyView()
        }
    }

    // MARK: Actions

    @ViewBuilder
    private func menu(for id: SearchResultID, in results: SearchResults) -> some View {
        switch id {
        case .project(let projectID):
            if let project = results.records(Project.self).first(where: { $0.id == projectID }) {
                Button("Show Project") { window?.show(.project(project.id)) }
            }
        case .kit(let kitID):
            if let kit = results.records(Kit.self).first(where: { $0.id == kitID }) {
                Button("Edit Kit…") { kitEditor = .edit(kit) }
                Button("Show in Kits") { window?.show(.kit(kit.id)) }
            }
        case .paint(let paintID):
            if let paint = results.records(Paint.self).first(where: { $0.id == paintID }) {
                Button("Edit Paint…") { paintEditor = .edit(paint) }
                Button("Show in Paints") { window?.show(.paint(paint.id)) }
            }
        case .aftermarket(let itemID):
            if let item = results.records(AftermarketItem.self).first(where: { $0.id == itemID }) {
                Button("Edit Part…") { aftermarketEditor = .edit(item) }
                Button("Show in Aftermarket") { window?.show(.aftermarketItem(item.id)) }
            }
        case .reference(let referenceID), .imageNote(let referenceID, _), .markup(let referenceID, _),
             .moment(let referenceID, _):
            if let reference = reference(referenceID, in: results) {
                Button("Open") { activate(id, in: results) }
                Button("Show in Project") { window?.show(.reference(reference)) }
                if reference.kind == .pdf, reference.asset != nil {
                    Button("Export Marked-Up Copy…") {
                        Task {
                            do {
                                try await MarkupExporter.saveMarkedUpCopy(of: reference, from: assetLibrary)
                            } catch {
                                errorMessage = error.localizedDescription
                            }
                        }
                    }
                }
                Divider()
                Button(reference.kind == .note ? "Edit Note…" : "Edit Details…") { detailsReference = reference }
            }
        case .buildPhoto(let photoID), .buildPhotoNote(let photoID, _):
            if let photo = photo(photoID, in: results) {
                Button("Open") { activate(id, in: results) }
                Button("Show in Project") { window?.show(.buildPhoto(photo)) }
                Divider()
                Button("Edit Details…") { detailsPhoto = photo }
            }
        case .checklistItem(let projectID, _):
            Button("Show in Checklist") { showChecklist(of: projectID) }
        }
    }

    private func activate(_ id: SearchResultID, in results: SearchResults) {
        switch id {
        case .project(let projectID):
            if results.records(Project.self).contains(where: { $0.id == projectID }) { window?.show(.project(projectID)) }
        case .kit(let kitID):
            if let kit = results.records(Kit.self).first(where: { $0.id == kitID }) { kitEditor = .edit(kit) }
        case .paint(let paintID):
            if let paint = results.records(Paint.self).first(where: { $0.id == paintID }) { paintEditor = .edit(paint) }
        case .aftermarket(let itemID):
            if let item = results.records(AftermarketItem.self).first(where: { $0.id == itemID }) { aftermarketEditor = .edit(item) }
        case .reference(let referenceID):
            if let reference = reference(referenceID, in: results) { open(reference) }
        case .imageNote(let referenceID, let noteID):
            viewerRequests?.noteToShow[referenceID] = noteID
            openWindow(id: ImageViewerWindow.id, value: referenceID)
        case .markup(let referenceID, let markupID):
            viewerRequests?.markupToShow[referenceID] = markupID
            openWindow(id: PDFViewerWindow.id, value: referenceID)
        case .moment(let referenceID, let seconds):
            if let source = reference(referenceID, in: results)?.sourcePageURL {
                openURL(VideoLink.playbackURL(for: source, at: seconds))
            }
        case .buildPhoto(let photoID):
            openWindow(id: ImageViewerWindow.id, value: photoID)
        case .buildPhotoNote(let photoID, let noteID):
            viewerRequests?.noteToShow[photoID] = noteID
            openWindow(id: ImageViewerWindow.id, value: photoID)
        case .checklistItem(let projectID, _):
            showChecklist(of: projectID)
        }
    }

    /// Shows the project with its Checklist panel open.
    private func showChecklist(of projectID: UUID) {
        showsChecklist = true
        window?.show(.project(projectID))
    }

    private func photo(_ id: UUID, in results: SearchResults) -> BuildPhoto? {
        results.records(BuildPhoto.self).first { $0.id == id }
    }

    /// Opens a reference the same way the gallery does.
    private func open(_ reference: Reference) {
        switch reference.kind {
        case .image:
            openWindow(id: ImageViewerWindow.id, value: reference.id)
        case .pdf:
            openWindow(id: PDFViewerWindow.id, value: reference.id)
        case .markdown:
            guard let asset = reference.asset else { return }
            let url = assetLibrary.ensureOriginal(for: asset)
            if FileManager.default.fileExists(atPath: url.path) {
                quickLookURL = url
            } else {
                errorMessage = String(localized: "The saved copy of “\(reference.displayTitle)” is missing from the library.")
            }
        case .webpage:
            if let url = reference.sourcePageURL { openURL(url) }
        case .videoLink:
            guard let url = reference.sourcePageURL else { return }
            if let first = reference.sortedVideoMoments.first {
                openURL(VideoLink.playbackURL(for: url, at: first.offsetSeconds))
            } else {
                openURL(url)
            }
        case .textSnippet, .note, nil:
            detailsReference = reference
        }
    }

    private func reference(_ id: UUID, in results: SearchResults) -> Reference? {
        results.records(Reference.self).first { $0.id == id }
    }
}

/// Shown only if the first search takes a while, as when it prepares the
/// index after launch.
private struct SearchProgressView: View {
    @State private var isShown = false

    var body: some View {
        ProgressView()
            .opacity(isShown ? 1 : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task {
                try? await Task.sleep(for: .milliseconds(400))
                isShown = true
            }
    }
}
