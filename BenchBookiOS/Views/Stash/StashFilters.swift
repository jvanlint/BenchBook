import BenchBookModel
import SwiftData
import SwiftUI

// The Stash's filters (#125): the same filters as the Mac's catalogues, in a
// sheet on iPhone and a popover on iPad, with Show chips above kits and parts
// and the chosen filters as removable pills.

/// One value to filter by, with how many items have it.
struct FilterChoice<Value: Hashable>: Identifiable {
    let value: Value
    let name: String
    let count: Int
    var id: Value { value }
}

extension FilterChoice where Value == String {
    init(_ option: PaintFilterOption) {
        self.init(value: option.key, name: option.name, count: option.count)
    }
}

/// The spelling of a brand, range or scale key, as one item has it.
func filterName(forKey key: String, in values: [String]) -> String {
    values.first { PaintIdentity.words($0) == key }?.trimmingCharacters(in: .whitespacesAndNewlines) ?? key
}

// MARK: - On the list

/// A removable filter under the Show chips.
struct FilterPill: Identifiable {
    let id: String
    let title: String
    let remove: () -> Void
}

/// The Show chips, then the chosen filters as pills with Clear All.
struct StashFilterBar<Show: Hashable>: View {
    var chips: [FilterChoice<Show>] = []
    var show: Binding<Show>?
    let pills: [FilterPill]

    var body: some View {
        if !chips.isEmpty || !pills.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                if let show, !chips.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(chips) { chip in
                                ShowChip(chip: chip, isSelected: show.wrappedValue == chip.value) {
                                    show.wrappedValue = chip.value
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
                if !pills.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(pills) { pill in
                                Button(action: pill.remove) {
                                    HStack(spacing: 4) {
                                        Text(pill.title)
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundStyle(.tint.opacity(0.6))
                                    }
                                    .font(.subheadline)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(.tint.opacity(0.12), in: .capsule)
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(.tint)
                                .accessibilityLabel("Remove \(pill.title) Filter")
                            }
                            Button("Clear All") { pills.forEach { $0.remove() } }
                                .font(.subheadline)
                                .buttonStyle(.borderless)
                        }
                        .padding(.horizontal, 16)
                    }
                }
            }
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            .listRowBackground(Color.clear)
        }
    }
}

private struct ShowChip<Show: Hashable>: View {
    let chip: FilterChoice<Show>
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(chip.name)
                Text(chip.count, format: .number)
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.75)) : AnyShapeStyle(.secondary))
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .background(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)),
                        in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - In the sheet

/// A filter row naming the chosen value, opening the list of values.
struct FilterRow<Value: Hashable>: View {
    let title: LocalizedStringKey
    let allTitle: LocalizedStringKey
    let allCount: Int
    let choices: [FilterChoice<Value>]
    @Binding var selection: Value?

    var body: some View {
        NavigationLink {
            FilterChoiceList(title: title, allTitle: allTitle, allCount: allCount, choices: choices,
                             selection: $selection)
        } label: {
            LabeledContent(title) {
                if let name = selection.flatMap({ value in choices.first { $0.value == value }?.name }) {
                    Text(name)
                } else {
                    Text(allTitle)
                }
            }
        }
    }
}

