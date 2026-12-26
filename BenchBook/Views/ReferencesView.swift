import AppKit
import BenchBookCore
import BenchBookModel
import BenchBookServices
import OSLog
import QuickLook
import SwiftData
import SwiftUI
import TipKit

/// The References section: a filter bar and a grid of tiles, in the
/// project's sort (#116).
struct ReferencesView: View {
    let project: Project
    /// For the sort, which the menu bar's View › Sort By also changes.
    let workspace: WorkspaceModel
    @Binding var filter: ReferenceFilter
    @Binding var revealID: UUID?
    let onAddFiles: () -> Void
    let onNewNote: () -> Void

    @Query private var references: [Reference]
    @Query(sort: [SortDescriptor(\Tag.name, comparator: .localizedStandard)])
    private var allTags: [Tag]
    @Query(sort: [SortDescriptor(\Project.name, comparator: .localizedStandard)])
    private var allProjects: [Project]

    @Environment(\.modelContext) private var modelContext
    @Environment(\.assetLibrary) private var assetLibrary
    @Environment(\.openURL) private var openURL
    @Environment(\.linkInfoService) private var linkInfoService
    @Environment(\.captureCoordinator) private var captureCoordinator
    @Environment(\.openWindow) private var openWindow
    @Environment(MainWindowModel.self) private var window: MainWindowModel?
    @Environment(\.appearsActive) private var appearsActive

    /// The tile with keyboard focus.
    @FocusState private var focusedID: UUID?
    /// Selection, the selection rectangle and scrolling, shared with Build Photos.
    @State private var gallery = GallerySelection()
    /// The tile a dragged tag is over.
    @State private var tagDropTargetID: UUID?
    /// Where dragged tiles would land, shown as a line beside a tile.
    @State private var reorderTarget: ReferenceOrder.Placement?
    @State private var tagEditing: TagEditingTarget?
    @State private var quickLookURL: URL?
    @State private var detailsReference: Reference?
    @State private var errorMessage: String?
    @State private var safari = SafariExtension()
    @AppStorage("references.tileSize") private var tileSize = GalleryTileSize.standard
    private let addResearchTip = AddResearchTip()
    private let safariTip = SafariExtensionTip()
    private let tagTip = TagReferencesTip()

    /// Tips that appear once each, as the project fills up.
    private var tips: some View {
        VStack(spacing: 8) {
            TipView(addResearchTip)
            TipView(safariTip) { action in
                if action.id == SafariExtensionTip.openSettingsAction {
                    safari.openSafariSettings()
                }
            }
            TipView(tagTip)
        }
    }

    init(project: Project, workspace: WorkspaceModel, filter: Binding<ReferenceFilter>, revealID: Binding<UUID?>,
         onAddFiles: @escaping () -> Void, onNewNote: @escaping () -> Void) {
        self.project = project
        self.workspace = workspace
        _filter = filter
        _revealID = revealID
        self.onAddFiles = onAddFiles
        self.onNewNote = onNewNote
        let projectID = project.id
        _references = Query(
            filter: #Predicate<Reference> { $0.project?.id == projectID },
            sort: [SortDescriptor(\Reference.capturedAt, order: .reverse)]
        )
    }

