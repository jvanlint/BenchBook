import BenchBookCore
import BenchBookModel
import BenchBookServices
import BenchBookUI
import SwiftData
import SwiftUI

/// The kits a project is built from.
struct ProjectKitsView: View {
    let project: Project

    @Environment(\.libraryChanges) private var changes

    var body: some View {
        _ = changes?.generation
        let kits = project.sortedKits
        return List(kits) { kit in
            NavigationLink {
                KitDetailView(kit: kit)
            } label: {
                KitRow(kit: kit, showsProject: false)
            }
        }
        .overlay {
            if kits.isEmpty {
                ContentUnavailableView("No Kits", systemImage: "shippingbox",
                                       description: Text("Add kits to this project in BenchBook on your Mac."))
            }
        }
        .navigationTitle("Kits")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The paints a project needs: each colour, the paint chosen for it, and
/// whether it's on the bench. Ticking marks the paint owned.
struct ProjectPaintsView: View {
    let project: Project

    @Environment(\.modelContext) private var modelContext
    @Environment(\.libraryChanges) private var changes
    @State private var errorMessage: String?

    var body: some View {
        _ = changes?.generation
        let rows = project.paintRequirements.sorted { $0.createdAt < $1.createdAt }
        return List(rows) { row in
            if let paint = row.selectedPaint {
                NavigationLink {
                    PaintDetailView(paint: paint)
                } label: {
                    rowContent(row)
                }
            } else {
                rowContent(row)
            }
        }
        .overlay {
            if rows.isEmpty {
                ContentUnavailableView("No Paints", systemImage: "paintpalette",
                                       description: Text("Add the colours this project needs in BenchBook on your Mac."))
            }
        }
        .navigationTitle("Paints")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Couldn't Change the Paint", isPresented: Binding($errorMessage)) {
        } message: {
            Text(errorMessage ?? "")
        }
    }
}

/// The aftermarket parts a project uses.
struct ProjectAftermarketView: View {
    let project: Project

    @Environment(\.libraryChanges) private var changes

    var body: some View {
        _ = changes?.generation
        let parts = project.aftermarketItems.sorted { $0.productName.localizedStandardCompare($1.productName) == .orderedAscending }
        return List(parts) { item in
            NavigationLink {
                PartDetailView(item: item)
            } label: {
                PartRow(item: item, showsProject: false)
            }
        }
        .overlay {
            if parts.isEmpty {
                ContentUnavailableView("No Aftermarket Parts", systemImage: "bolt",
                                       description: Text("Add aftermarket parts to this project in BenchBook on your Mac."))
            }
        }
        .navigationTitle("Aftermarket")
        .navigationBarTitleDisplayMode(.inline)
    }
}

extension ProjectPaintsView {
    /// A colour the project needs: its swatch, the paint chosen and what
    /// it's for, and a button to mark the paint owned or to buy.
    @ViewBuilder
    fileprivate func rowContent(_ row: ProjectPaint) -> some View {
        HStack(spacing: 12) {
            PaintSwatch(hex: row.selectedPaint?.swatchHex, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                if let paint = row.selectedPaint {
                    Text([paint.brand, paint.code, paint.name].filter { !$0.isEmpty }.joined(separator: " "))
                        .font(.body.weight(.medium))
                } else {
                    Text(row.standard?.trimmedOrNil ?? String(localized: "No paint chosen"))
                        .font(.body.weight(.medium))
                }
                let detail = [row.usedFor ?? "", row.selectedPaint == nil ? "" : row.standard ?? ""]
                    .filter { !$0.isEmpty }.joined(separator: " · ")
                if !detail.isEmpty {
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if let notes = row.notes?.trimmedOrNil {
                    Text(MarkdownNotes.attributed(notes))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            if let paint = row.selectedPaint, !paint.isMix {
                Button {
                    do {
                        try PaintService(context: modelContext).setOwned(!paint.isOwned, for: paint)
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                } label: {
                    Image(systemName: paint.isOwned ? "checkmark.circle.fill" : "cart")
                        .font(.title3)
                        .foregroundStyle(paint.isOwned ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.orange))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(paint.isOwned ? "Owned" : "To Buy")
                .accessibilityHint(paint.isOwned ? "Marks the paint as not owned" : "Marks the paint as owned")
            }
        }
    }
}
