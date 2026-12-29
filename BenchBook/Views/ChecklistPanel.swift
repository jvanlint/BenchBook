import BenchBookModel
import BenchBookServices
import SwiftData
import SwiftUI

/// A project's checklist (#120), in the inspector on the right of the project
/// window: things to check or do, ticked off when done. It stays open across
/// the project's tabs, and changes with the project.
struct ChecklistPanel: View {
    /// Whether the panel is showing, for every project window and the View menu.
    static let isShownKey = "workspace.showsChecklist"
    static let hidesTickedKey = "checklist.hidesTicked"

    let project: Project

    @Query private var items: [ChecklistItem]
    @Environment(\.modelContext) private var modelContext
    @AppStorage(hidesTickedKey) private var hidesTicked = false
    @State private var newText = ""
    @State private var selection: Set<UUID> = []
    @State private var errorMessage: String?
    @FocusState private var isAdding: Bool

    init(project: Project) {
        self.project = project
        let projectID = project.id
        _items = Query(
            filter: #Predicate<ChecklistItem> { $0.project?.id == projectID },
            sort: [SortDescriptor(\ChecklistItem.sortIndex), SortDescriptor(\ChecklistItem.createdAt)]
        )
    }

    private var service: ChecklistService { ChecklistService(context: modelContext) }

    var body: some View {
        let shown = hidesTicked ? items.filter { !$0.isDone } : items
        VStack(spacing: 0) {
            List(selection: $selection) {
                ForEach(shown) { item in
                    ChecklistRow(item: item, onDone: { setDone($0, on: item) }, onText: { setText($0, on: item) })
                        .tag(item.id)
                        .contextMenu {
                            Button(item.isDone ? "Untick" : "Tick") { setDone(!item.isDone, on: item) }
                            Divider()
                            Button("Delete", role: .destructive) { delete(targets(for: item)) }
                        }
                }
                .onMove { offsets, destination in
                    perform { try service.move(fromOffsets: offsets, toOffset: destination, shown: shown, in: project) }
                }
            }
            .listStyle(.inset)
            .onDeleteCommand { delete(items.filter { selection.contains($0.id) }) }
            .overlay {
                if items.isEmpty {
                    ContentUnavailableView {
                        Label("No Items", systemImage: "checklist")
                    } description: {
                        Text("Things to check or do for this project, such as researching paint or aftermarket.")
                    }
                } else if shown.isEmpty {
                    ContentUnavailableView {
                        Label("All Done", systemImage: "checkmark.circle")
                    } description: {
                        Text("Every item is ticked. Turn off Hide Ticked to see them.")
                    }
                }
            }
            Divider()
            TextField("Add an Item", text: $newText)
                .textFieldStyle(.roundedBorder)
                .focused($isAdding)
                .onSubmit(add)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            HStack {
                Toggle("Hide Ticked", isOn: $hidesTicked)
                    .toggleStyle(.checkbox)
                    .help("Hide the items you've ticked off")
                Spacer()
                if !items.isEmpty {
                    Text("\(items.count { $0.isDone }) of \(items.count) done")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .font(.callout)
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
        }
        .navigationTitle("Checklist")
        .errorAlert(message: $errorMessage)
    }

    /// The whole selection when the item is part of it, otherwise just the item.
    private func targets(for item: ChecklistItem) -> [ChecklistItem] {
        selection.contains(item.id) ? items.filter { selection.contains($0.id) } : [item]
    }

    /// Adds the typed item and keeps the field ready for the next.
    private func add() {
        perform { try service.add(newText, to: project) }
        newText = ""
        isAdding = true
    }

    private func setDone(_ isDone: Bool, on item: ChecklistItem) {
        perform { try service.setDone(isDone, on: item) }
    }

    private func setText(_ text: String, on item: ChecklistItem) {
        perform { try service.setText(text, on: item) }
    }

    private func delete(_ chosen: [ChecklistItem]) {
        selection.subtract(chosen.map(\.id))
        perform { try service.delete(chosen) }
    }

    private func perform(_ change: () throws -> Void) {
        do {
            try change()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// One item: its tick box and its text, edited in place. Ticked items are
/// struck through and dimmed.
private struct ChecklistRow: View {
    let item: ChecklistItem
    let onDone: (Bool) -> Void
    let onText: (String) -> Void

    @State private var text = ""
    @FocusState private var isEditing: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Toggle(isOn: Binding(get: { item.isDone }, set: { onDone($0) })) {
                Text(item.text)
            }
            .toggleStyle(.checkbox)
            .labelsHidden()
            TextField("Item", text: $text, axis: .vertical)
                .textFieldStyle(.plain)
                .strikethrough(item.isDone)
                .foregroundStyle(item.isDone ? .secondary : .primary)
                .focused($isEditing)
                .onSubmit(commit)
                .onChange(of: isEditing) { _, editing in
                    if !editing { commit() }
                }
        }
        .padding(.vertical, 2)
        .onChange(of: item.text, initial: true) { _, newValue in
            if !isEditing { text = newValue }
        }
    }

    /// Saves the edited text; clearing it deletes the item.
    private func commit() {
        if text != item.text { onText(text) }
    }
}

/// The toolbar button that shows and hides the checklist, with how many
/// items are still to do.
struct ChecklistToolbarButton: View {
    @Binding var isShown: Bool
    @Query private var items: [ChecklistItem]

    init(project: Project, isShown: Binding<Bool>) {
        _isShown = isShown
        let projectID = project.id
        _items = Query(filter: #Predicate<ChecklistItem> { $0.project?.id == projectID && !$0.isDone })
    }

    var body: some View {
        Button {
            isShown.toggle()
        } label: {
            Label {
                Text("Checklist")
            } icon: {
                Image(systemName: "checklist")
            }
            .labelStyle(.iconOnly)
            .overlay(alignment: .topTrailing) {
                if !items.isEmpty {
                    Text(items.count, format: .number)
                        .font(.caption2.weight(.semibold))
                        .monospacedDigit()
                        .padding(.horizontal, 4)
                        .background(Color.accentColor, in: Capsule())
                        .foregroundStyle(.white)
                        .offset(x: 8, y: -6)
                        .allowsHitTesting(false)
                }
            }
        }
        .help(isShown ? "Hide Checklist (⇧⌘K)" : "Show Checklist (⇧⌘K)")
        .accessibilityLabel(items.isEmpty ? Text("Checklist") : Text("Checklist, \(items.count) to do"))
    }
}
