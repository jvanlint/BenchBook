import BenchBookModel
import BenchBookServices
import SwiftUI

/// Either thing a reference tile accepts. One drop handler takes both, as a
/// second `dropDestination` on the same view hides the first.
enum ReferenceTileDropItem: Transferable {
    case tag(TagDragItem)
    case references(ReferencesDragItem)

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(importing: { (item: ReferencesDragItem) in ReferenceTileDropItem.references(item) })
        ProxyRepresentation(importing: { (item: TagDragItem) in ReferenceTileDropItem.tag(item) })
    }
}

/// What a reference tile accepts. A tag from the sidebar tags it (the caller
/// decides whether that's the whole selection). Tiles dragged from the grid
/// land beside it (#116): before it over its left half, after it over its
/// right half. Uses `dropDestination`, as the delegate-based `onDrop` never
/// hears drags of the grid's own tiles.
struct ReferenceTileDrop: ViewModifier {
    let referenceID: UUID
    @Binding var tagTargetID: UUID?
    @Binding var reorderTarget: ReferenceOrder.Placement?
    let onTags: ([TagDragItem]) -> Bool
    let onReferences: ([UUID], ReferenceOrder.Placement) -> Void
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        let measured = content.onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        if #available(macOS 26.0, *) {
            // The line follows the pointer from side to side while hovering.
            measured
                .dropDestination(for: ReferenceTileDropItem.self) { items, session in
                    clear()
                    drop(items, at: session.location)
                }
                .onDropSessionUpdated { session in
                    switch session.phase {
                    case .entering, .active:
                        show(placement(at: session.location), isTiles: session.localSession != nil)
                    default:
                        clear()
                    }
                }
        } else {
            // The side is only known on dropping: the line shows before the tile.
            measured.dropDestination(for: ReferenceTileDropItem.self) { items, location in
                clear()
                drop(items, at: location)
                return true
            } isTargeted: { targeted in
                if targeted { show(.before(referenceID), isTiles: true) } else { clear() }
            }
        }
    }

    private func drop(_ items: [ReferenceTileDropItem], at location: CGPoint) {
        var tags: [TagDragItem] = []
        var ids: [UUID] = []
        for item in items {
            switch item {
            case .tag(let tag): tags.append(tag)
            case .references(let references): ids += references.referenceIDs
            }
        }
        if !tags.isEmpty { _ = onTags(tags) }
        if !ids.isEmpty { onReferences(ids, placement(at: location)) }
    }

    private func placement(at location: CGPoint) -> ReferenceOrder.Placement {
        location.x > width / 2 ? .after(referenceID) : .before(referenceID)
    }

    /// The line beside the tile for dragged tiles; the tile's frame for a tag.
    private func show(_ placement: ReferenceOrder.Placement, isTiles: Bool) {
        if isTiles {
            if reorderTarget != placement { reorderTarget = placement }
        } else if tagTargetID != referenceID {
            tagTargetID = referenceID
        }
    }

    private func clear() {
        if reorderTarget?.target == referenceID { reorderTarget = nil }
        if tagTargetID == referenceID { tagTargetID = nil }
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
