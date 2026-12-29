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
                Section("Notes") { Text(notes) }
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
                Section("Notes") { Text(notes) }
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
