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

    enum Ownership: String, CaseIterable, Identifiable {
        case all, owned, wanted
        var id: String { rawValue }
        var title: LocalizedStringKey {
            switch self {
            case .all: "All"
            case .owned: "Owned"
            case .wanted: "Wanted"
            }
        }
    }

    @AppStorage("stash.shelf") private var shelf = Shelf.kits
    @State private var ownership = Ownership.all
    @State private var searchText = ""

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
                case .kits: KitShelf(searchText: searchText, ownership: ownership)
                case .paints: PaintShelf(searchText: searchText, ownedOnly: ownership == .owned)
                case .aftermarket: PartShelf(searchText: searchText, ownership: ownership)
                }
            }
            .navigationTitle("Stash")
            .searchable(text: $searchText, prompt: "Search \(Text(shelf.title))")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu("Filter", systemImage: ownership == .all ? "line.3.horizontal.decrease.circle"
                                                                  : "line.3.horizontal.decrease.circle.fill") {
                        Picker("Show", selection: $ownership) {
                            ForEach(Ownership.allCases) { Text($0.title).tag($0) }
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
    let ownership: StashView.Ownership

    @Query(sort: [SortDescriptor(\Kit.brand), SortDescriptor(\Kit.name)]) private var kits: [Kit]

    var body: some View {
        let shown = kits.filter { kit in
            (ownership == .all || kit.isOwned == (ownership == .owned))
                && matches(searchText, [kit.brand, kit.name, kit.scale, kit.number, kit.notes, kit.project?.name])
        }
        Section("\(shown.count) Kits") {
            ForEach(shown) { kit in
                NavigationLink {
                    KitDetailView(kit: kit)
                } label: {
                    KitRow(kit: kit)
                }
            }
        }
    }
}

private struct PartShelf: View {
    let searchText: String
    let ownership: StashView.Ownership

    @Query(sort: [SortDescriptor(\AftermarketItem.manufacturer), SortDescriptor(\AftermarketItem.productName)])
    private var parts: [AftermarketItem]

    var body: some View {
        let shown = parts.filter { item in
            (ownership == .all || item.isOwned == (ownership == .owned))
                && matches(searchText, [item.manufacturer, item.productName, item.productNumber, item.typeName, item.fits,
                                        item.notes, item.project?.name])
        }
        Section("\(shown.count) Parts") {
            ForEach(shown) { item in
                NavigationLink {
                    PartDetailView(item: item)
                } label: {
                    PartRow(item: item)
                }
            }
        }
    }
}

private struct PaintShelf: View {
    let searchText: String
    let ownedOnly: Bool

    @Query(sort: [SortDescriptor(\Paint.brand), SortDescriptor(\Paint.range), SortDescriptor(\Paint.code)])
    private var paints: [Paint]
    @Environment(\.modelContext) private var modelContext
    @State private var errorMessage: String?

    var body: some View {
        let shown = paints.filter { paint in
            (!ownedOnly || paint.isOwned)
                && (searchText.isEmpty || PaintIdentity.matches(searchText, brand: paint.brand, range: paint.range,
                                                                code: paint.code, name: paint.name,
                                                                standard: paint.standardCode))
        }
        Section("\(shown.count) Paints") {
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
}
