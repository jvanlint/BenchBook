import BenchBookModel
import BenchBookServices
import BenchBookUI
import SwiftData
import SwiftUI

/// What to buy: kits, aftermarket parts and paints that a project which
/// isn't Completed needs. Ticking one marks it bought or owned.
struct ShoppingListView: View {
    @Query private var selections: [ProjectPaint]
    @Query(filter: #Predicate<Kit> { !$0.isOwned && $0.project != nil }) private var kitsNotOwned: [Kit]
    @Query(filter: #Predicate<AftermarketItem> { !$0.isOwned && $0.project != nil }) private var partsNotOwned: [AftermarketItem]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.assetLibrary) private var assetLibrary
    @State private var errorMessage: String?

    var body: some View {
        let list = PaintShoppingList(selections: selections)
        let kits = ShoppingNeeds.kits(kitsNotOwned)
        let parts = ShoppingNeeds.parts(partsNotOwned)
        let isEmpty = list.isEmpty && kits.isEmpty && parts.isEmpty
        return List {
            if !kits.isEmpty {
                Section("Kits") {
                    ForEach(kits) { kit in
                        row(title: kit.name, detail: [kit.brand, kit.scale ?? "", kit.number ?? ""],
                            project: kit.project?.name, label: "Mark \(kit.name) as Bought") {
                            perform { try KitService(context: modelContext, library: assetLibrary).markBought([kit]) }
                        } leading: {
                            AssetThumbnailImage(asset: kit.picture)
                                .frame(width: 32, height: 32)
                                .clipShape(.rect(cornerRadius: 4))
                        }
                    }
                }
            }
            if !parts.isEmpty {
                Section("Aftermarket") {
                    ForEach(parts) { part in
                        row(title: part.productName, detail: [part.manufacturer, part.typeName, part.scale ?? ""],
                            project: part.project?.name, label: "Mark \(part.productName) as Bought") {
                            perform {
                                try AftermarketService(context: modelContext, library: assetLibrary).markBought([part])
                            }
                        } leading: {
                            AssetThumbnailImage(asset: part.imageAsset)
                                .frame(width: 32, height: 32)
                                .clipShape(.rect(cornerRadius: 4))
                        }
                    }
                }
            }
            ForEach(list.groups) { group in
                Section(group.name) {
                    ForEach(group.items) { item in
                        row(title: item.title, detail: [item.detail], project: item.usesLine,
                            label: "Mark \(item.title) as Owned") {
                            markOwned(item)
                        } leading: {
                            PaintSwatch(hex: item.swatchHex, isClear: PaintClarity.isClear(name: item.name), size: 32)
                        }
                    }
                }
            }
            if !list.unchosen.isEmpty {
                Section {
                    ForEach(list.unchosen) { colour in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(colour.standard)
                            Text(colour.useLine)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text(PaintShoppingList.unchosenHeading)
                } footer: {
                    Text("Choose a paint for these colours on the project's Paint tab on your Mac.")
                }
            }
        }
        .overlay {
            if isEmpty {
                ContentUnavailableView {
                    Label("Nothing to Buy", systemImage: "cart")
                } description: {
                    Text("Kits, aftermarket parts and paints you don't own that a project needs appear here, with colours that have no paint chosen yet. Completed projects aren't included.")
                }
            }
        }
        .navigationTitle("Shopping List")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .top) {
            if !isEmpty {
                Text(ShoppingNeeds.summary(kits: kits.count, parts: parts.count, paints: list))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .background(.bar)
            }
        }
        .toolbar {
            if !isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(item: ShoppingNeeds.text(kits: kits, parts: parts, paints: list),
                              subject: Text("Shopping List")) {
                        Label("Share Shopping List", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
        .alert("Couldn't Change the Shopping List", isPresented: Binding($errorMessage)) {
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func row<Leading: View>(title: String, detail: [String], project: String?, label: LocalizedStringKey,
                                    tick: @escaping () -> Void, @ViewBuilder leading: () -> Leading) -> some View {
        HStack(spacing: 12) {
            Button(action: tick) {
                Image(systemName: "circle")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(label))
            leading()
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                let detailLine = detail.filter { !$0.isEmpty }.joined(separator: " · ")
                if !detailLine.isEmpty {
                    Text(detailLine)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if let project, !project.isEmpty {
                    Text(project)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func markOwned(_ item: PaintShoppingList.Item) {
        guard let paint = selections.lazy.compactMap(\.selectedPaint).first(where: { $0.id == item.id }) else { return }
        perform { try PaintService(context: modelContext).setOwned(true, for: paint) }
    }

    private func perform(_ work: () throws -> Void) {
        do { try work() } catch { errorMessage = error.localizedDescription }
    }
}
