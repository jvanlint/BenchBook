import BenchBookCore
import BenchBookModel
import SwiftUI

/// Chooses build photos or reference images to add to an entry sheet.
struct EntrySheetPicker: View {
    enum Kind: String, Identifiable {
        case buildPhotos, references
        var id: Self { self }
    }

    let kind: Kind
    let sheet: EntrySheet
    let project: Project
    let onAdd: ([BuildPhoto], [Reference]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selection: Set<UUID> = []

    private struct Choice: Identifiable {
        let id: UUID
        let asset: ManagedAsset?
        let title: String
        let isOnSheet: Bool
    }

    private var choices: [Choice] {
        switch kind {
        case .buildPhotos:
            let onSheet = Set(sheet.photoItems.compactMap { $0.buildPhoto?.id })
            return project.sortedBuildPhotos.map {
                Choice(id: $0.id, asset: $0.asset, title: $0.displayTitle, isOnSheet: onSheet.contains($0.id))
            }
        case .references:
            let onSheet = Set(sheet.referenceItems.compactMap { $0.reference?.id })
            return project.references.filter { EntrySheetRules.canShow($0) }
                .sorted { $0.capturedAt > $1.capturedAt }
                .map { Choice(id: $0.id, asset: $0.asset, title: $0.displayTitle, isOnSheet: onSheet.contains($0.id)) }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(kind == .buildPhotos ? "Add Build Photos" : "Add Reference Images")
                .font(.headline)
                .padding()
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 12)], spacing: 12) {
                    ForEach(choices) { choice in
                        tile(choice)
                    }
                }
                .padding()
            }
            .frame(minHeight: 320)
            Divider()
            HStack {
                Text(selection.isEmpty ? "Choose one or more." : "\(selection.count) chosen")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Add") { add() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(selection.isEmpty)
            }
            .padding()
        }
        .frame(minWidth: 560, idealWidth: 640, minHeight: 440)
    }

    private func tile(_ choice: Choice) -> some View {
        let isSelected = selection.contains(choice.id)
        return Button {
            if isSelected { selection.remove(choice.id) } else { selection.insert(choice.id) }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                EntrySheetThumbnail(asset: choice.asset)
                    .frame(height: 96)
                    .overlay(alignment: .topTrailing) {
                        if isSelected || choice.isOnSheet {
                            Image(systemName: "checkmark.circle.fill")
                                .symbolRenderingMode(.multicolor)
                                .font(.title3)
                                .padding(4)
                        }
                    }
                Text(choice.title)
                    .font(.caption)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(6)
            .background(isSelected ? Color(nsColor: .selectedContentBackgroundColor).opacity(0.25) : .clear,
                        in: RoundedRectangle(cornerRadius: 8))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .disabled(choice.isOnSheet)
        .help(choice.isOnSheet ? String(localized: "Already on the entry sheet") : choice.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func add() {
        switch kind {
        case .buildPhotos:
            onAdd(project.sortedBuildPhotos.filter { selection.contains($0.id) }, [])
        case .references:
            onAdd([], project.references.filter { selection.contains($0.id) }.sorted { $0.capturedAt > $1.capturedAt })
        }
        dismiss()
    }
}
