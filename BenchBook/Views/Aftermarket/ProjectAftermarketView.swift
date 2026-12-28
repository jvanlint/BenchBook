import BenchBookCore
import BenchBookModel
import BenchBookServices
import BenchBookUI
import SwiftData
import SwiftUI

/// A Project's Aftermarket section: the parts from the Aftermarket catalogue
/// this build uses (#119). Removing a part from the project never deletes it.
struct ProjectAftermarketView: View {
    let project: Project
    @Environment(MainWindowModel.self) private var window: MainWindowModel?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.assetLibrary) private var assetLibrary
    @Environment(\.openURL) private var openURL

    @State private var selection = Set<UUID>()
    @State private var sortOrder: [KeyPathComparator<AftermarketItem>] = []
    @State private var editor: AftermarketEditorView.Request?
    @State private var isPicking = false
    @State private var errorMessage: String?

    private var service: AftermarketService {
        AftermarketService(context: modelContext, library: assetLibrary)
    }

    private var rows: [AftermarketItem] {
        // Ties keep the default order: name, then the order they were added.
        sortOrder.isEmpty ? project.sortedAftermarketItems : project.sortedAftermarketItems.sorted(using: sortOrder)
    }

    var body: some View {
        Group {
            if project.aftermarketItems.isEmpty {
                ContentUnavailableView {
                    Label("No Aftermarket Parts", systemImage: "puzzlepiece")
                } description: {
                    Text("Choose the decals, resin, photo-etch and other parts for this build from your Aftermarket catalogue, or add a new one.")
                } actions: {
                    Button("Add from Aftermarket…") { isPicking = true }
                    Button("New Part…") { editor = .new }
                }
            } else {
                VStack(spacing: 0) {
                    header
                    Divider()
                    table
                }
            }
        }
        // Full height, so the bar sits at the bottom even under an empty state.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WorkspaceStatusBar(project: project, parts: statusParts)
        }
        .sheet(item: $editor) { request in
            NavigationStack {
                AftermarketEditorView(request: request, project: project) { item in selection = [item.id] }
            }
        }
        .sheet(isPresented: $isPicking) {
            AftermarketPickerView(project: project) { items in
                try service.add(items, to: project)
                selection = Set(items.map(\.id))
            }
        }
        .errorAlert(message: $errorMessage)
    }

    // MARK: Header

    /// "3 parts · 1 not owned · 2 selected"
    private var statusParts: [String] {
        let notOwned = project.aftermarketItems.count { !$0.isOwned }
        return [String(localized: "\(project.aftermarketItems.count) parts")]
            + (notOwned > 0 ? [String(localized: "\(notOwned) not owned")] : [])
            + selectedPart(selection.count)
    }

    private var header: some View {
        // The counts are in the status bar.
        HStack(spacing: 6) {
            Spacer()
            Button("Add from Aftermarket…", systemImage: "plus") { isPicking = true }
                .help("Choose parts for this build from your Aftermarket catalogue")
            Button("New Part…", systemImage: "puzzlepiece") { editor = .new }
                .help("Add a part to your catalogue and to this build")
        }
        .font(.callout)
        .controlSize(.small)
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
    }

    // MARK: Table

    private var table: some View {
        Table(rows, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("Picture") { item in
                AftermarketThumbnail(item: item)
            }
            .width(48)
            TableColumn("Part", value: \.productName, comparator: .localizedStandard) { item in
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.productName)
                    if !item.secondaryLine.isEmpty {
                        Text(item.secondaryLine)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .help(item.notes ?? "")
            }
            .width(min: 160, ideal: 240)
            TableColumn("Type", value: \.typeName, comparator: .localizedStandard) { item in
                Text(item.typeName)
            }
            .width(min: 70, ideal: 110)
            TableColumn("Material", value: \.materialName, comparator: .localizedStandard) { item in
                Text(item.materialName)
            }
            .width(min: 60, ideal: 90)
            TableColumn("Scale", value: \.scaleSortKey, comparator: .localizedStandard) { item in
                Text(item.scale ?? "")
            }
            .width(min: 44, ideal: 56)
            TableColumn("Fits", value: \.fitsSortKey, comparator: .localizedStandard) { item in
                Text(item.fits ?? "")
                    .foregroundStyle(.secondary)
            }
            .width(min: 80, ideal: 130)
            TableColumn("Status", value: \.statusSortKey) { item in
                if item.isOwned {
                    statusPicker(for: item)
                } else {
                    Text("Not Owned")
                        .foregroundStyle(.secondary)
                }
            }
            .width(min: 90, ideal: 110)
            TableColumn("Link") { item in
                if let url = item.productURL {
                    Button {
                        openURL(url)
                    } label: {
                        Image(systemName: "arrow.up.right.square")
                    }
                    .buttonStyle(.borderless)
                    .help("Open \(url.host() ?? url.absoluteString)")
                    .accessibilityLabel("Open Product Page")
                }
            }
            .width(36)
        }
        .contextMenu(forSelectionType: UUID.self) { ids in
            menu(for: rows.filter { ids.contains($0.id) })
        } primaryAction: { ids in
            if let item = rows.first(where: { ids.contains($0.id) }) { editor = .edit(item) }
        }
        // Delete only takes parts out of the project, so it doesn't ask.
        .onDeleteCommand {
            let chosen = rows.filter { selection.contains($0.id) }
            if !chosen.isEmpty { remove(chosen) }
        }
    }

    private func statusPicker(for item: AftermarketItem) -> some View {
        Picker("Status", selection: Binding(
            get: { item.status },
            set: { status in perform { try service.setStatus(status, for: [item]) } }
        )) {
            ForEach(KitStatus.allCases) { status in
                Text(status.displayName).tag(status)
                    .help(status.longName)
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .buttonStyle(.borderless)
        .accessibilityLabel("Status of \(item.productName)")
    }

    @ViewBuilder
    private func menu(for chosen: [AftermarketItem]) -> some View {
        if chosen.count == 1, let item = chosen.first {
            Button("Edit Part…") { editor = .edit(item) }
            Button("Show in Aftermarket") { window?.show(.aftermarketItem(item.id)) }
            if let url = item.productURL {
                Button("Open Product Page") { openURL(url) }
            }
            Divider()
        }
        let owned = chosen.filter(\.isOwned)
        if !owned.isEmpty {
            Picker("Status", selection: Binding(
                get: { Set(owned.map(\.statusRaw)).count == 1 ? owned[0].status : nil },
                set: { status in
                    if let status { perform { try service.setStatus(status, for: owned) } }
                }
            )) {
                ForEach(KitStatus.allCases) { status in
                    Text(status.displayName).tag(Optional(status))
                }
            }
        }
        if chosen.contains(where: { !$0.isOwned }) {
            Button("Mark as Owned") { perform { try service.setOwned(true, for: chosen) } }
        }
        if !chosen.isEmpty {
            Divider()
            Button(chosen.count == 1 ? "Remove from Project" : "Remove \(chosen.count) Parts from Project") {
                remove(chosen)
            }
        }
    }

    private func remove(_ items: [AftermarketItem]) {
        selection.subtract(items.map(\.id))
        perform { try service.remove(items, from: project) }
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// Sheet for choosing catalogue parts for a project. Only parts that aren't
/// in a project are listed, as each part is one physical thing. Parts in the
/// project's scale come first.
struct AftermarketPickerView: View {
    let project: Project
    /// Called with the chosen parts. An error is shown and the sheet stays open.
    let onChoose: ([AftermarketItem]) throws -> Void

    @Query(filter: #Predicate<AftermarketItem> { $0.project == nil }, sort: \AftermarketItem.createdAt)
    private var unallocatedItems: [AftermarketItem]

    @Environment(\.dismiss) private var dismiss

    @State private var chosen = Set<UUID>()
    @State private var searchText = ""
    @State private var isCreating = false
    @State private var errorMessage: String?

    /// The scales of the project's kits, e.g. ["1:48"].
    private var projectScales: Set<String> {
        Set(project.kits.compactMap { $0.scale.map { KitIdentity.scaleKey($0) } })
    }

    /// In the project's scale first, then by brand and name.
    private var unallocated: [AftermarketItem] {
        let scales = projectScales
        return unallocatedItems.sorted { lhs, rhs in
            let lhsFits = lhs.scale.map { scales.contains(KitIdentity.scaleKey($0)) } ?? false
            let rhsFits = rhs.scale.map { scales.contains(KitIdentity.scaleKey($0)) } ?? false
            if lhsFits != rhsFits { return lhsFits }
            for (a, b) in [(lhs.manufacturer, rhs.manufacturer), (lhs.productName, rhs.productName)] {
                let result = a.localizedStandardCompare(b)
                if result != .orderedSame { return result == .orderedAscending }
            }
            return false
        }
    }

    private var candidates: [AftermarketItem] {
        let words = searchText.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return unallocated }
        return unallocated.filter { item in
            let text = [item.manufacturer, item.productName, item.typeName, item.scale ?? "", item.fits ?? "",
                        item.productNumber ?? ""].joined(separator: " ")
            return words.allSatisfy { text.localizedStandardContains($0) }
        }
    }

    private var addTitle: String {
        chosen.count > 1 ? String(localized: "Add \(chosen.count) Parts") : String(localized: "Add Part")
    }

    var body: some View {
        VStack(spacing: 0) {
            Text("Add Parts to \(project.name)")
                .font(.headline)
                .padding(.top, 16)
            TextField("Search", text: $searchText, prompt: Text("Search brand, name, type, scale or fits"))
                .textFieldStyle(.roundedBorder)
                .padding(12)

            if candidates.isEmpty {
                ContentUnavailableView {
                    Label(unallocated.isEmpty ? "No Parts to Add" : "No Matching Parts", systemImage: "puzzlepiece")
                } description: {
                    Text(unallocated.isEmpty
                         ? "Every part in your catalogue is already in a project. Add a new one here, or import your stash from Aftermarket in the sidebar."
                         : "No part that isn't already in a project matches “\(searchText)”.")
                } actions: {
                    Button("New Part…") { isCreating = true }
                }
                .frame(maxHeight: .infinity)
            } else {
                List(candidates) { item in
                    Toggle(isOn: Binding(
                        get: { chosen.contains(item.id) },
                        set: { on in if on { chosen.insert(item.id) } else { chosen.remove(item.id) } }
                    )) {
                        HStack(spacing: 8) {
                            AftermarketThumbnail(item: item, size: 28)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.productName)
                                Text([item.manufacturer, item.typeName, item.scale ?? "", item.fits ?? ""]
                                    .filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(item.isOwned ? item.status.displayName : String(localized: "Not Owned"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.checkbox)
                }
            }

            Divider()
            HStack {
                Button("New Part…") { isCreating = true }
                    .help("Add a part to your catalogue. It's ticked here, ready to add.")
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(addTitle, action: add)
                    .keyboardShortcut(.defaultAction)
                    .disabled(chosen.isEmpty)
            }
            .padding(12)
        }
        .frame(width: 480, height: 540)
        .sheet(isPresented: $isCreating) {
            NavigationStack {
                AftermarketEditorView(request: .new) { item in chosen.insert(item.id) }
            }
        }
        .errorAlert("Couldn't Add Parts", message: $errorMessage)
    }

    private func add() {
        let items = unallocated.filter { chosen.contains($0.id) }
        do {
            try onChoose(items)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
