import SwiftData
import SwiftUI

/// The website's paint lists and the ranges ticked, shared by the welcome's
/// paint step and Add Paint Lists.
@Observable
final class PaintListChoice {
    enum Phase: Equatable {
        case loading
        case failed(String)
        case loaded([PaintListBrand])
    }

    private(set) var phase = Phase.loading
    var chosen = Set<String>()
    private(set) var isAdding = false
    /// Set once paints have been added.
    private(set) var summary: PaintLists.Summary?

    private var brands: [PaintListBrand] {
        if case .loaded(let brands) = phase { brands } else { [] }
    }

    var chosenRanges: [PaintListRange] {
        brands.flatMap(\.ranges).filter { chosen.contains($0.id) }
    }

    var chosenPaints: Int { chosenRanges.reduce(0) { $0 + $1.paints } }

    func load() async {
        phase = .loading
        do {
            phase = .loaded(try await PaintLists.load())
        } catch {
            phase = .failed(Self.reason(error))
        }
    }

    /// Adds the chosen ranges. Throws with a message for the user.
    func add(to context: ModelContext) async throws {
        isAdding = true
        defer { isAdding = false }
        summary = try await PaintLists.add(chosenRanges, to: context)
    }

    static func reason(_ error: Error) -> String {
        if (error as? URLError)?.code == .notConnectedToInternet {
            return String(localized: "You're not connected to the internet.")
        }
        return error.localizedDescription
    }

    static func message(for summary: PaintLists.Summary) -> String {
        var lines = [String(inflecting: "^[\(summary.added) paint](inflect: true) added.")]
        if summary.alreadyThere > 0 {
            lines.append(String(inflecting: "^[\(summary.alreadyThere) paint](inflect: true) already in your catalogue."))
        }
        lines += summary.problems.prefix(10)
        return lines.joined(separator: "\n")
    }

    /// "Add 1,021 Paints", or "Add Paints" while none are chosen.
    var addTitle: String {
        chosenPaints == 0
            ? String(localized: "Add Paints")
            : String(AttributedString(localized: "Add ^[\(chosenPaints) Paint](inflect: true)").inflected().characters)
    }
}

/// Paint ranges grouped by brand, with tick boxes, counts and swatch strips.
struct PaintListChooser: View {
    @Bindable var choice: PaintListChoice

    var body: some View {
        Group {
            switch choice.phase {
            case .loading:
                ProgressView("Loading paint lists…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let reason):
                ContentUnavailableView {
                    Label("Couldn't load the paint lists.", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(reason)
                } actions: {
                    Button("Try Again") { Task { await choice.load() } }
                }
            case .loaded(let brands):
                VStack(alignment: .leading, spacing: 8) {
                    List {
                        ForEach(brands) { brand in
                            brandRow(brand)
                            ForEach(brand.ranges) { range in
                                rangeRow(range)
                            }
                        }
                    }
                    .listStyle(.bordered)
                    .alternatingRowBackgrounds(.disabled)
                    Text(footer)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .disabled(choice.isAdding)
            }
        }
        .task {
            if case .loading = choice.phase { await choice.load() }
        }
    }

    private var footer: String {
        let ranges = choice.chosenRanges.count
        guard ranges > 0 else { return String(localized: "Tick the ranges you use.") }
        let paints = String(AttributedString(localized: "^[\(choice.chosenPaints) paint](inflect: true)").inflected().characters)
        return String(AttributedString(localized: "\(paints) in ^[\(ranges) range](inflect: true)").inflected().characters)
    }

    private func binding(_ range: PaintListRange) -> Binding<Bool> {
        Binding(
            get: { choice.chosen.contains(range.id) },
            set: { isOn in
                if isOn { choice.chosen.insert(range.id) } else { choice.chosen.remove(range.id) }
            }
        )
    }

    private func brandRow(_ brand: PaintListBrand) -> some View {
        HStack {
            Toggle(sources: brand.ranges.map(binding), isOn: \.self) {
                Text(brand.name).font(.headline)
            }
            .toggleStyle(.checkbox)
            Spacer()
            Text("^[\(brand.paints) paint](inflect: true)")
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.top, 4)
    }

    private func rangeRow(_ range: PaintListRange) -> some View {
        HStack(spacing: 10) {
            Toggle(isOn: binding(range)) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(range.name)
                    if let type = range.type {
                        Text(type.displayName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .toggleStyle(.checkbox)
            Spacer()
            SwatchStrip(swatches: range.swatches)
            Text("\(range.paints)")
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .frame(minWidth: 32, alignment: .trailing)
        }
        .padding(.leading, 22)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text("^[\(range.paints) paint](inflect: true)"))
    }
}

/// A range's colours side by side, or nothing when it has none.
private struct SwatchStrip: View {
    let swatches: [String]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(swatches.enumerated()), id: \.offset) { _, hex in
                Rectangle().fill(SwatchColor.color(hex) ?? .clear)
            }
        }
        .frame(width: 96, height: 14)
        .clipShape(.rect(cornerRadius: 3))
        .overlay {
            RoundedRectangle(cornerRadius: 3).strokeBorder(.separator, lineWidth: swatches.isEmpty ? 0 : 1)
        }
        .accessibilityHidden(true)
    }
}

/// Paints › Import › Add Paint Lists…, and the Paints screen's empty state.
struct AddPaintListsSheet: View {
    /// Called with the summary once paints have been added.
    let onAdded: (PaintLists.Summary) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var choice = PaintListChoice()
    @State private var error: String?

    var body: some View {
        PaintListChooser(choice: choice)
            .padding()
            .frame(width: 480, height: 520)
            .navigationTitle("Add Paint Lists")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(choice.addTitle) { add() }
                        .disabled(choice.chosenRanges.isEmpty || choice.isAdding)
                }
            }
            .alert("Couldn't Add Paints", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(error ?? "")
            }
    }

    private func add() {
        Task {
            do {
                try await choice.add(to: modelContext)
                if let summary = choice.summary { onAdded(summary) }
                dismiss()
            } catch {
                self.error = PaintListChoice.reason(error)
            }
        }
    }
}
