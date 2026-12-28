import Foundation

/// How a project's References tab is sorted (#116). Stored on the project.
public nonisolated enum ReferenceSort: String, CaseIterable, Sendable {
    case name
    case dateAdded
    /// The order set by dragging tiles. It has no direction.
    case custom

    public var displayName: String {
        switch self {
        case .name: String(localized: "Name", bundle: #bundle)
        case .dateAdded: String(localized: "Date Added", bundle: #bundle)
        case .custom: String(localized: "Custom Order", bundle: #bundle)
        }
    }

    /// The direction a sort starts in: names A to Z, dates newest first.
    public var defaultAscending: Bool {
        self == .name
    }

    public var hasDirection: Bool {
        self != .custom
    }
}

extension Project {
    /// How the References tab is sorted. Unknown values read as Date Added.
    public var referenceSort: ReferenceSort {
        get { referenceSortRaw.flatMap(ReferenceSort.init(rawValue:)) ?? .dateAdded }
        set { referenceSortRaw = newValue == .dateAdded ? nil : newValue.rawValue }
    }

    /// Whether the References tab runs A to Z or oldest first. Ignored by Custom.
    public var referencesAscending: Bool {
        referenceSortAscending ?? referenceSort.defaultAscending
    }
}

extension Reference {
    /// The project's references of the same kind as this one, in the
    /// References tab's sort order: what the viewers' Previous and Next
    /// step through. Just this one when it has no project.
    @MainActor public var projectSiblings: [Reference] {
        guard let project else { return [self] }
        return ReferenceOrder.sorted(
            project.references.filter { $0.kindRaw == kindRaw },
            by: project.referenceSort, ascending: project.referencesAscending
        )
    }
}

/// Puts references in a project's order. Pure, so the grid, tests and
/// anything else that lists references agree.
public enum ReferenceOrder {
    /// `references` in the order `sort` shows them. Ties, and references
    /// without a place in the custom order, go by date added, then id.
    public static func sorted(_ references: [Reference], by sort: ReferenceSort, ascending: Bool) -> [Reference] {
        func byDate(_ a: Reference, _ b: Reference) -> Bool {
            a.capturedAt != b.capturedAt ? a.capturedAt < b.capturedAt : a.id.uuidString < b.id.uuidString
        }
        switch sort {
        case .dateAdded:
            let oldestFirst = references.sorted(by: byDate)
            return ascending ? oldestFirst : oldestFirst.reversed()
        case .name:
            let aToZ = references.sorted { a, b in
                switch a.displayTitle.localizedStandardCompare(b.displayTitle) {
                case .orderedAscending: true
                case .orderedDescending: false
                case .orderedSame: byDate(a, b)
                }
            }
            return ascending ? aToZ : aToZ.reversed()
        case .custom:
            return references.sorted { a, b in
                switch (a.sortIndex, b.sortIndex) {
                case let (x?, y?) where x != y: x < y
                case (.some, nil): true
                case (nil, .some): false
                default: byDate(a, b)
                }
            }
        }
    }

    /// Where dragged tiles land, next to the tile they're dropped on.
    public enum Placement: Equatable, Sendable {
        case before(UUID)
        case after(UUID)

        /// The tile they're dropped on.
        public var target: UUID {
            switch self {
            case .before(let id), .after(let id): id
            }
        }
    }

    /// `order` with `moving` taken out and put back, in their current order,
    /// next to the target. Hidden references keep their places around it.
    /// Nil when nothing would change, or the target is one being moved.
    public static func moving(_ moving: [UUID], _ placement: Placement, in order: [UUID]) -> [UUID]? {
        let moved = Set(moving)
        let target = placement.target
        guard !moved.contains(target), order.contains(target) else { return nil }
        let block = order.filter(moved.contains)
        guard !block.isEmpty else { return nil }
        var rest = order.filter { !moved.contains($0) }
        guard let index = rest.firstIndex(of: target) else { return nil }
        if case .after = placement {
            rest.insert(contentsOf: block, at: index + 1)
        } else {
            rest.insert(contentsOf: block, at: index)
        }
        return rest == order ? nil : rest
    }

    /// Move to Start or Move to End: before the first, or after the last,
    /// of `visible` that isn't moving.
    public static func moving(_ moving: [UUID], toEnd: Bool, visible: [UUID], in order: [UUID]) -> [UUID]? {
        let moved = Set(moving)
        let others = visible.filter { !moved.contains($0) }
        guard let target = toEnd ? others.last : others.first else { return nil }
        return Self.moving(moving, toEnd ? .after(target) : .before(target), in: order)
    }
}