/// All first, then each value with its count; choosing one goes back.
private struct FilterChoiceList<Value: Hashable>: View {
    let title: LocalizedStringKey
    let allTitle: LocalizedStringKey
    let allCount: Int
    let choices: [FilterChoice<Value>]
    @Binding var selection: Value?

    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    var body: some View {
        let shown = searchText.isEmpty ? choices : choices.filter { $0.name.localizedStandardContains(searchText) }
        List {
            if searchText.isEmpty {
                Section {
                    row(Text(allTitle), count: allCount, isSelected: selection == nil) { selection = nil }
                }
            }
            Section {
                ForEach(shown) { choice in
                    row(Text(choice.name), count: choice.count, isSelected: selection == choice.value) {
                        selection = choice.value
                    }
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .modifier(SearchableWhenLong(isLong: choices.count > 12, text: $searchText))
    }

    private func row(_ name: Text, count: Int, isSelected: Bool, choose: @escaping () -> Void) -> some View {
        Button {
            choose()
            dismiss()
        } label: {
            HStack {
                name.foregroundStyle(.primary)
                Spacer()
                Text(count, format: .number)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Image(systemName: "checkmark")
                    .fontWeight(.semibold)
                    .foregroundStyle(.tint)
                    .opacity(isSelected ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct SearchableWhenLong: ViewModifier {
    let isLong: Bool
    @Binding var text: String

    func body(content: Content) -> some View {
        if isLong {
            content.searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always))
        } else {
            content
        }
    }
}

/// The sheet's frame: Reset, a title with how many items show, Done.
private struct FilterSheetChrome: ViewModifier {
    let title: LocalizedStringKey
    let subtitle: String
    let canReset: Bool
    let reset: () -> Void

    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        NavigationStack {
            content
                .navigationTitle(title)
                .navigationSubtitle(subtitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Reset", action: reset).disabled(!canReset)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
        .frame(minWidth: 320, idealWidth: 375, minHeight: 420, idealHeight: 520)
        .presentationDetents([.medium, .large])
        .presentationCompactAdaptation(.sheet)
    }
}

// MARK: - Kits

struct KitFilterSheet: View {
    @Binding var filter: KitFilter

    @Query private var kits: [Kit]

    private var brandKits: [Kit] { kits.filter(KitFilter(brand: filter.brand).includes) }
    private var scales: [PaintFilterOption] { PaintFilterOption.options(for: brandKits.compactMap(\.scale)) }

    var body: some View {
        let owned = kits.filter(\.isOwned)
        Form {
            Section {
                FilterRow(title: "Brand", allTitle: "All Brands", allCount: kits.count,
                          choices: PaintFilterOption.options(for: kits.map(\.brand)).map(FilterChoice.init),
                          selection: $filter.brand)
                FilterRow(title: "Scale", allTitle: "All Scales", allCount: brandKits.count,
                          choices: scales.map(FilterChoice.init), selection: $filter.scale)
            } footer: {
                Text("Scale lists the scales of the chosen brand.")
            }
            Section {
                FilterRow(title: "Status", allTitle: "Any Status", allCount: owned.count,
                          choices: KitStatus.allCases.map { status in
                              FilterChoice(value: status, name: status.displayName,
                                           count: owned.count { $0.status == status })
                          },
                          selection: $filter.status)
            } footer: {
                Text("Only owned kits have a status, so choosing one shows owned kits only.")
            }
        }
        .onChange(of: filter.brand) {
            if let scale = filter.scale, !scales.contains(where: { $0.key == scale }) { filter.scale = nil }
        }
        .modifier(FilterSheetChrome(title: "Filter Kits",
                                    subtitle: "\(kits.count(where: filter.includes)) of \(kits.count) kits",
                                    canReset: filter.hasSheetFilters,
                                    reset: { filter = KitFilter(ownership: filter.ownership) }))
    }
}

extension KitFilter {
    /// Brand, scale or status: the filters in the sheet, not the Show chips.
    var hasSheetFilters: Bool { brand != nil || scale != nil || status != nil }

    static let chipOrder: [Ownership] = [.all, .owned, .notOwned, .needed, .forSale, .unallocated]
}

// MARK: - Paints

struct PaintFilterSheet: View {
    @Binding var filter: PaintFilter

    @Query private var paints: [Paint]

    private var brandPaints: [Paint] {
        guard let brand = filter.brand else { return paints }
        return paints.filter { PaintIdentity.words($0.brand) == brand }
    }

    private var ranges: [PaintFilterOption] { PaintFilterOption.options(for: brandPaints.map(\.range)) }

    var body: some View {
        let shown = paints.count {
            filter.includes(brand: $0.brand, range: $0.range, type: $0.type, isOwned: $0.isOwned)
        }
        let owned = paints.count(where: \.isOwned)
        Form {
            Section {
                FilterRow(title: "Brand", allTitle: "All Brands", allCount: paints.count,
                          choices: PaintFilterOption.options(for: paints.map(\.brand)).map(FilterChoice.init),
                          selection: $filter.brand)
                FilterRow(title: "Range", allTitle: "All Ranges", allCount: brandPaints.count,
                          choices: ranges.map(FilterChoice.init), selection: $filter.range)
                FilterRow(title: "Type", allTitle: "All Types", allCount: paints.count, choices: typeChoices,
                          selection: $filter.type)
            } footer: {
                Text("Range lists the ranges of the chosen brand.")
            }
            Section {
                Toggle("Owned Only", isOn: $filter.ownedOnly)
            }
        }
        .onChange(of: filter.brand) {
            if let range = filter.range, !ranges.contains(where: { $0.key == range }) { filter.range = nil }
        }
        .modifier(FilterSheetChrome(title: "Filter Paints",
                                    subtitle: "\(shown) of \(paints.count) paints · \(owned) owned",
                                    canReset: filter.isActive,
                                    reset: { filter = PaintFilter() }))
    }

    private var typeChoices: [FilterChoice<PaintFilter.TypeChoice>] {
        var counts: [PaintType: Int] = [:]
        var notSet = 0
        for paint in paints {
            if let type = paint.type { counts[type, default: 0] += 1 } else { notSet += 1 }
        }
        var choices = PaintType.allCases.compactMap { type in
            counts[type].map { FilterChoice(value: PaintFilter.TypeChoice.type(type), name: type.displayName, count: $0) }
        }
        if notSet > 0 {
            choices.append(FilterChoice(value: .notSet, name: String(localized: "Not Set"), count: notSet))
        }
        return choices
    }
}

extension PaintFilter.TypeChoice {
    var displayName: String {
        switch self {
        case .type(let type): type.displayName
        case .notSet: String(localized: "Type Not Set")
        }
    }
}

// MARK: - Aftermarket

struct PartFilterSheet: View {
    @Binding var filter: AftermarketFilter

    @Query private var parts: [AftermarketItem]

    private var brandParts: [AftermarketItem] { parts.filter(AftermarketFilter(brand: filter.brand).includes) }
    private var scales: [PaintFilterOption] { PaintFilterOption.options(for: brandParts.compactMap(\.scale)) }

    var body: some View {
        let owned = parts.filter(\.isOwned)
        Form {
            Section {
                FilterRow(title: "Brand", allTitle: "All Brands", allCount: parts.count,
                          choices: PaintFilterOption.options(for: parts.map(\.manufacturer).filter { !$0.isEmpty })
                              .map(FilterChoice.init),
                          selection: $filter.brand)
                FilterRow(title: "Type", allTitle: "All Types", allCount: parts.count,
                          choices: AftermarketType.allCases.compactMap { type in
                              let count = parts.count { ($0.type ?? .other) == type }
                              return count == 0 ? nil : FilterChoice(value: type, name: type.displayName, count: count)
                          },
                          selection: $filter.type)
                FilterRow(title: "Scale", allTitle: "All Scales", allCount: brandParts.count,
                          choices: scales.map(FilterChoice.init), selection: $filter.scale)
            } footer: {
                Text("Scale lists the scales of the chosen brand.")
            }
            Section {
                FilterRow(title: "Status", allTitle: "Any Status", allCount: owned.count,
                          choices: KitStatus.allCases.map { status in
                              FilterChoice(value: status, name: status.displayName,
                                           count: owned.count { $0.status == status })
                          },
                          selection: $filter.status)
            } footer: {
                Text("Only owned parts have a status, so choosing one shows owned parts only.")
            }
        }
        .onChange(of: filter.brand) {
            if let scale = filter.scale, !scales.contains(where: { $0.key == scale }) { filter.scale = nil }
        }
        .modifier(FilterSheetChrome(title: "Filter Parts",
                                    subtitle: "\(parts.count(where: filter.includes)) of \(parts.count) parts",
                                    canReset: filter.hasSheetFilters,
                                    reset: { filter = AftermarketFilter(ownership: filter.ownership) }))
    }
}

extension AftermarketFilter {
    /// Brand, type, scale or status: the filters in the sheet, not the Show chips.
    var hasSheetFilters: Bool { brand != nil || type != nil || scale != nil || status != nil }

    static let chipOrder: [Ownership] = [.all, .owned, .notOwned, .needed, .forSale, .unallocated]
}