    var body: some View {
        // Worked out once per update and passed down, not re-filtered per use.
        let listing = ReferenceListing(ordered, filter: filter)
        let selected = listing.selected(gallery.selected)
        Group {
            if references.isEmpty {
                ContentUnavailableView {
                    Label("No References", systemImage: "photo.on.rectangle.angled")
                } description: {
                    Text("Drag images, PDFs, Markdown files, links or text here, paste them, or use the Share menu in your browser and choose BenchBook. You can also write your own notes.")
                } actions: {
                    Button("Add Files…", action: onAddFiles)
                    Button("New Note…", action: onNewNote)
                }
            } else {
                VStack(spacing: 0) {
                    ReferenceFilterBar(
                        filter: $filter,
                        workspace: workspace,
                        kinds: listing.kindCounts,
                        tags: listing.tagUsage,
                        totalCount: references.count
                    )
                    Divider()
                    if listing.visible.isEmpty {
                        ContentUnavailableView {
                            Label("No Matching References", systemImage: "line.3.horizontal.decrease.circle")
                        } description: {
                            Text("No references in this project match the type and tags you've chosen.")
                        } actions: {
                            Button("Clear Filters") { filter = ReferenceFilter() }
                        }
                    } else {
                        grid(listing.visible, selected: selected)
                    }
                }
            }
        }
        // Full height, so the bar sits at the bottom even under an empty state.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceStatusBar(project: project, tileSize: references.isEmpty ? nil : $tileSize,
                               parts: statusParts(listing, selected: selected))
        }
        .onChange(of: references.count, initial: true) { _, count in
            ReferenceTipState.referenceCount = count
        }
        .task(id: appearsActive) {
            guard appearsActive else { return }
            await safari.refresh()
            let isOff = safari.state == .off && safari.outdatedSafariVersion == nil
            ReferenceTipState.safariExtensionIsOff = isOff
            // With the extension on, unusable or unknown, there's no Safari tip to wait for.
            if !isOff { ReferenceTipState.safariTipDone = true }
        }
        .task {
            for await status in addResearchTip.statusUpdates {
                if case .invalidated = status { ReferenceTipState.addResearchTipDone = true }
            }
        }
        .task {
            for await status in safariTip.statusUpdates {
                if case .invalidated = status { ReferenceTipState.safariTipDone = true }
            }
        }
        .onChange(of: references.map(\.updatedAt), initial: true) {
            let listing = ReferenceListing(references, filter: filter)
            filter.prune(
                availableKinds: Set(listing.kindCounts.map(\.kind)),
                availableTags: Set(listing.tagUsage.map(\.normalizedName))
            )
        }
        // Show a Reference found by search: clear filters that could hide it.
        .onChange(of: revealID, initial: true) { _, id in
            guard let id, references.contains(where: { $0.id == id }) else { return }
            filter = ReferenceFilter()
            focusedID = id
            gallery.reveal(id)
            revealID = nil
        }
        .quickLookPreview($quickLookURL, in: previewableURLs(listing.visible))
        .sheet(item: $detailsReference) { reference in
            if reference.kind == .note {
                NoteEditorView(request: .edit(reference))
            } else {
                ReferenceDetailsView(reference: reference)
            }
        }
        .sheet(item: $tagEditing) { target in
            ReferenceTagsSheet(references: target.references)
        }
        // Project › Edit Tags… acts on the focused gallery's selection.
        .focusedSceneValue(gallery)
        .onChange(of: gallery.tagEditRequest) { _, ids in
            guard ids != nil else { return }
            gallery.tagEditRequest = nil
            let chosen = selectedReferences
            if !chosen.isEmpty { tagEditing = TagEditingTarget(references: chosen) }
        }
        .confirmationDialog(
            pendingDeletion.count == 1
                ? "Delete “\(pendingDeletion.first?.displayTitle ?? "")”?"
                : "Delete \(pendingDeletion.count) References?",
            isPresented: $gallery.pendingDeletion.isNotEmpty()
        ) {
            Button("Delete", role: .destructive) { delete(pendingDeletion) }
        } message: {
            Text(pendingDeletion.count == 1
                 ? "This removes the reference and its saved copy from BenchBook. This can't be undone."
                 : "This removes the references and their saved copies from BenchBook. This can't be undone.")
        }
        .errorAlert(message: $errorMessage)
    }

    /// "25 references · 3 selected", or "8 of 25" while filtered.
    private func statusParts(_ listing: ReferenceListing, selected: [Reference]) -> [String] {
        let count = filter.isActive
            ? String(localized: "\(listing.visible.count) of \(references.count)")
            : String(localized: "\(references.count) references")
        return [count] + selectedPart(selected.count)
    }

    private func grid(_ visible: [Reference], selected: [Reference]) -> some View {
        SelectableGallery(selection: gallery, order: visible.map(\.id), focusedID: $focusedID) {
            // Tips scroll with the tiles, so they can never make the window taller.
            VStack(spacing: 16) {
                tips
                LazyVGrid(columns: GalleryTileSize.columns(tileSize), spacing: 16) {
                    ForEach(visible) { reference in
                        tile(reference, selected: selected)
                    }
                }
                .environment(\.galleryTileSize, tileSize)
            }
        }
    }

    private func tile(_ reference: Reference, selected: [Reference]) -> some View {
        let targets = targets(for: reference, selected: selected)
        return ReferenceTile(
            reference: reference,
            highlight: TileHighlight(isSelected: gallery.selected.contains(reference.id), galleryIsActive: gallery.isActive),
            isProjectPhoto: project.projectPhotoID == reference.id
        )
            .overlay {
                if tagDropTargetID == reference.id {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(Color.accentColor, lineWidth: 3)
                }
            }
            .overlay(alignment: reorderTarget == .after(reference.id) ? .trailing : .leading) {
                // Where dragged tiles will land: a line in the gap beside this tile.
                if reorderTarget?.target == reference.id {
                    Capsule()
                        .fill(Color.accentColor)
                        .frame(width: 4)
                        .padding(.vertical, 2)
                        .offset(x: reorderTarget == .after(reference.id) ? 10 : -10)
                        .allowsHitTesting(false)
                }
            }
            .galleryTile(reference.id, selection: gallery, focusedID: $focusedID) { open(reference) }
            .onKeyPress(.return) {
                open(reference)
                return .handled
            }
            .onKeyPress(.space) {
                quickLook(reference)
                return .handled
            }
            .contextMenu { menu(for: targets) }
            // Drag tiles onto a tag in the sidebar to tag them.
            .draggable(ReferencesDragItem(referenceIDs: targets.map(\.id))) {
                dragPreview(for: reference, count: targets.count)
            }
            // Drop a tag from the sidebar here to tag this tile, or the
            // whole selection when this tile is part of it. Drop tiles
            // beside it to move them there.
            .modifier(ReferenceTileDrop(
                referenceID: reference.id, tagTargetID: $tagDropTargetID, reorderTarget: $reorderTarget,
                onTags: { applyDroppedTags($0, to: targets) },
                onReferences: { move($0, $1) }
            ))
            .accessibilityAction(named: "Open") { open(reference) }
            .accessibilityAction(named: "Edit Tags") { tagEditing = TagEditingTarget(references: targets) }
            .accessibilityAction(named: "Edit Details") { detailsReference = reference }
            .accessibilityAction(named: "Move to Start") { moveToEdge(targets, toEnd: false) }
            .accessibilityAction(named: "Move to End") { moveToEdge(targets, toEnd: true) }
    }

    private func dragPreview(for reference: Reference, count: Int) -> some View {
        Label(
            count == 1 ? reference.displayTitle : String(localized: "\(count) References"),
            systemImage: count == 1 ? (reference.kind?.systemImage ?? "doc") : "square.stack"
        )
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.regularMaterial, in: Capsule())
    }

    // MARK: Selection

    /// Selected References in grid order, for actions. Views use the
    /// listing worked out in `body`.
    private var selectedReferences: [Reference] {
        ReferenceListing(ordered, filter: filter).selected(gallery.selected)
    }

    /// Every reference, in the project's sort.
    private var ordered: [Reference] {
        ReferenceOrder.sorted(references, by: project.referenceSort, ascending: project.referencesAscending)
    }

    // MARK: Custom order (#116)

    /// Moves the dragged references beside a tile, starting the custom
    /// order from the one on screen when sorted by name or date.
    private func move(_ ids: [UUID], _ placement: ReferenceOrder.Placement) {
        let ours = Set(references.map(\.id))
        let moving = ids.filter(ours.contains)
        Logger.capture.notice("SORTDEBUG move \(moving.count, privacy: .public) of \(ids.count, privacy: .public)")
        guard let order = ReferenceOrder.moving(moving, placement, in: ordered.map(\.id)) else { return }
        workspace.arrangeReferences(order)
    }

    /// Move to Start or Move to End, among the tiles showing.
    private func moveToEdge(_ targets: [Reference], toEnd: Bool) {
        let all = ordered
        let visible = ReferenceListing(all, filter: filter).visible.map(\.id)
        guard let order = ReferenceOrder.moving(targets.map(\.id), toEnd: toEnd, visible: visible, in: all.map(\.id))
        else { return }
        workspace.arrangeReferences(order)
    }

    /// What an action on `reference` applies to: the whole selection when
    /// the tile is part of it, otherwise just that tile.
    private func targets(for reference: Reference, selected: [Reference]) -> [Reference] {
        gallery.selected.contains(reference.id) && gallery.selected.count > 1 ? selected : [reference]
    }

    /// The references waiting for the user to confirm deleting them.
    private var pendingDeletion: [Reference] {
        gallery.pendingDeletion.compactMap { id in references.first { $0.id == id } }
    }

    // MARK: Tags

    private func applyDroppedTags(_ items: [TagDragItem], to references: [Reference]) -> Bool {
        let ids = Set(items.map(\.tagID))
        let dropped = allTags.filter { ids.contains($0.id) }
        guard !dropped.isEmpty else { return false }
        do {
            let service = TagService(context: modelContext)
            for tag in dropped { try service.add(tag, to: references) }
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// Tags with checkmarks. Choosing one adds it to every target, or
    /// removes it when they all have it already.
    @ViewBuilder
    private func tagsMenu(for targets: [Reference]) -> some View {
        Menu("Tags") {
            let service = TagService(context: modelContext)
            ForEach(allTags) { tag in
                let state = service.state(of: tag, on: targets)
                let onCount = targets.count { reference in reference.tagLinks.contains { $0.tag?.id == tag.id } }
                TagToggle(tag: tag, state: state, count: onCount, of: targets.count) {
                    do { try service.toggle(tag, on: targets) } catch { errorMessage = error.localizedDescription }
                }
            }
            if !allTags.isEmpty { Divider() }
            Button("Edit Tags…") { tagEditing = TagEditingTarget(references: targets) }
        }
    }

    @ViewBuilder
    private func menu(for targets: [Reference]) -> some View {
        if targets.count == 1, let reference = targets.first {
            singleMenu(for: reference)
        } else {
            compareMenu(for: targets)
            tagsMenu(for: targets)
            Button("Edit Tags…") { tagEditing = TagEditingTarget(references: targets) }
                .keyboardShortcut("t", modifiers: [.command, .control])
            arrangeButtons(for: targets)
            transferMenus(for: targets)
            entrySheetButton(for: targets)
            Divider()
            Button("Delete \(targets.count) References…", role: .destructive) { gallery.pendingDeletion = targets.map(\.id) }
        }
    }

    @ViewBuilder
    private func singleMenu(for reference: Reference) -> some View {
        Button("Open") { open(reference) }
        if reference.asset != nil {
            Button("Quick Look") { quickLook(reference) }
            Button("Open in Default App") { openInDefaultApp(reference) }
        }
        if reference.kind == .pdf, reference.asset != nil {
            Button("Export Marked-Up Copy…") { exportMarkedUpCopy(of: reference) }
        }
        if reference.kind == .videoLink {
            ForEach(reference.sortedVideoMoments) { moment in
                if let source = reference.sourcePageURL {
                    Button("Open at \(VideoLink.format(seconds: moment.offsetSeconds))") {
                        openURL(VideoLink.playbackURL(for: source, at: moment.offsetSeconds))
                    }
                }
            }
        }
        if let source = reference.sourcePageURL, reference.kind != .webpage {
            Button("Open Source Page") { openURL(source) }
        }
        if reference.kind == .videoLink || reference.kind == .webpage, let source = reference.sourcePageURL,
           let playlistID = VideoPlaylist.playlistID(in: source) {
            Button("Add Videos from Playlist…") {
                captureCoordinator?.playlistRequests.append(PlaylistRequest(playlistID: playlistID, url: source, project: project))
            }
        }
        if reference.hasFetchedPreview, let linkInfoService {
            Button(reference.kind == .webpage ? "Refresh Page Preview" : "Refresh Video Details") {
                Task { await linkInfoService.refresh(reference) }
            }
        }
        Divider()
        tagsMenu(for: [reference])
        if !reference.tags.isEmpty {
            Menu("Filter by Tag") {
                ForEach(reference.tags) { tag in
                    Button(tag.name) { filter.tags.insert(tag.normalizedName) }
                }
            }
        }
        if let kind = reference.kind {
            Button("Show Only \(kind.pluralName)") { filter.kind = kind }
        }
        Divider()
        Button(reference.kind == .note ? "Edit Note…" : "Edit Details…") { detailsReference = reference }
        if project.projectPhotoID == reference.id {
            Button("Remove as Project Photo") { setProjectPhoto(nil) }
        } else if ProjectPhoto.canBe(reference) {
            Button("Set as Project Photo") { setProjectPhoto(reference) }
        }
        arrangeButtons(for: [reference])
        transferMenus(for: [reference])
        entrySheetButton(for: [reference])
        Divider()
        Button("Delete…", role: .destructive) { gallery.pendingDeletion = [reference.id] }
    }

    /// Add to Entry Sheet, for the images among the targets: only images
    /// print on the sheet. Starts the sheet if needed and shows its window.
    @ViewBuilder
    private func entrySheetButton(for targets: [Reference]) -> some View {
        let images = targets.filter { EntrySheetRules.canShow($0) }
        if !images.isEmpty {
            Button(images.count == 1 ? "Add to Entry Sheet" : "Add \(images.count) Images to Entry Sheet") {
                do {
                    let entrySheets = EntrySheetService(context: modelContext)
                    try entrySheets.add(images, to: try entrySheets.sheet(for: project))
                    openWindow(id: EntrySheetWindow.id, value: project.id)
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    /// Open Side by Side, when two or more images are selected.
    @ViewBuilder
    private func compareMenu(for targets: [Reference]) -> some View {
        let images = targets.filter { $0.kind == .image }
        if images.count > 1 {
            if ImageComparison.canCompare(images.count) {
                Button("Open Side by Side") { compare(images) }
            } else {
                Button("Open Side by Side (Up to \(ImageComparison.maximumImages) Images)") {}
                    .disabled(true)
            }
            Divider()
        }
    }

    /// Move to Project and Copy to Project, listing the other projects.
    private var transfer: ReferenceTransfer { ReferenceTransfer(context: modelContext, library: assetLibrary) }

    /// A way to reorder without dragging. Either one sorts by Custom.
    @ViewBuilder
    private func arrangeButtons(for targets: [Reference]) -> some View {
        Divider()
        Button("Move to Start") { moveToEdge(targets, toEnd: false) }
        Button("Move to End") { moveToEdge(targets, toEnd: true) }
    }

    @ViewBuilder
    private func transferMenus(for targets: [Reference]) -> some View {
        let others = allProjects.filter { $0.id != project.id }
        if let window, !others.isEmpty {
            Divider()
            Menu("Move to Project") {
                ForEach(others) { other in
                    Button(other.name) {
                        gallery.deselect(targets.map(\.id))
                        window.transfer(targets, to: other, mode: .move, with: transfer)
                    }
                }
            }
            Menu("Copy to Project") {
                ForEach(others) { other in
                    Button(other.name) { window.transfer(targets, to: other, mode: .copy, with: transfer) }
                }
            }
        }
    }

    /// Originals of the visible image, PDF and Markdown references, for Quick Look's previous/next.
    private func previewableURLs(_ visible: [Reference]) -> [URL] {
        visible.compactMap { $0.asset.map { assetLibrary.ensureOriginal(for: $0) } }
    }

    private func open(_ reference: Reference) {
        focusedID = reference.id
        // Opening one of several selected images compares them.
        if reference.kind == .image, gallery.selected.contains(reference.id) {
            let images = selectedReferences.filter { $0.kind == .image }
            if images.count > 1, ImageComparison.canCompare(images.count) {
                compare(images)
                return
            }
        }
        if !gallery.selected.contains(reference.id) {
            gallery.selectOnly(reference.id)
        }
        switch reference.kind {
        case .image:
            openWindow(id: ImageViewerWindow.id, value: reference.id)
        case .pdf:
            openWindow(id: PDFViewerWindow.id, value: reference.id)
        case .markdown:
            quickLook(reference)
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

    /// Space bar preview, as in Finder. Non-file references open normally.
    private func quickLook(_ reference: Reference) {
        guard reference.asset != nil else {
            open(reference)
            return
        }
        focusedID = reference.id
        if let url = originalURL(of: reference) {
            quickLookURL = url
        }
    }

    private func compare(_ images: [Reference]) {
        openWindow(id: ImageComparisonWindow.id, value: images.map(\.id))
    }

    /// Saves a copy of a PDF with its markups drawn in.
    private func exportMarkedUpCopy(of reference: Reference) {
        Task {
            do {
                try await MarkupExporter.saveMarkedUpCopy(of: reference, from: assetLibrary)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func openInDefaultApp(_ reference: Reference) {
        guard let url = originalURL(of: reference) else { return }
        NSWorkspace.shared.open(url)
    }

    private func originalURL(of reference: Reference) -> URL? {
        guard let asset = reference.asset else { return nil }
        let url = assetLibrary.ensureOriginal(for: asset)
        guard FileManager.default.fileExists(atPath: url.path) else {
            errorMessage = String(localized: "The saved copy of “\(reference.displayTitle)” is missing from the library.")
            return nil
        }
        return url
    }

    private func setProjectPhoto(_ reference: Reference?) {
        do {
            try ReferenceService(context: modelContext, library: assetLibrary).setProjectPhoto(reference, for: project)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func delete(_ chosen: [Reference]) {
        let service = ReferenceService(context: modelContext, library: assetLibrary)
        for reference in chosen {
            do {
                try service.delete(reference)
            } catch {
                errorMessage = error.localizedDescription
                break
            }
        }
        gallery.deselect(chosen.map(\.id))
    }
}
