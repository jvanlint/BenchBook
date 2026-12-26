import BenchBookCore
import BenchBookModel
import BenchBookServices
import OSLog
import SwiftUI
import UniformTypeIdentifiers

/// What a reference tile accepts. A tag from the sidebar tags it (the caller
/// decides whether that's the whole selection). Tiles dragged from the grid
/// land beside it (#116): before it over its left half, after it over its
/// right half. One drop handler takes both, as two on one view don't mix.
struct ReferenceTileDrop: ViewModifier {
    let referenceID: UUID
    @Binding var tagTargetID: UUID?
    @Binding var reorderTarget: ReferenceOrder.Placement?
    let onTags: ([TagDragItem]) -> Bool
    let onReferences: ([UUID], ReferenceOrder.Placement) -> Void

    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .onDrop(of: [.benchBookTag, .benchBookReferences], delegate: Delegate(
                referenceID: referenceID, width: width, tagTargetID: $tagTargetID, reorderTarget: $reorderTarget,
                onTags: onTags, onReferences: onReferences
            ))
    }

    private struct Delegate: DropDelegate {
        let referenceID: UUID
        let width: CGFloat
        @Binding var tagTargetID: UUID?
        @Binding var reorderTarget: ReferenceOrder.Placement?
        let onTags: ([TagDragItem]) -> Bool
        let onReferences: ([UUID], ReferenceOrder.Placement) -> Void

        func validateDrop(info: DropInfo) -> Bool {
            Logger.capture.notice("SORTDEBUG validate refs=\(info.hasItemsConforming(to: [.benchBookReferences]), privacy: .public) tag=\(info.hasItemsConforming(to: [.benchBookTag]), privacy: .public)")
            return info.hasItemsConforming(to: [.benchBookTag, .benchBookReferences])
        }

        func dropEntered(info: DropInfo) {
            Logger.capture.notice("SORTDEBUG entered \(referenceID, privacy: .public) width=\(width, privacy: .public)")
            show(info)
        }

        func dropUpdated(info: DropInfo) -> DropProposal? {
            show(info)
            // `.draggable` offers only copy: asking for move would refuse the drop.
            return DropProposal(operation: .copy)
        }

        func dropExited(info: DropInfo) {
            clear()
        }

        func performDrop(info: DropInfo) -> Bool {
            let placement = placement(info)
            Logger.capture.notice("SORTDEBUG perform \(String(describing: placement), privacy: .public) refs=\(isReferences(info), privacy: .public)")
            clear()
            if isReferences(info) {
                guard let provider = info.itemProviders(for: [.benchBookReferences]).first else { return false }
                let onReferences = onReferences
                Task { @MainActor in
                    guard let item: ReferencesDragItem = await Self.load(from: provider, type: .benchBookReferences)
                    else { return }
                    Logger.capture.notice("SORTDEBUG loaded \(item.referenceIDs.count, privacy: .public) ids")
                    onReferences(item.referenceIDs, placement)
                }
            } else {
                let providers = info.itemProviders(for: [.benchBookTag])
                guard !providers.isEmpty else { return false }
                let onTags = onTags
                Task { @MainActor in
                    var items: [TagDragItem] = []
                    for provider in providers {
                        if let item: TagDragItem = await Self.load(from: provider, type: .benchBookTag) { items.append(item) }
                    }
                    if !items.isEmpty { _ = onTags(items) }
                }
            }
            return true
        }

        private func isReferences(_ info: DropInfo) -> Bool {
            info.hasItemsConforming(to: [.benchBookReferences])
        }

        private func placement(_ info: DropInfo) -> ReferenceOrder.Placement {
            info.location.x > width / 2 ? .after(referenceID) : .before(referenceID)
        }

        private func show(_ info: DropInfo) {
            if isReferences(info) {
                let placement = placement(info)
                if reorderTarget != placement { reorderTarget = placement }
            } else if tagTargetID != referenceID {
                tagTargetID = referenceID
            }
        }

        private func clear() {
            if tagTargetID == referenceID { tagTargetID = nil }
            if reorderTarget?.target == referenceID { reorderTarget = nil }
        }

        /// The dragged item, loaded asynchronously: the grid supplies it lazily.
        private static func load<Item: Decodable>(from provider: NSItemProvider, type: UTType) async -> Item? {
            let data: Data? = await withCheckedContinuation { continuation in
                _ = provider.loadDataRepresentation(forTypeIdentifier: type.identifier) { data, _ in
                    continuation.resume(returning: data)
                }
            }
            guard let data, let item = try? JSONDecoder().decode(Item.self, from: data) else {
                Logger.capture.error("Couldn't read what was dropped on a reference")
                return nil
            }
            return item
        }
    }
}

/// Name, Date Added or Custom, then the direction: the References tab's
/// Sort menu and View › Sort By (#116).
struct ReferenceSortPicker: View {
    @Bindable var workspace: WorkspaceModel

    var body: some View {
        Picker("Sort By", selection: $workspace.referenceSort) {
            ForEach(ReferenceSort.allCases, id: \.self) { sort in
                Text(sort.displayName).tag(sort)
            }
        }
        .pickerStyle(.inline)
        .labelsHidden()
        Picker("Order", selection: $workspace.referencesAscending) {
            Text("Ascending").tag(true)
            Text("Descending").tag(false)
        }
        .pickerStyle(.inline)
        .labelsHidden()
        // A custom order has no direction.
        .disabled(!workspace.referenceSort.hasDirection)
    }
}
