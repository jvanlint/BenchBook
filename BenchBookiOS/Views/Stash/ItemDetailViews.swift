import BenchBookCore
import BenchBookModel
import BenchBookServices
import BenchBookUI
import SwiftData
import SwiftUI

/// A kit: its box art and details. Its status and whether it's owned can be
/// changed here; everything else is edited on the Mac.
struct KitDetailView: View {
    let kit: Kit

    @Environment(\.modelContext) private var modelContext
    @Environment(\.assetLibrary) private var assetLibrary
    @Environment(\.libraryChanges) private var changes
    @State private var errorMessage: String?

    private var service: KitService { KitService(context: modelContext, library: assetLibrary) }

    var body: some View {
        _ = changes?.generation
        return List {
            if kit.picture != nil {
                Section {
                    AssetThumbnailImage(asset: kit.picture, contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: 260)
                        .listRowInsets(EdgeInsets())
                }
            }
            Section {
                LabeledContent("Brand", value: kit.brand)
                if let scale = kit.scale?.trimmedOrNil { LabeledContent("Scale", value: scale) }
                if let number = kit.number?.trimmedOrNil { LabeledContent("Number", value: number) }
                if let project = kit.project { LabeledContent("Project", value: project.name) }
                LabeledContent("Rating") { StarRatingLabel(stars: kit.stars) }
                if let link = kit.link { Link("Open Link", destination: link) }
            }
            Section {
                Toggle("Owned", isOn: Binding(get: { kit.isOwned }, set: { owned in
                    perform { owned ? try service.markBought([kit]) : try service.setOwned(false, for: [kit]) }
                }))
                if kit.isOwned {
                    Picker("Status", selection: Binding(get: { kit.status }, set: { status in
                        perform { try service.setStatus(status, for: [kit]) }
                    })) {
                        ForEach(KitStatus.allCases) { status in
                            Text(status.longName).tag(status)
                        }
                    }
                }
            }
            if let notes = kit.notes?.trimmedOrNil {
                Section("Notes") { MarkdownNotesView(notes).padding(.vertical, 4) }
            }
        }
        .navigationTitle(kit.name.isEmpty ? kit.brand : kit.name)
        .navigationBarTitleDisplayMode(.inline)
        .alert("Couldn't Change the Kit", isPresented: Binding($errorMessage)) {
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func perform(_ work: () throws -> Void) {
        do { try work() } catch { errorMessage = error.localizedDescription }
    }
}

/// An aftermarket part, as a kit.
struct PartDetailView: View {
    let item: AftermarketItem

    @Environment(\.modelContext) private var modelContext
    @Environment(\.assetLibrary) private var assetLibrary
    @Environment(\.libraryChanges) private var changes
    @State private var errorMessage: String?

    private var service: AftermarketService { AftermarketService(context: modelContext, library: assetLibrary) }

    var body: some View {
        _ = changes?.generation
        return List {
            if item.imageAsset != nil {
                Section {
                    AssetThumbnailImage(asset: item.imageAsset, contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: 260)
                        .listRowInsets(EdgeInsets())
                }
            }
            Section {
                if !item.manufacturer.isEmpty { LabeledContent("Manufacturer", value: item.manufacturer) }
                if let number = item.productNumber?.trimmedOrNil { LabeledContent("Number", value: number) }
                LabeledContent("Type", value: item.typeName)
                if !item.materialName.isEmpty { LabeledContent("Material", value: item.materialName) }
                if let scale = item.scale?.trimmedOrNil { LabeledContent("Scale", value: scale) }
                if let fits = item.fits?.trimmedOrNil { LabeledContent("Fits", value: fits) }
                if let project = item.project { LabeledContent("Project", value: project.name) }
                LabeledContent("Rating") { StarRatingLabel(stars: item.stars) }
            }
            Section {
                Toggle("Owned", isOn: Binding(get: { item.isOwned }, set: { owned in
                    perform { owned ? try service.markBought([item]) : try service.setOwned(false, for: [item]) }
                }))
                if item.isOwned {
                    Picker("Status", selection: Binding(get: { item.status }, set: { status in
                        perform { try service.setStatus(status, for: [item]) }
                    })) {
                        ForEach(KitStatus.allCases) { status in
                            Text(status.longName).tag(status)
                        }
                    }
                }
            }
            if let notes = item.notes?.trimmedOrNil {
                Section("Notes") { MarkdownNotesView(notes).padding(.vertical, 4) }
            }
        }
        .navigationTitle(item.productName)
        .navigationBarTitleDisplayMode(.inline)
        .alert("Couldn't Change the Part", isPresented: Binding($errorMessage)) {
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func perform(_ work: () throws -> Void) {
        do { try work() } catch { errorMessage = error.localizedDescription }
    }
}

/// A paint or a custom mix: its swatch and details, a mix's recipe, the
/// mixes and projects that use it, and its notes. Whether it's owned can be
/// changed here; everything else is edited on the Mac.
struct PaintDetailView: View {
    let paint: Paint

    @Environment(\.modelContext) private var modelContext
    @Environment(\.libraryChanges) private var changes
    @State private var errorMessage: String?

    var body: some View {
        _ = changes?.generation
        let uses = paint.projectSelections
            .filter { $0.project != nil }
            .sorted { ($0.project?.name ?? "").localizedStandardCompare($1.project?.name ?? "") == .orderedAscending }
        return List {
            Section {
                header
            }
            Section {
                if !paint.brand.isEmpty { LabeledContent("Brand", value: paint.brand) }
                if !paint.range.isEmpty { LabeledContent("Range", value: paint.range) }
                if let code = paint.code.trimmedOrNil { LabeledContent("Code", value: code) }
                if let name = paint.name.trimmedOrNil { LabeledContent("Name", value: name) }
                if let type = paint.type { LabeledContent("Type", value: type.displayName) }
                if !paint.standardText.isEmpty { LabeledContent("Standard", value: paint.standardText) }
                if let match = paint.match { LabeledContent("Match", value: match.displayName) }
            }
            Section {
                if paint.isMix {
                    // A mix is owned when you own every paint in its recipe.
                    LabeledContent("Owned", value: paint.isOwned ? String(localized: "Yes") : String(localized: "No"))
                } else {
                    Toggle("Owned", isOn: Binding(get: { paint.isOwned }, set: { owned in
                        do {
                            try PaintService(context: modelContext).setOwned(owned, for: paint)
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }))
                }
            } footer: {
                if paint.isMix { Text(MixOwnership.help(for: paint)) }
            }
            if paint.isMix {
                Section("Recipe") {
                    if paint.sortedRecipe.isEmpty {
                        Text("No recipe yet")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(paint.sortedRecipe) { part in
                        if let ingredient = part.paint {
                            NavigationLink {
                                PaintDetailView(paint: ingredient)
                            } label: {
                                RecipeRow(parts: part.parts, paint: ingredient)
                            }
                        }
                    }
                }
            }
            if !paint.mixesUsingPaint.isEmpty {
                Section("Used in Mixes") {
                    ForEach(paint.mixesUsingPaint) { mix in
                        NavigationLink {
                            PaintDetailView(paint: mix)
                        } label: {
                            PaintRow(paint: mix)
                        }
                    }
                }
            }
            if !uses.isEmpty {
                Section("Projects") {
                    ForEach(uses) { use in
                        if let project = use.project {
                            NavigationLink {
                                ProjectDetailView(project: project)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(project.name)
                                    if let usedFor = use.usedFor?.trimmedOrNil {
                                        Text(usedFor)
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            if let notes = paint.notes?.trimmedOrNil {
                Section("Notes") { MarkdownNotesView(notes).padding(.vertical, 4) }
            }
        }
        .navigationTitle(paint.shortName)
        .navigationBarTitleDisplayMode(.inline)
        .alert("Couldn't Change the Paint", isPresented: Binding($errorMessage)) {
        } message: {
            Text(errorMessage ?? "")
        }
    }

    /// The swatch, large, with the paint's name and what it is.
    private var header: some View {
        HStack(spacing: 16) {
            PaintSwatch(hex: paint.swatchHex, isClear: paint.isClear, size: 72)
            VStack(alignment: .leading, spacing: 4) {
                Text(paint.displayName)
                    .font(.title3.weight(.semibold))
                if paint.isMix {
                    Label("Custom Mix", systemImage: "flask")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else if !paint.secondaryLine.isEmpty {
                    Text(paint.secondaryLine)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

/// One line of a mix's recipe: the paint's swatch, how many parts, and
/// whether you own it.
private struct RecipeRow: View {
    let parts: Double
    let paint: Paint

    var body: some View {
        HStack(spacing: 12) {
            PaintSwatch(hex: paint.swatchHex, isClear: paint.isClear, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(MixAmount.line(parts: parts, paint: paint.shortName))
                    .font(.body.weight(.medium))
                Text([paint.brand, paint.name].filter { !$0.isEmpty }.joined(separator: " "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if paint.isOwned {
                Text("Owned")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            } else {
                Image(systemName: "cart")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("To Buy")
            }
        }
    }
}
