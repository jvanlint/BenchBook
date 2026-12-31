import BenchBookModel
import BenchBookServices
import BenchBookUI
import SwiftData
import SwiftUI

/// Everything on the shelf: kits, paints and aftermarket parts, with the
/// shopping list of what projects still need.
struct StashView: View {
    enum Shelf: String, CaseIterable, Identifiable {
        case kits, paints, aftermarket
        var id: String { rawValue }
        var title: LocalizedStringKey {
            switch self {
            case .kits: "Kits"
            case .paints: "Paints"
            case .aftermarket: "Aftermarket"
            }
        }
    }

    @AppStorage("stash.shelf") private var shelf = Shelf.kits
    @State private var kitFilter = KitFilter()
    @State private var paintFilter = PaintFilter()
    @State private var partFilter = AftermarketFilter()
    @State private var searchText = ""
    @State private var showingFilters = false

    /// The sheet's filters, not the Show chips, which are always in view.
    private var hasSheetFilters: Bool {
        switch shelf {
        case .kits: kitFilter.hasSheetFilters
        case .paints: paintFilter.isActive
        case .aftermarket: partFilter.hasSheetFilters
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Shelf", selection: $shelf) {
                        ForEach(Shelf.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                    NavigationLink {
                        ShoppingListView()
                    } label: {
                        Label("Shopping List", systemImage: "cart")
                    }
                }
                switch shelf {
                case .kits: KitShelf(searchText: searchText, filter: $kitFilter)
                case .paints: PaintShelf(searchText: searchText, filter: $paintFilter)
                case .aftermarket: PartShelf(searchText: searchText, filter: $partFilter)
                }
            }
            .navigationTitle("Stash")
            .searchable(text: $searchText, prompt: "Search \(Text(shelf.title))")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Filter", systemImage: hasSheetFilters ? "line.3.horizontal.decrease.circle.fill"
                                                                  : "line.3.horizontal.decrease.circle") {
                        showingFilters = true
                    }
                    // A sheet on iPhone, a popover on iPad.
                    .popover(isPresented: $showingFilters) {
                        switch shelf {
                        case .kits: KitFilterSheet(filter: $kitFilter)
                        case .paints: PaintFilterSheet(filter: $paintFilter)
                        case .aftermarket: PartFilterSheet(filter: $partFilter)
                        }
                    }
                }
            }
        }
    }
}

/// True when every word the user typed is in one of `fields`.
private func matches(_ searchText: String, _ fields: [String?]) -> Bool {
    let words = searchText.split(whereSeparator: \.isWhitespace)
    guard !words.isEmpty else { return true }
    let text = fields.compactMap { $0 }.joined(separator: " ")
    return words.allSatisfy { text.localizedStandardContains($0) }
}

private struct KitShelf: View {
    let searchText: String
    @Binding var filter: KitFilter

    @Query(sort: [SortDescriptor(\Kit.brand), SortDescriptor(\Kit.name)]) private var kits: [Kit]

    var body: some View {
        let shown = kits.filter { kit in
            filter.includes(kit)
                && matches(searchText, [kit.brand, kit.name, kit.scale, kit.number, kit.notes, kit.project?.name])
        }
        Section {
            StashFilterBar(chips: KitFilter.chipOrder.map { ownership in
                               FilterChoice(value: ownership,
                                            name: ownership == .all ? String(localized: "All") : ownership.displayName,
                                            count: kits.count(where: KitFilter(ownership: ownership).includes))
                           },
                           show: $filter.ownership, pills: pills)
        }
        Section(shown.count == kits.count ? "\(kits.count) Kits" : "\(shown.count) of \(kits.count) Kits") {
            ForEach(shown) { kit in
                NavigationLink {
                    KitDetailView(kit: kit)
                } label: {
                    KitRow(kit: kit)
                }
            }
        }
    }

    private var pills: [FilterPill] {
        var pills: [FilterPill] = []
        if let brand = filter.brand {
            pills.append(FilterPill(id: "brand", title: filterName(forKey: brand, in: kits.map(\.brand))) { filter.brand = nil })
        }
        if let scale = filter.scale {
            pills.append(FilterPill(id: "scale", title: filterName(forKey: scale, in: kits.compactMap(\.scale))) {
                filter.scale = nil
            })
        }
        if let status = filter.status {
            pills.append(FilterPill(id: "status", title: status.displayName) { filter.status = nil })
        }
        return pills
    }
}

