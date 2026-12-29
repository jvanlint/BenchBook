import BenchBookModel
import BenchBookServices
import BenchBookUI
import SwiftData
import SwiftUI

/// A project's checklist: tick items off, add, rename, reorder and delete.
struct ChecklistView: View {
    let project: Project

    @Environment(\.modelContext) private var modelContext
    @Environment(\.libraryChanges) private var changes
    @State private var newText = ""
    @State private var errorMessage: String?
    @FocusState private var isAdding: Bool

    private var service: ChecklistService { ChecklistService(context: modelContext) }

    var body: some View {
        _ = changes?.generation
        let items = project.sortedChecklist
        return List {
            Section {
                ForEach(items) { item in
                    ChecklistRow(item: item) { done in
                        perform { try service.setDone(done, on: item) }
                    } rename: { text in
                        perform { try service.setText(text, on: item) }
                    }
                }
                .onMove { offsets, destination in
                    perform { try service.move(fromOffsets: offsets, toOffset: destination, shown: items, in: project) }
                }
                .onDelete { offsets in
                    perform { try service.delete(offsets.map { items[$0] }) }
                }
                TextField("Add an item", text: $newText)
                    .focused($isAdding)
                    .submitLabel(.done)
                    .onSubmit(add)
            } footer: {
                if !items.isEmpty {
                    Text("\(project.openChecklistCount) of \(items.count) to do")
                }
            }
        }
        .navigationTitle("Checklist")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !items.isEmpty {
                EditButton()
            }
        }
        .alert("Couldn't Change the Checklist", isPresented: Binding($errorMessage)) {
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func add() {
        perform { _ = try service.add(newText, to: project) }
        newText = ""
        isAdding = true
    }

    private func perform(_ work: () throws -> Void) {
        do {
            try work()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// One checklist item: a tick box and its text, which can be edited in place.
private struct ChecklistRow: View {
    let item: ChecklistItem
    var setDone: (Bool) -> Void
    var rename: (String) -> Void

    @State private var text = ""

    var body: some View {
        HStack(spacing: 12) {
            Button {
                setDone(!item.isDone)
            } label: {
                Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(item.isDone ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.isDone ? "Mark as Not Done" : "Mark as Done")
            TextField("Item", text: $text, axis: .vertical)
                .strikethrough(item.isDone)
                .foregroundStyle(item.isDone ? .secondary : .primary)
                .onSubmit { commit() }
                .onChange(of: text) { _, newValue in
                    if newValue.contains("\n") {
                        text = newValue.replacingOccurrences(of: "\n", with: "")
                        commit()
                    }
                }
        }
        .onAppear { text = item.text }
        .onChange(of: item.text) { _, newValue in text = newValue }
    }

    private func commit() {
        if text != item.text { rename(text) }
    }
}
