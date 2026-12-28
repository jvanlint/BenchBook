import BenchBookCore
import BenchBookModel
import BenchBookServices
import BenchBookUI
import SwiftData
import SwiftUI
import TipKit

/// A Project's Paint section: the colours this build needs and the paint
/// chosen for each.
struct ProjectPaintView: View {
    let project: Project

    @Environment(\.modelContext) private var modelContext
    @State private var selection = Set<UUID>()
    @State private var isPicking = false
    @State private var isAddingColour = false
    /// The colour row a paint is being chosen for.
    @State private var choosingFor: ProjectPaint?
    @State private var errorMessage: String?

    private var service: PaintService { PaintService(context: modelContext) }
    private var rows: [ProjectPaint] { project.sortedPaintRequirements }

    var body: some View {
        Group {
            if rows.isEmpty {
                ContentUnavailableView {
                    Label("No Paint", systemImage: "paintpalette")
                } description: {
                    Text("Add the colours from the painting guide, such as FS 36270, then choose a paint for each. Or add paints from your catalogue directly.")
                } actions: {
                    Button("Add Colour…") { isAddingColour = true }
                    Button("Add Paint…") { isPicking = true }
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
            WorkspaceStatusBar(project: project) { statusSummary }
        }
        .sheet(isPresented: $isPicking) {
            PaintPickerView(project: project)
        }
        .sheet(item: $choosingFor) { row in
            PaintPickerView(project: project, row: row)
        }
        .sheet(isPresented: $isAddingColour) {
            AddColourSheet(project: project)
        }
        .onDisappear { try? service.commit() }
        .errorAlert(message: $errorMessage)
    }

    /// "3 paints · 2 to buy · 1 colour without paint · 1 selected". To buy
    /// stays orange: it's what the Shopping List is for.
    private var statusSummary: some View {
        let paints = rows.count { $0.selectedPaint != nil }
        // A mix's paints you don't own count, not the mix.
        let toBuy = Set(rows.compactMap(\.selectedPaint).flatMap(\.shoppingPaints).filter { !$0.isOwned }.map(\.id)).count
        let unchosen = rows.count - paints
        let rest = (unchosen > 0 ? [String(localized: "\(unchosen) colours without paint")] : [])
            + selectedPart(selection.count)
        return HStack(spacing: 0) {
            Text("\(paints) paints")
            if toBuy > 0 {
                Text(verbatim: " · ")
                Text("\(toBuy) to buy")
                    .foregroundStyle(.orange)
                    .popoverTip(ShoppingListTip(), arrowEdge: .bottom)
            }
            if !rest.isEmpty {
                Text(verbatim: " · " + rest.joined(separator: " · "))
            }
        }
    }

    private var header: some View {
        // The counts are in the status bar.
        HStack {
            Spacer()
            Button("Add Colour…", systemImage: "plus") { isAddingColour = true }
                .help("Add a colour from the painting guide, such as FS 36270")
            Button("Add Paint…", systemImage: "plus") { isPicking = true }
                .help("Add paints from your catalogue")
        }
        .font(.callout)
        .controlSize(.small)
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
    }

    private var table: some View {
        Table(rows, selection: $selection) {
            TableColumn("Swatch") { row in
                PaintSwatch(hex: row.selectedPaint?.swatchHex, isClear: row.selectedPaint?.isClear ?? false)
            }
            .width(48)
            TableColumn("Paint") { row in
                if let paint = row.selectedPaint {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(paint.displayName)
                        if !paint.secondaryLine.isEmpty {
                            Text(paint.secondaryLine)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                } else {
                    Button("Choose Paint…") { choosingFor = row }
                        .help("Choose a paint from your catalogue for this colour")
                }
            }
            .width(min: 160, ideal: 240)
            TableColumn("Standard") { row in
                Picker("Standard", selection: Binding(
                    get: { row.guideStandard?.system },
                    set: { system in perform { try service.setStandardSystem(system, on: row) } }
                )) {
                    Text("None").tag(PaintStandardSystem?.none)
                    Divider()
                    ForEach(PaintStandardSystem.allCases) { system in
                        Text(system.displayName).tag(Optional(system))
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .buttonStyle(.borderless)
                .help(row.guideStandard?.system.subjects ?? String(localized: "The colour standard in the painting guide"))
                .accessibilityLabel("Standard")
            }
            .width(min: 80, ideal: 100)
            TableColumn("Code") { row in
                if let system = row.guideStandard?.system {
                    TextField(
                        "Code",
                        text: Binding(get: { row.standard ?? "" }, set: { service.setStandardCode($0, on: row) }),
                        prompt: Text(system.codePrompt)
                    )
                    .textFieldStyle(.plain)
                    .onSubmit { commit() }
                }
            }
            .width(min: 70, ideal: 100)
            TableColumn("Used For") { row in
                TextField(
                    "Used For",
                    text: Binding(get: { row.usedFor ?? "" }, set: { service.setUsedFor($0, on: row) }),
                    prompt: Text("e.g. upper surfaces")
                )
                .textFieldStyle(.plain)
                .onSubmit { commit() }
            }
            .width(min: 140, ideal: 220)
            TableColumn("Notes") { row in
                TextField(
                    "Notes",
                    text: Binding(get: { row.notes ?? "" }, set: { service.setNotes($0, on: row) }),
                    prompt: Text("e.g. lightened \(0.2, format: .percent)")
                )
                .textFieldStyle(.plain)
                .onSubmit { commit() }
                .help("Changes for this project only, such as a lighter mix for faded paint")
            }
            .width(min: 120, ideal: 200)
            TableColumn("Owned") { row in
                if let paint = row.selectedPaint {
                    Toggle("Owned", isOn: Binding(
                        get: { paint.isOwned },
                        set: { owned in perform { try service.setOwned(owned, for: paint) } }
                    ))
                    .toggleStyle(.checkbox)
                    .labelsHidden()
                    .disabled(paint.isMix)
                    .accessibilityLabel("Owned: \(paint.displayName)")
                    .help(paint.isMix ? MixOwnership.help(for: paint)
                          : paint.isOwned ? String(localized: "You own this paint") : String(localized: "You don't own this paint yet"))
                }
            }
            .width(50)
        }
        .contextMenu(forSelectionType: UUID.self) { ids in
            let chosen = rows.filter { ids.contains($0.id) }
            if chosen.count == 1, let row = chosen.first {
                Button(row.selectedPaint == nil ? "Choose Paint…" : "Change Paint…") { choosingFor = row }
                Divider()
            }
            if !chosen.isEmpty {
                Button(chosen.count == 1 ? "Remove from Project" : "Remove \(chosen.count) Rows from Project") {
                    remove(chosen)
                }
            }
        } primaryAction: { ids in
            // Double-clicking a colour with no paint chooses one.
            if ids.count == 1, let row = rows.first(where: { ids.contains($0.id) }), row.selectedPaint == nil {
                choosingFor = row
            }
        }
        .onDeleteCommand {
            remove(rows.filter { selection.contains($0.id) })
        }
        .onChange(of: selection) { commit() }
    }

    /// Removing only takes the paint off this project; the catalogue keeps it.
    private func remove(_ chosen: [ProjectPaint]) {
        perform {
            for row in chosen { try service.remove(row) }
        }
        selection.subtract(chosen.map(\.id))
    }

    private func commit() {
        perform { try service.commit() }
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// Sheet for adding a colour from the painting guide, before choosing a paint.
private struct AddColourSheet: View {
    let project: Project

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var system: PaintStandardSystem = .fs595
    @State private var code = ""
    @State private var usedFor = ""
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Picker("Standard", selection: $system) {
                    ForEach(PaintStandardSystem.allCases) { system in
                        Text(system.displayName).tag(system)
                            .help(system.subjects)
                    }
                }
                .help(system.subjects)
                TextField("Code",
                          text: $code, prompt: Text(system.codePrompt))
                TextField("Used For", text: $usedFor, prompt: Text("e.g. upper surfaces"))
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Add Colour", action: add)
                    .keyboardShortcut(.defaultAction)
                    .disabled(code.trimmedOrNil == nil)
            }
            .padding([.horizontal, .bottom], 20)
        }
        .frame(width: 380)
        .navigationTitle("Add Colour")
        .errorAlert("Couldn't Add Colour", message: $errorMessage)
    }

    private func add() {
        do {
            try PaintService(context: modelContext)
                .addColour(PaintStandard(system: system, code: code), usedFor: usedFor, to: project)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
