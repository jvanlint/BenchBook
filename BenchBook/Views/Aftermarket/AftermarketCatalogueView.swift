import BenchBookCore
import BenchBookModel
import BenchBookServices
import BenchBookUI
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// The library-wide Aftermarket catalogue (#119): one row per physical part,
/// in a sortable table with filters, like Kits.
struct AftermarketCatalogueView: View {
    /// A part to scroll to and select, e.g. from search. Cleared once shown.
    @Binding var revealID: UUID?
    @Environment(MainWindowModel.self) private var window: MainWindowModel?

    @Query private var items: [AftermarketItem]
    @Query(sort: [SortDescriptor(\Project.name, comparator: .localizedStandard)]) private var projects: [Project]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.assetLibrary) private var assetLibrary
    @Environment(\.openURL) private var openURL

    @State private var selection = Set<UUID>()
    @State private var sortOrder = [
        KeyPathComparator(\AftermarketItem.manufacturer, comparator: .localizedStandard),
        KeyPathComparator(\AftermarketItem.productName, comparator: .localizedStandard),
        KeyPathComparator(\AftermarketItem.numberSortKey, comparator: .localizedStandard),
    ]
    @SceneStorage("aftermarket.columns") private var columnCustomization: TableColumnCustomization<AftermarketItem>
    @State private var filter = AftermarketFilter()
    @State private var editorRequest: AftermarketEditorView.Request?
    @State private var pendingDeletion: [AftermarketItem] = []
    @State private var isImporting = false
    @State private var isChoosingExport = false
    @State private var exportDocument: TextFileDocument?
    /// Set by the export sheet; the Save dialog opens once the sheet closes.
    @State private var pendingExport: TextFileDocument?
    @State private var alert: AlertMessage?

    private var service: AftermarketService { AftermarketService(context: modelContext, library: assetLibrary) }

    /// Copies of a part stay together, in the order they were added.
    private var visibleItems: [AftermarketItem] {
        items.filter(filter.includes).sorted { lhs, rhs in
            for comparator in sortOrder {
                switch comparator.compare(lhs, rhs) {
                case .orderedAscending: return true
                case .orderedDescending: return false
                case .orderedSame: continue
                }
            }
            return lhs.createdAt < rhs.createdAt
        }
    }

    private var brandOptions: [PaintFilterOption] {
        PaintFilterOption.options(for: items.map(\.manufacturer).filter { !$0.isEmpty })
    }

    /// Scales of the chosen brand, or of every brand.
    private var scaleOptions: [PaintFilterOption] {
        let brandFilter = AftermarketFilter(brand: filter.brand)
        return PaintFilterOption.options(for: items.filter(brandFilter.includes).compactMap(\.scale))
    }

    private var selectedItems: [AftermarketItem] {
        visibleItems.filter { selection.contains($0.id) }
    }

    var body: some View {
        let visible = visibleItems
        let brands = brandOptions
        let scales = scaleOptions
        content(visible)
            .navigationTitle("Aftermarket")
            .navigationSubtitle(subtitle(visibleCount: visible.count))
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    if !items.isEmpty {
                        CountedFilterMenu(title: "Brand", allTitle: "All Brands", options: brands, selection: $filter.brand)
                            .help("Show one brand's parts")
                        typeMenu
                        CountedFilterMenu(title: "Scale", allTitle: "All Scales", options: scales, selection: $filter.scale)
                            .disabled(scales.isEmpty)
                            .help("Show parts in one scale")
                        statusMenu
                        ownershipMenu
                    }

                    Button("Import CSV…", systemImage: "square.and.arrow.down") { isImporting = true }
                        .help("Import parts from a Scalemates stash export or a BenchBook aftermarket file. Kits in the file go to Kits.")

                    Button("Export CSV…", systemImage: "square.and.arrow.up") { isChoosingExport = true }
                        .disabled(items.isEmpty)
                        .help("Save the catalogue as a CSV file that BenchBook can import")

                    Button("Add Part", systemImage: "plus") { editorRequest = .new }
                        .help("Add an aftermarket part to the catalogue")
                }
            }
            .sheet(isPresented: $isChoosingExport, onDismiss: {
                exportDocument = pendingExport
                pendingExport = nil
            }) {
                NavigationStack {
                    ExportOptionsSheet(String(localized: "Export Aftermarket"), options: KitCSVExporter.Options()) { options in
                        Toggle("Include notes", isOn: options.includesNotes)
                    } footer: {
                        Text("\(items.count) parts will be saved, one row per part, with details, type, status, rating, prices and links, in a CSV file BenchBook can import. Pictures aren't included; a backup has them.")
                    } onExport: { options in
                        pendingExport = TextFileDocument(
                            text: AftermarketCSVExporter.csv(AftermarketCSVExporter.rows(for: items), options: options)
                        )
                    }
                }
            }
            // On its own view: two file dialogs on one view can conflict.
            .background {
                Color.clear.fileExporter(
                    isPresented: $exportDocument.isPresent(),
                    document: exportDocument,
                    contentType: .commaSeparatedText,
                    defaultFilename: AftermarketCSVExporter.filename()
                ) { result in
                    if case .failure(let error) = result {
                        alert = AlertMessage(title: String(localized: "Couldn't Export Aftermarket"), message: error.localizedDescription)
                    }
                }
            }
            .fileImporter(isPresented: $isImporting, allowedContentTypes: [.commaSeparatedText, .plainText]) { result in
                if case .success(let url) = result { alert = CatalogueImport(context: modelContext).kitsReport(from: url) }
            }
            .sheet(item: $editorRequest) { request in
                NavigationStack {
                    AftermarketEditorView(request: request) { item in revealID = item.id }
                }
            }
            .confirmationDialog(
                pendingDeletion.count == 1
                    ? "Delete “\(pendingDeletion.first?.displayName ?? "")”?"
                    : "Delete \(pendingDeletion.count) Parts?",
                isPresented: $pendingDeletion.isNotEmpty()
            ) {
                Button("Delete", role: .destructive) { delete(pendingDeletion) }
            } message: {
                Text("They're removed from the catalogue and any project using them, with their pictures. This can't be undone.")
            }
            .onChange(of: brands.map(\.key) + ["|"] + scales.map(\.key)) { clearMissingFilters() }
            .messageAlert($alert)
    }

    @ViewBuilder
    private func content(_ visible: [AftermarketItem]) -> some View {
        if items.isEmpty {
            ContentUnavailableView {
                Label("No Aftermarket Parts", systemImage: "puzzlepiece")
            } description: {
                Text("Add the decals, resin, photo-etch and other parts in your stash, and the ones you want, or import a Scalemates stash export. Each set is its own entry, with its own status.")
            } actions: {
                Button("Add Part") { editorRequest = .new }
                    .buttonStyle(.borderedProminent)
                Button("Import CSV…") { isImporting = true }
            }
        } else if visible.isEmpty {
            ContentUnavailableView {
                Label("No Matching Parts", systemImage: "line.3.horizontal.decrease.circle")
            } description: {
                Text("No parts match the chosen brand, type, scale, status and ownership.")
            } actions: {
                Button("Show All Parts") { filter = AftermarketFilter() }
            }
        } else {
            table(visible)
        }
    }

    private func table(_ visible: [AftermarketItem]) -> some View {
        ScrollViewReader { proxy in
        Table(visible, selection: $selection, sortOrder: $sortOrder, columnCustomization: $columnCustomization) {
            identityColumns
            partColumns
            stateColumns
            priceColumns
        }
        .contextMenu(forSelectionType: UUID.self) { ids in
            menu(for: items.filter { ids.contains($0.id) })
        } primaryAction: { ids in
            if let item = items.first(where: { ids.contains($0.id) }) {
                editorRequest = .edit(item)
            }
        }
        .onDeleteCommand {
            if !selectedItems.isEmpty { pendingDeletion = selectedItems }
        }
        .onChange(of: revealID, initial: true) { _, id in
            guard let id, let item = items.first(where: { $0.id == id }) else { return }
            if !filter.includes(item) { filter = AftermarketFilter() }
            selection = [id]
            proxy.scrollTo(id, anchor: .center)
            revealID = nil
        }
        }
    }

    /// Picture, brand, name, scale and number. A table builder takes ten
    /// columns at most, so they're in groups.
    @TableColumnBuilder<AftermarketItem, KeyPathComparator<AftermarketItem>>
    private var identityColumns: some TableColumnContent<AftermarketItem, KeyPathComparator<AftermarketItem>> {
        TableColumn("Picture") { item in
            AftermarketThumbnail(item: item, size: 28)
        }
        .width(40)
        .customizationID("picture")
        TableColumn("Brand", value: \.manufacturer, comparator: .localizedStandard)
            .width(min: 80, ideal: 110)
            .customizationID("brand")
        TableColumn("Name", value: \.productName, comparator: .localizedStandard)
            .width(min: 120, ideal: 200)
            .customizationID("name")
            .disabledCustomizationBehavior(.visibility)
        TableColumn("Scale", value: \.scaleSortKey, comparator: .localizedStandard) { item in
            Text(item.scale ?? "")
        }
        .width(min: 44, ideal: 56)
        .customizationID("scale")
        TableColumn("Number", value: \.numberSortKey, comparator: .localizedStandard) { item in
            Text(item.productNumber ?? "")
        }
        .width(min: 60, ideal: 80)
        .customizationID("number")
    }

    /// Type, material and what it fits.
    @TableColumnBuilder<AftermarketItem, KeyPathComparator<AftermarketItem>>
    private var partColumns: some TableColumnContent<AftermarketItem, KeyPathComparator<AftermarketItem>> {
        TableColumn("Type", value: \.typeName, comparator: .localizedStandard)
            .width(min: 70, ideal: 110)
            .customizationID("type")
        TableColumn("Material", value: \.materialName, comparator: .localizedStandard)
            .width(min: 60, ideal: 90)
            .customizationID("material")
        TableColumn("Fits", value: \.fitsSortKey, comparator: .localizedStandard) { item in
            Text(item.fits ?? "")
        }
        .width(min: 80, ideal: 140)
        .customizationID("fits")
    }

    /// Status, rating and project.
    @TableColumnBuilder<AftermarketItem, KeyPathComparator<AftermarketItem>>
    private var stateColumns: some TableColumnContent<AftermarketItem, KeyPathComparator<AftermarketItem>> {
        TableColumn("Status", value: \.statusSortKey) { item in
            if item.isOwned {
                Text(item.status.displayName)
                    .help(item.status.longName)
            } else {
                Text("Not Owned")
                    .foregroundStyle(.secondary)
            }
        }
        .width(min: 60, ideal: 80)
        .customizationID("status")
        TableColumn("Rating", value: \.ratingSortKey) { item in
            StarRatingLabel(stars: item.stars)
        }
        .width(min: 70, ideal: 80)
        .customizationID("rating")
        TableColumn("Project", value: \.projectSortKey, comparator: .localizedStandard) { item in
            if let project = item.project {
                Text(project.name)
                    .help(item.isNeeded ? String(localized: "Needed for \(project.name)") : project.name)
            }
        }
        .width(min: 80, ideal: 140)
        .customizationID("project")
    }

    /// Price paid, sale details, notes and the product page.
    @TableColumnBuilder<AftermarketItem, KeyPathComparator<AftermarketItem>>
    private var priceColumns: some TableColumnContent<AftermarketItem, KeyPathComparator<AftermarketItem>> {
        TableColumn("Price Paid", value: \.pricePaidSortKey) { item in
            price(item.pricePaid)
        }
        .width(min: 60, ideal: 80)
        .alignment(.trailing)
        .customizationID("pricePaid")
        TableColumn("For Sale", value: \.forSaleSortKey) { item in
            Toggle("For Sale", isOn: Binding(
                get: { item.isForSale },
                set: { forSale in perform { try service.setForSale(forSale, for: [item]) } }
            ))
            .toggleStyle(.checkbox)
            .labelsHidden()
            .accessibilityLabel("For Sale: \(item.displayName)")
        }
        .width(56)
        .alignment(.center)
        .customizationID("forSale")
        TableColumn("Sale Price", value: \.salePriceSortKey) { item in
            price(item.salePrice)
                .foregroundStyle(item.isForSale ? .primary : .secondary)
        }
        .width(min: 60, ideal: 80)
        .alignment(.trailing)
        .customizationID("salePrice")
        TableColumn("Notes") { item in
            NotesCell(notes: item.notes)
        }
        .width(min: 80, ideal: 180)
        .customizationID("notes")
        TableColumn("Link") { item in
            if let url = item.productURL {
                Button {
                    openURL(url)
                } label: {
                    Image(systemName: "arrow.up.right.square")
                }
                .buttonStyle(.borderless)
                .help("Open \(url.host() ?? url.absoluteString)")
                .accessibilityLabel("Open Product Page: \(item.displayName)")
            }
        }
        .width(36)
        .alignment(.center)
        .customizationID("link")
    }

    @ViewBuilder
    private func price(_ amount: Decimal?) -> some View {
        if let amount {
            Text(KitPrice.display(amount))
                .monospacedDigit()
        }
    }

    @ViewBuilder
    private func menu(for chosen: [AftermarketItem]) -> some View {
        if chosen.count == 1, let item = chosen.first {
            Button("Edit Part…") { editorRequest = .edit(item) }
            Button("Add Another Copy") {
                perform { revealID = try service.addCopy(of: item).id }
            }
            if let url = item.productURL {
                Link("Open Product Page", destination: url)
            }
            if let project = item.project {
                Button("Show Project") { window?.show(.project(project.id)) }
            }
            Divider()
        }
        if !chosen.isEmpty {
            Menu("Status") {
                ForEach(KitStatus.allCases) { status in
                    Button(status.displayName) {
                        perform { try service.setStatus(status, for: chosen) }
                    }
                }
            }
            .disabled(!chosen.contains(where: \.isOwned))
            if chosen.contains(where: { !$0.isOwned }) {
                Button("Mark as Owned") { perform { try service.setOwned(true, for: chosen) } }
            }
            if chosen.contains(where: \.isOwned) {
                Button("Mark as Not Owned") { perform { try service.setOwned(false, for: chosen) } }
            }
            if chosen.contains(where: { !$0.isForSale }) {
                Button("Mark as For Sale") { perform { try service.setForSale(true, for: chosen) } }
            }
            if chosen.contains(where: \.isForSale) {
                Button("Mark as Not For Sale") { perform { try service.setForSale(false, for: chosen) } }
            }
            Divider()
            Menu("Move to Project") {
                ForEach(projects) { project in
                    Button(project.name) {
                        perform { try service.add(chosen, to: project) }
                    }
                    .disabled(chosen.allSatisfy { $0.project?.persistentModelID == project.persistentModelID })
                }
            }
            .disabled(projects.isEmpty)
            let allocated = chosen.filter { $0.project != nil }
            if !allocated.isEmpty {
                Button(allocated.count == 1 ? "Remove from Project" : "Remove \(allocated.count) Parts from Projects") {
                    perform {
                        for item in allocated {
                            if let project = item.project { try service.remove([item], from: project) }
                        }
                    }
                }
            }
            Divider()
            Button(chosen.count == 1 ? "Delete Part…" : "Delete \(chosen.count) Parts…", role: .destructive) {
                pendingDeletion = chosen
            }
        }
    }

    /// e.g. "40 parts · 4 not owned", or "12 of 40 parts · 4 not owned".
    private func subtitle(visibleCount: Int) -> String {
        let notOwned = items.count { !$0.isOwned }
        switch (filter.isActive, notOwned) {
        case (false, 0): return String(localized: "\(items.count) parts")
        case (false, _): return String(localized: "\(items.count) parts · \(notOwned) not owned")
        case (true, 0): return String(localized: "\(visibleCount) of \(items.count) parts")
        case (true, _): return String(localized: "\(visibleCount) of \(items.count) parts · \(notOwned) not owned")
        }
    }

    // MARK: Filters

    private var typeMenu: some View {
        Menu {
            Picker("Type", selection: $filter.type) {
                Text("All Types").tag(AftermarketType?.none)
                Divider()
                ForEach(AftermarketType.allCases) { type in
                    let count = items.count { ($0.type ?? .other) == type }
                    if count > 0 {
                        Text("\(type.displayName) (\(count))").tag(Optional(type))
                    }
                }
            }
            .pickerStyle(.inline)
        } label: {
            Text(filter.type?.displayName ?? String(localized: "All Types"))
        }
        .accessibilityLabel("Type")
        .help("Show parts of one type")
    }

    /// Only owned parts have a status, so the counts are of owned parts.
    private var statusMenu: some View {
        Menu {
            Picker("Status", selection: $filter.status) {
                Text("Any Status").tag(KitStatus?.none)
                Divider()
                ForEach(KitStatus.allCases) { status in
                    let count = items.count { $0.isOwned && $0.status == status }
                    Text("\(status.displayName) (\(count))").tag(Optional(status))
                }
            }
            .pickerStyle(.inline)
        } label: {
            Text(filter.status?.displayName ?? String(localized: "Any Status"))
        }
        .accessibilityLabel("Status")
        .help("Show owned parts with one status")
    }

    private var ownershipMenu: some View {
        Menu {
            Picker("Show", selection: $filter.ownership) {
                ForEach(AftermarketFilter.Ownership.allCases) { ownership in
                    Text(ownership.displayName).tag(ownership)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Text(filter.ownership.displayName)
        }
        .accessibilityLabel("Show")
        .help("Show all parts, owned parts, parts you don't own yet, parts for sale, parts not in a project, or parts needed for a build")
    }

    /// Drops a brand, scale or type no part has any more.
    private func clearMissingFilters() {
        if let brand = filter.brand, !brandOptions.contains(where: { $0.key == brand }) { filter.brand = nil }
        if let scale = filter.scale, !scaleOptions.contains(where: { $0.key == scale }) { filter.scale = nil }
        if let type = filter.type, !items.contains(where: { ($0.type ?? .other) == type }) { filter.type = nil }
    }

    // MARK: Actions

    private func delete(_ chosen: [AftermarketItem]) {
        perform { try service.delete(chosen) }
        selection.subtract(chosen.map(\.id))
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
        } catch {
            alert = AlertMessage(title: String(localized: "Something Went Wrong"), message: error.localizedDescription)
        }
    }
}
