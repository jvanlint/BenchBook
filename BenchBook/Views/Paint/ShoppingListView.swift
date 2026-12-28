import BenchBookCore
import BenchBookModel
import BenchBookServices
import BenchBookUI
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Library › Shopping List: kits, aftermarket parts and paints you don't own
/// that a project which isn't Completed needs. Ticking one marks it owned.
struct ShoppingListView: View {
    @Environment(MainWindowModel.self) private var window: MainWindowModel?

    @Query private var selections: [ProjectPaint]
    @Query(filter: #Predicate<Kit> { !$0.isOwned && $0.project != nil }) private var kitsNotOwned: [Kit]
    @Query(filter: #Predicate<AftermarketItem> { !$0.isOwned && $0.project != nil }) private var partsNotOwned: [AftermarketItem]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.assetLibrary) private var assetLibrary

    @State private var exportDocument: TextFileDocument?
    @State private var errorMessage: String?

    private var list: PaintShoppingList { PaintShoppingList(selections: selections) }

    /// By project, then brand and name.
    private var neededKits: [Kit] {
        kitsNotOwned.filter(\.isNeeded).sorted { lhs, rhs in
            for (a, b) in [(lhs.project?.name ?? "", rhs.project?.name ?? ""), (lhs.brand, rhs.brand), (lhs.name, rhs.name)] {
                let result = a.localizedStandardCompare(b)
                if result != .orderedSame { return result == .orderedAscending }
            }
            return lhs.createdAt < rhs.createdAt
        }
    }

    /// By project, then brand and name (#119).
    private var neededParts: [AftermarketItem] {
        partsNotOwned.filter(\.isNeeded).sorted { lhs, rhs in
            for (a, b) in [(lhs.project?.name ?? "", rhs.project?.name ?? ""), (lhs.manufacturer, rhs.manufacturer),
                           (lhs.productName, rhs.productName)] {
                let result = a.localizedStandardCompare(b)
                if result != .orderedSame { return result == .orderedAscending }
            }
            return lhs.createdAt < rhs.createdAt
        }
    }

    var body: some View {
        let list = list
        let kits = neededKits
        let parts = neededParts
        Group {
            if list.isEmpty && kits.isEmpty && parts.isEmpty {
                ContentUnavailableView {
                    Label("Nothing to Buy", systemImage: "cart")
                } description: {
                    Text("Kits, aftermarket parts and paints you don't own that a project needs appear here, with colours that have no paint chosen yet. Completed projects aren't included.")
                }
            } else {
                List {
                    if !kits.isEmpty {
                        Section("Kits") {
                            ForEach(kits) { kit in
                                row(for: kit)
                            }
                        }
                    }
                    if !parts.isEmpty {
                        Section("Aftermarket") {
                            ForEach(parts) { part in
                                row(for: part)
                            }
                        }
                    }
                    ForEach(list.groups) { group in
                        Section(group.name) {
                            ForEach(group.items) { item in
                                row(for: item)
                            }
                        }
                    }
                    if !list.unchosen.isEmpty {
                        Section(PaintShoppingList.unchosenHeading) {
                            ForEach(list.unchosen) { colour in
                                row(for: colour)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Shopping List")
        .navigationSubtitle(Self.summary(kits: kits.count, parts: parts.count, paints: list))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Export Shopping List…", systemImage: "square.and.arrow.up") {
                    exportDocument = TextFileDocument(text: Self.text(kits: kits, parts: parts, paints: list))
                }
                .disabled(list.isEmpty && kits.isEmpty && parts.isEmpty)
                .help("Save the shopping list as a text file")
            }
        }
        .fileExporter(
            isPresented: $exportDocument.isPresent(),
            document: exportDocument,
            contentType: .plainText,
            defaultFilename: PaintShoppingList.filename()
        ) { result in
            if case .failure(let error) = result { errorMessage = error.localizedDescription }
        }
        .errorAlert(message: $errorMessage)
    }

    private func row(for kit: Kit) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Toggle("Bought", isOn: Binding(get: { false }, set: { bought in if bought { markBought(kit) } }))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .help("Mark as bought: it's owned, BNIB, and off the list")
                .accessibilityLabel("Mark \(kit.displayName) as Bought")
            KitThumbnail(kit: kit)
            VStack(alignment: .leading, spacing: 2) {
                Text(kit.name)
                Text([kit.brand, kit.scale ?? "", kit.number ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            Text(kit.project?.name ?? "")
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .contextMenu {
            Button("Mark as Bought") { markBought(kit) }
            Button("Show in Kits") { window?.show(.kit(kit.id)) }
            if let project = kit.project {
                Button("Show Project") { window?.show(.project(project.id)) }
            }
        }
    }

    private func markBought(_ kit: Kit) {
        do {
            try KitService(context: modelContext, library: assetLibrary).markBought([kit])
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func row(for part: AftermarketItem) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Toggle("Bought", isOn: Binding(get: { false }, set: { bought in if bought { markBought(part) } }))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .help("Mark as bought: it's owned, BNIB, and off the list")
                .accessibilityLabel("Mark \(part.displayName) as Bought")
            AftermarketThumbnail(item: part, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(part.productName)
                Text([part.manufacturer, part.typeName, part.scale ?? "", part.productNumber ?? ""]
                    .filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            Text(part.project?.name ?? "")
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .contextMenu {
            Button("Mark as Bought") { markBought(part) }
            Button("Show in Aftermarket") { window?.show(.aftermarketItem(part.id)) }
            if let project = part.project {
                Button("Show Project") { window?.show(.project(project.id)) }
            }
        }
    }

    private func markBought(_ part: AftermarketItem) {
        do {
            try AftermarketService(context: modelContext, library: assetLibrary).markBought([part])
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// e.g. "2 kits · 3 aftermarket parts · 9 paints for 3 projects".
    static func summary(kits: Int, parts: Int = 0, paints: PaintShoppingList) -> String {
        var summaries: [String] = []
        if kits > 0 { summaries.append(String(localized: "\(kits) kits")) }
        if parts > 0 { summaries.append(String(localized: "\(parts) aftermarket parts")) }
        if !paints.isEmpty { summaries.append(paints.summary) }
        return summaries.joined(separator: " · ")
    }

    /// The list as text, needed kits and parts first (`PaintShoppingList.text`).
    static func text(kits: [Kit], parts: [AftermarketItem] = [], paints: PaintShoppingList, on date: Date = .now) -> String {
        paints.text(on: date, kits: kits.map { kit in
            PaintShoppingList.KitLine(
                title: ["\(kit.brand) \(kit.name)", kit.scale ?? "", kit.number ?? ""]
                    .filter { !$0.isEmpty }.joined(separator: " · "),
                project: kit.project?.name ?? ""
            )
        }, parts: parts.map { part in
            PaintShoppingList.KitLine(
                title: [part.displayName, part.scale ?? "", part.productNumber ?? ""]
                    .filter { !$0.isEmpty }.joined(separator: " · "),
                project: part.project?.name ?? ""
            )
        })
    }

    private func row(for item: PaintShoppingList.Item) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Toggle("Owned", isOn: Binding(get: { false }, set: { owned in if owned { markOwned(item) } }))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .help("Mark as owned and take it off the list")
                .accessibilityLabel("Mark \(item.title) as Owned")
            PaintSwatch(hex: item.swatchHex, isClear: PaintClarity.isClear(name: item.name))
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                if !item.detail.isEmpty {
                    Text(item.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 12)
            Text(item.usesLine)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 2)
        .contextMenu {
            Button("Mark as Owned") { markOwned(item) }
            Button("Show in Paints") { window?.show(.paint(item.id)) }
        }
    }

    /// Choose a paint for these on the project's Paint tab.
    private func row(for colour: PaintShoppingList.Colour) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            PaintSwatch(hex: nil)
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
            Text(colour.standard)
            Spacer(minLength: 12)
            Text(colour.useLine)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 2)
        .padding(.leading, 26)
        .help("Choose a paint for this colour on the project's Paint tab")
    }

    private func markOwned(_ item: PaintShoppingList.Item) {
        guard let paint = selections.lazy.compactMap(\.selectedPaint).first(where: { $0.id == item.id }) else { return }
        do {
            try PaintService(context: modelContext).setOwned(true, for: paint)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