private struct PartShelf: View {
    let searchText: String
    @Binding var filter: AftermarketFilter

    @Query(sort: [SortDescriptor(\AftermarketItem.manufacturer), SortDescriptor(\AftermarketItem.productName)])
    private var parts: [AftermarketItem]

    var body: some View {
        let shown = parts.filter { item in
            filter.includes(item)
                && matches(searchText, [item.manufacturer, item.productName, item.productNumber, item.typeName, item.fits,
                                        item.notes, item.project?.name])
        }
        Section {
            StashFilterBar(chips: AftermarketFilter.chipOrder.map { ownership in
                               FilterChoice(value: ownership,
                                            name: ownership == .all ? String(localized: "All") : ownership.displayName,
                                            count: parts.count(where: AftermarketFilter(ownership: ownership).includes))
                           },
                           show: $filter.ownership, pills: pills)
        }
        Section(shown.count == parts.count ? "\(parts.count) Parts" : "\(shown.count) of \(parts.count) Parts") {
            ForEach(shown) { item in
                NavigationLink {
                    PartDetailView(item: item)
                } label: {
                    PartRow(item: item)
                }
            }
        }
    }

    private var pills: [FilterPill] {
        var pills: [FilterPill] = []
        if let brand = filter.brand {
            pills.append(FilterPill(id: "brand", title: filterName(forKey: brand, in: parts.map(\.manufacturer))) {
                filter.brand = nil
            })
        }
        if let type = filter.type {
            pills.append(FilterPill(id: "type", title: type.displayName) { filter.type = nil })
        }
        if let scale = filter.scale {
            pills.append(FilterPill(id: "scale", title: filterName(forKey: scale, in: parts.compactMap(\.scale))) {
                filter.scale = nil
            })
        }
        if let status = filter.status {
            pills.append(FilterPill(id: "status", title: status.displayName) { filter.status = nil })
        }
        return pills
    }
}

private struct PaintShelf: View {
    let searchText: String
    @Binding var filter: PaintFilter

    @Query(sort: [SortDescriptor(\Paint.brand), SortDescriptor(\Paint.range), SortDescriptor(\Paint.code)])
    private var paints: [Paint]
    @Environment(\.modelContext) private var modelContext
    @State private var errorMessage: String?

    var body: some View {
        let shown = paints.filter { paint in
            filter.includes(brand: paint.brand, range: paint.range, type: paint.type, isOwned: paint.isOwned)
                && (searchText.isEmpty || PaintIdentity.matches(searchText, brand: paint.brand, range: paint.range,
                                                                code: paint.code, name: paint.name,
                                                                standard: paint.standardCode))
        }
        Section {
            StashFilterBar<Bool>(pills: pills)
        }
        Section(shown.count == paints.count ? "\(paints.count) Paints" : "\(shown.count) of \(paints.count) Paints") {
            // Thousands of paints: only the rows on screen are made.
            ForEach(shown) { paint in
                NavigationLink {
                    PaintDetailView(paint: paint)
                } label: {
                    PaintRow(paint: paint)
                }
                    .swipeActions(edge: .leading) {
                        if !paint.isMix {
                            Button(paint.isOwned ? "Not Owned" : "Owned",
                                   systemImage: paint.isOwned ? "xmark.circle" : "checkmark.circle") {
                                do {
                                    try PaintService(context: modelContext).setOwned(!paint.isOwned, for: paint)
                                } catch {
                                    errorMessage = error.localizedDescription
                                }
                            }
                            .tint(paint.isOwned ? .gray : .green)
                        }
                    }
            }
        }
        .alert("Couldn't Change the Paint", isPresented: Binding($errorMessage)) {
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var pills: [FilterPill] {
        var pills: [FilterPill] = []
        if let brand = filter.brand {
            pills.append(FilterPill(id: "brand", title: filterName(forKey: brand, in: paints.map(\.brand))) {
                filter.brand = nil
            })
        }
        if let range = filter.range {
            pills.append(FilterPill(id: "range", title: filterName(forKey: range, in: paints.map(\.range))) {
                filter.range = nil
            })
        }
        if let type = filter.type {
            pills.append(FilterPill(id: "type", title: type.displayName) { filter.type = nil })
        }
        if filter.ownedOnly {
            pills.append(FilterPill(id: "owned", title: String(localized: "Owned Only")) { filter.ownedOnly = false })
        }
        return pills
    }
}
