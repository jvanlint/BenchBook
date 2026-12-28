import BenchBookCore
import BenchBookModel
import BenchBookServices
import BenchBookUI
import OSLog
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// What the sidebar can show in the main area.
enum SidebarItem: Hashable {
    /// The library-wide Kits catalogue.
    case kits
    /// The library-wide Aftermarket catalogue (#119).
    case aftermarket
    case paints
    /// Paints to buy for projects that aren't Completed.
    case shoppingList
    /// The page for managing every tag.
    case tags
    /// Everything with one tag, across all projects.
    case tag(UUID)
    case project(UUID)

    var projectID: UUID? {
        if case .project(let id) = self { id } else { nil }
    }
}

struct ProjectSidebar: View {
    let projects: [Project]
    @Binding var selection: SidebarItem?
    let onAdd: () -> Void
    let onEdit: (Project) -> Void
    let onDelete: (Project) -> Void
    var onExport: (Project) -> Void = { _ in }

    @Environment(\.openWindow) private var openWindow
    @Query private var tags: [Tag]
    @Query private var paintSelections: [ProjectPaint]
    @Query(filter: #Predicate<Kit> { !$0.isOwned && $0.project != nil }) private var kitsNotOwned: [Kit]
    @Query(filter: #Predicate<AftermarketItem> { !$0.isOwned && $0.project != nil }) private var partsNotOwned: [AftermarketItem]
    @AppStorage("sidebar.showsAllTags") private var showsAllTags = false
    @AppStorage("sidebar.projectStatusFilter") private var statusFilterValue = ProjectStatusFilter.all.storageValue
    @AppStorage("sidebar.projectSort") private var projectSort = ProjectSort.name
    @State private var nameSheet: TagNameSheet.Mode?
    @State private var tagPendingDeletion: Tag?

    /// Most used first. Collapsed, only the top ten are listed.
    private static let collapsedTagCount = 10

    private var sortedTags: [Tag] { tags.sorted(by: Tag.byUsage) }

    private var visibleTags: [Tag] {
        showsAllTags ? sortedTags : Array(sortedTags.prefix(Self.collapsedTagCount))
    }

    private var statusFilter: ProjectStatusFilter {
        get { ProjectStatusFilter(storageValue: statusFilterValue) }
        nonmutating set { statusFilterValue = newValue.storageValue }
    }

    /// How many paints, kits and aftermarket parts are on the shopping list.
    private var itemsToBuy: Int {
        Set(paintSelections.compactMap(\.selectedPaint).flatMap(\.shoppingPaints).filter(\.isToBuy).map(\.id)).count
            + kitsNotOwned.filter(\.isNeeded).count + partsNotOwned.filter(\.isNeeded).count
    }

    /// Projects marked as favourites, listed in their own section above
    /// Projects, whatever the status filter.
    private var favoriteProjects: [Project] {
        projectSort.sorted(projects.filter(\.isFavorite))
    }

    /// The rest, as the status filter and sort choose. A favourite is listed
    /// under Favourites only, so a project never has two rows.
    private var visibleProjects: [Project] {
        projectSort.sorted(projects.filter { !$0.isFavorite && statusFilter.includes($0.status) })
    }

    var body: some View {
        List(selection: $selection) {
            // Only once a project has been added to Favourites.
            if !favoriteProjects.isEmpty {
                Section("Favourites") {
                    ForEach(favoriteProjects) { project in
                        ProjectRow(project: project)
                            .tag(SidebarItem.project(project.id))
                            .contextMenu { projectMenu(for: project) }
                    }
                }
            }
            Section {
                ForEach(visibleProjects) { project in
                    ProjectRow(project: project)
                        .tag(SidebarItem.project(project.id))
                        .contextMenu { projectMenu(for: project) }
                }
                if visibleProjects.isEmpty, case .status(let status) = statusFilter, count(of: status) == 0, !projects.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("No \(status.displayName) Projects")
                            .foregroundStyle(.secondary)
                        Button("Show All Projects") { statusFilter = .all }
                            .buttonStyle(.link)
                    }
                    .font(.callout)
                    .selectionDisabled()
                }
            } header: {
                projectsHeader
            }
            Section("Library") {
                Label("Kits", systemImage: "shippingbox")
                    .tag(SidebarItem.kits)
                Label("Aftermarket", systemImage: "puzzlepiece")
                    .tag(SidebarItem.aftermarket)
                Label("Paints", systemImage: "paintpalette")
                    .tag(SidebarItem.paints)
                HStack {
                    Label("Shopping List", systemImage: "cart")
                    Spacer()
                    if itemsToBuy > 0 {
                        CountBadge(count: itemsToBuy)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityValue(itemsToBuy > 0 ? Text("\(itemsToBuy) to buy") : Text(verbatim: ""))
                .tag(SidebarItem.shoppingList)
                Label("Tags", systemImage: "tag")
                    .tag(SidebarItem.tags)
            }
            if !tags.isEmpty {
                Section("Tags") {
                    ForEach(visibleTags) { tag in
                        TagRow(tag: tag)
                            .tag(SidebarItem.tag(tag.id))
                            .contextMenu {
                                Button("Show Tagged Items") { selection = .tag(tag.id) }
                                Button("Rename…") { nameSheet = .rename(tag) }
                                TagColorPicker(tags: [tag])
                                Divider()
                                Button("Manage Tags…") { selection = .tags }
                                Button("Delete Tag…", role: .destructive) { tagPendingDeletion = tag }
                            }
                    }
                    if tags.count > Self.collapsedTagCount {
                        Button(showsAllTags ? "Show Less" : "Show More (\(tags.count - Self.collapsedTagCount))") {
                            showsAllTags.toggle()
                        }
                        .buttonStyle(.plain)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .help(showsAllTags ? "Show only the ten most used tags" : "Show every tag")
                    }
                }
            }
        }
        // Asks first, as the right-click menu does.
        .onDeleteCommand {
            switch selection {
            case .project(let id):
                if let project = projects.first(where: { $0.id == id }) { onDelete(project) }
            case .tag(let id):
                tagPendingDeletion = tags.first { $0.id == id }
            default:
                break
            }
        }
        .toolbar {
            ToolbarItem {
                Button("Add Project", systemImage: "plus", action: onAdd)
                    .help("Add Project")
            }
        }
        .sheet(item: $nameSheet) { mode in
            NavigationStack { TagNameSheet(mode: mode) }
        }
        .confirmationDialog(
            "Delete “\(tagPendingDeletion?.name ?? "")”?",
            isPresented: $tagPendingDeletion.isPresent(),
            presenting: tagPendingDeletion
        ) { tag in
            Button("Delete", role: .destructive) { delete(tag) }
        } message: { tag in
            Text(tag.usageCount == 0
                 ? "No references or build photos use it."
                 : "It will be removed from \(tag.usageSummary), which aren't deleted.")
        }
    }

    @Environment(\.modelContext) private var modelContext

    // MARK: Status

    private var projectsHeader: some View {
        HStack {
            if case .status(let status) = statusFilter {
                Text("Projects · \(status.displayName)")
            } else {
                Text("Projects")
            }
            Spacer()
            Menu {
                Picker("Show", selection: Binding(get: { statusFilter }, set: { statusFilter = $0 })) {
                    Text("All Projects (\(projects.count))").tag(ProjectStatusFilter.all)
                    Divider()
                    ForEach(ProjectStatus.allCases) { status in
                        Text("\(status.displayName) (\(count(of: status)))")
                            .tag(ProjectStatusFilter.status(status))
                    }
                }
                .pickerStyle(.inline)
                Picker("Sort By", selection: $projectSort) {
                    ForEach(ProjectSort.allCases) { sort in
                        Text(sort.displayName).tag(sort)
                    }
                }
                .pickerStyle(.inline)
            } label: {
                Image(systemName: statusFilter == .all
                      ? "line.3.horizontal.decrease.circle"
                      : "line.3.horizontal.decrease.circle.fill")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Show projects by status, and sort them")
            .accessibilityLabel("Filter and Sort Projects")
        }
    }

    private func count(of status: ProjectStatus) -> Int {
        projects.filter { $0.status == status }.count
    }

    /// A project's right-click menu, the same under Favourites and Projects.
    @ViewBuilder
    private func projectMenu(for project: Project) -> some View {
        Button("Edit Project…") { onEdit(project) }
        statusMenu(for: project)
        Button(project.isFavorite ? "Remove from Favourites" : "Add to Favourites") {
            try? ProjectService(context: modelContext).setFavorite(!project.isFavorite, for: project)
        }
        Divider()
        Button("Entry Sheet…") {
            openWindow(id: EntrySheetWindow.id, value: project.id)
        }
        Button("Export Project…") { onExport(project) }
        Divider()
        Button("Delete Project…", role: .destructive) { onDelete(project) }
    }

    private func statusMenu(for project: Project) -> some View {
        Picker("Status", selection: Binding(
            get: { project.status },
            set: { status in try? ProjectService(context: modelContext).setStatus(status, for: project) }
        )) {
            ForEach(ProjectStatus.allCases) { status in
                Text(status.displayName).tag(status)
            }
        }
    }

    private func delete(_ tag: Tag) {
        if selection == .tag(tag.id) { selection = .tags }
        try? TagService(context: modelContext).delete([tag])
    }
}

/// A tag in the sidebar. Drag it onto references to tag them, or drag
/// references onto it.
private struct TagRow: View {
    let tag: Tag

    @Environment(\.modelContext) private var modelContext
    @State private var isDropTargeted = false

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(tag.displayColor)
                .frame(width: 9, height: 9)
                .accessibilityHidden(true)
            Text(tag.name)
                .lineLimit(1)
            Spacer()
            CountBadge(count: tag.usageCount)
                .accessibilityLabel(tag.usageSummary)
        }
        .contentShape(Rectangle())
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(tag.displayColor, lineWidth: 2)
                    .padding(-4)
            }
        }
        .draggable(TagDragItem(tagID: tag.id)) {
            TagChips.chip(tag.name, color: tag.displayColor)
        }
        .dropDestination(for: ReferencesDragItem.self) { items, _ in
            tagReferences(items.flatMap(\.referenceIDs))
        } isTargeted: { isDropTargeted = $0 }
        .help("Drag onto references or build photos to tag them, or drag them here")
    }

    /// Tags dragged references and build photos; the IDs can be either.
    private func tagReferences(_ ids: [UUID]) -> Bool {
        guard !ids.isEmpty else { return false }
        do {
            let service = TagService(context: modelContext)
            let references = try modelContext.fetch(FetchDescriptor<Reference>(predicate: #Predicate { ids.contains($0.id) }))
            let photos = try modelContext.fetch(FetchDescriptor<BuildPhoto>(predicate: #Predicate { ids.contains($0.id) }))
            if !references.isEmpty { try service.add(tag, to: references) }
            if !photos.isEmpty { try service.add(tag, to: photos) }
            return !references.isEmpty || !photos.isEmpty
        } catch {
            Logger.capture.error("Tagging dropped references failed: \(error.localizedDescription, privacy: .private)")
            return false
        }
    }
}

private struct ProjectRow: View {
    let project: Project

    @Environment(\.captureCoordinator) private var captureCoordinator
    @Environment(MainWindowModel.self) private var window: MainWindowModel?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.assetLibrary) private var assetLibrary
    @State private var isDropTargeted = false

    var body: some View {
        HStack(spacing: 10) {
            ProjectRowPhoto(photo: project.projectPhoto, name: project.name)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(project.name)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    ProjectStatusTag(status: project.status)
                }
                if !project.summary.isEmpty {
                    Text(project.summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(Color.accentColor, lineWidth: 2)
                    .padding(-4)
            }
        }
        .accessibilityElement(children: .combine)
        // Dropping onto a row adds to that project without selecting it.
        // References dragged from the grid move here (copy with Option).
        .onDrop(of: CaptureDrop.types + [.benchBookReferences], isTargeted: $isDropTargeted) { providers in
            let type = UTType.benchBookReferences.identifier
            if let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(type) }) {
                // Read Option now; the data arrives after the drop.
                let mode: ReferenceTransfer.Mode = NSEvent.modifierFlags.contains(.option) ? .copy : .move
                Task { await transferDraggedReferences(from: provider, mode: mode) }
            } else {
                captureCoordinator?.capture(CaptureDrop.providers(fallback: providers), into: project)
            }
            return true
        }
    }

    /// Moves or copies References dragged from BenchBook's own grid. The
    /// data is loaded asynchronously: the grid's drag supplies it lazily.
    private func transferDraggedReferences(from provider: NSItemProvider, mode: ReferenceTransfer.Mode) async {
        let data: Data? = await withCheckedContinuation { continuation in
            _ = provider.loadDataRepresentation(forTypeIdentifier: UTType.benchBookReferences.identifier) { data, _ in
                continuation.resume(returning: data)
            }
        }
        guard let data, let item = try? JSONDecoder().decode(ReferencesDragItem.self, from: data) else {
            Logger.capture.error("Couldn't read the dragged references")
            return
        }
        let ids = item.referenceIDs
        guard let references = try? modelContext.fetch(FetchDescriptor<Reference>(predicate: #Predicate { ids.contains($0.id) })),
              !references.isEmpty
        else { return }
        window?.transfer(references, to: project, mode: mode, with: ReferenceTransfer(context: modelContext, library: assetLibrary))
    }
}

/// The project photo, small and square, at the start of a project's row in
/// the sidebar; without one, the start of the project's name.
private struct ProjectRowPhoto: View {
    let photo: ProjectPhoto?
    let name: String

    @Environment(\.thumbnailStore) private var thumbnailStore
    @State private var thumbnail: NSImage?

    var body: some View {
        ZStack {
            Rectangle().fill(.quaternary)
            if let thumbnail {
                Image(nsImage: thumbnail)
                    .resizable()
                    .scaledToFill()
            } else {
                Text(ProjectMonogram.text(for: name))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 40, height: 40)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .accessibilityHidden(true)
        .task(id: photo?.asset?.id) {
            guard let thumbnailStore, let asset = photo?.asset else {
                thumbnail = nil
                return
            }
            thumbnail = await thumbnailStore.thumbnail(for: asset)
        }
    }
}

/// A project's status as a small tinted tag, such as "In Progress".
private struct ProjectStatusTag: View {
    let status: ProjectStatus

    /// Increased in a selected row of the focused sidebar, where the row is
    /// filled with the accent colour.
    @Environment(\.backgroundProminence) private var prominence

    var body: some View {
        let color = prominence == .increased ? Color.white : status.tagColor
        Text(status.displayName)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(prominence == .increased ? 0.22 : 0.14), in: .rect(cornerRadius: 4))
    }
}

extension ProjectStatus {
    /// The colour of the status's tag in the sidebar, readable on its own
    /// tint in light and dark mode.
    var tagColor: Color {
        switch self {
        case .researching: Self.color(light: 0x4D6075, dark: 0xA9BBCF)
        case .inProgress: Self.color(light: 0x8A5A22, dark: 0xE2B47E)
        case .paused: Self.color(light: 0x6E6E73, dark: 0xAEAEB2)
        case .completed: Self.color(light: 0x33703F, dark: 0x8BCB98)
        }
    }

    private static func color(light: UInt32, dark: UInt32) -> Color {
        func nsColor(_ hex: UInt32) -> NSColor {
            NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        return Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? nsColor(dark) : nsColor(light)
        })
    }
}

/// The short text shown in place of a project's photo: "AH" for AH-64E,
/// "F18" for F-18E Super Hornet, "SM" for Spitfire Mk IX, "BI" for Bismarck.
enum ProjectMonogram {
    static func text(for name: String) -> String {
        let words = name.split(whereSeparator: \.isWhitespace)
        guard let first = words.first else { return "" }
        let characters = first.filter { $0.isLetter || $0.isNumber }
        let letters = characters.prefix(while: \.isLetter)
        if letters.count == 1 {
            // A letter and its number, as in F-18 or P-51.
            let digits = characters.dropFirst().prefix(while: \.isNumber).prefix(2)
            return (String(letters) + digits).uppercased()
        }
        if letters.count == characters.count, words.count > 1,
           let next = words[1].first(where: { $0.isLetter || $0.isNumber }) {
            // A plain word, then another: their first letters.
            return (String(letters.prefix(1)) + String(next)).uppercased()
        }
        return String((letters.isEmpty ? Substring(characters) : letters).prefix(2)).uppercased()
    }
}

#Preview("Project rows") {
    @Previewable @State var selection: String? = "F-18E Super Hornet"
    let container = try! ModelContainer(for: Project.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    let projects: [Project] = [
        ("AH-64E", ProjectStatus.researching),
        ("F-16N", .completed),
        ("F-18E Super Hornet", .inProgress),
        ("Spitfire Mk IX", .paused),
    ].map { name, status in
        let project = Project(name: name)
        project.statusRaw = status.rawValue
        container.mainContext.insert(project)
        return project
    }
    List(selection: $selection) {
        Section("Projects") {
            ForEach(projects) { project in
                ProjectRow(project: project).tag(project.name)
            }
        }
    }
    .listStyle(.sidebar)
    .frame(width: 260, height: 300)
    .modelContainer(container)
}
