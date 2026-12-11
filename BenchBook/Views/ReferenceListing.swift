import BenchBookModel
import Foundation

/// A project's references as the References section shows them: worked
/// out once each time the view updates, then shared by the filter bar,
/// the grid and every tile.
struct ReferenceListing {
    /// Those matching the filter, newest first.
    let visible: [Reference]
    /// Types present in the project, in a fixed order.
    let kindCounts: [(kind: ReferenceKind, count: Int)]
    let tagUsage: [TagUsage]

    init(_ references: [Reference], filter: ReferenceFilter) {
        visible = filter.isActive ? references.filter(filter.matches) : references
        let counts = Dictionary(grouping: references.compactMap(\.kind), by: { $0 }).mapValues(\.count)
        kindCounts = ReferenceKind.allCases.compactMap { kind in counts[kind].map { (kind, $0) } }
        tagUsage = TagUsage.summarize(references)
    }

    /// The selected ones, in grid order.
    func selected(_ ids: Set<UUID>) -> [Reference] {
        ids.isEmpty ? [] : visible.filter { ids.contains($0.id) }
    }
}
