import BenchBookCore
import Foundation

/// Where a build stands. Stored as `Project.statusRaw`.
public nonisolated enum ProjectStatus: String, CaseIterable, Identifiable, Sendable {
    case researching
    case inProgress
    case paused
    case completed

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .researching: String(localized: "Researching", bundle: #bundle)
        case .inProgress: String(localized: "In Progress", bundle: #bundle)
        case .paused: String(localized: "Paused", bundle: #bundle)
        case .completed: String(localized: "Completed", bundle: #bundle)
        }
    }

    public var systemImage: String {
        switch self {
        case .researching: "magnifyingglass"
        case .inProgress: "hammer"
        case .paused: "pause.circle"
        case .completed: "checkmark.circle"
        }
    }
}

/// Which projects the sidebar lists: all of them, or one status.
public nonisolated enum ProjectStatusFilter: Hashable, Sendable {
    case all
    case status(ProjectStatus)

    /// For `@AppStorage`: "all" or a status's raw value.
    public init(storageValue: String) {
        self = ProjectStatus(rawValue: storageValue).map(Self.status) ?? .all
    }

    public var storageValue: String {
        switch self {
        case .all: "all"
        case .status(let status): status.rawValue
        }
    }

    public func includes(_ status: ProjectStatus) -> Bool {
        switch self {
        case .all: true
        case .status(let wanted): status == wanted
        }
    }
}

extension Project {
    /// What deleting this project removes, for the confirmation, e.g.
    /// "12 references, 3 image notes, 8 paints from its paint list,
    /// 2 aftermarket parts and 5 build photos". Empty when the project holds nothing.
    public var deletionSummary: String {
        let noteCount = references.reduce(0) { $0 + $1.sortedImageNotes.count }
        let markupCount = references.reduce(0) { $0 + ($1.kind == .image ? 0 : $1.markups.count) }
        let parts = [
            references.isEmpty ? nil : String(localized: "\(references.count) references", bundle: #bundle),
            noteCount == 0 ? nil : String(localized: "\(noteCount) image notes", bundle: #bundle),
            markupCount == 0 ? nil : String(localized: "\(markupCount) PDF markups", bundle: #bundle),
            paintRequirements.isEmpty ? nil : String(localized: "\(paintRequirements.count) paints from its paint list", bundle: #bundle),
            aftermarketItems.isEmpty ? nil : String(localized: "\(aftermarketItems.count) aftermarket parts", bundle: #bundle),
            buildPhotos.isEmpty ? nil : String(localized: "\(buildPhotos.count) build photos", bundle: #bundle),
        ].compactMap { $0 }
        return parts.formatted(.list(type: .and))
    }

    /// A short line such as "Tamiya · 1:48 · F-16CJ Block 50" for a project
    /// with one kit, or "2 kits · F-16CJ Block 50", skipping blank fields.
    public var summary: String {
        let kitPart: [String] = switch kits.count {
        case 0: []
        case 1: [kits[0].brand, kits[0].scale ?? ""]
        default: [String(localized: "\(kits.count) kits", bundle: #bundle)]
        }
        return (kitPart + [subject])
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    /// The project's kits in the order they were added.
    public var sortedKits: [Kit] {
        kits.sorted { $0.createdAt == $1.createdAt ? $0.id.uuidString < $1.id.uuidString : $0.createdAt < $1.createdAt }
    }

    /// Projects without a stored status, such as those from before statuses
    /// existed, are Researching.
    public var status: ProjectStatus {
        statusRaw.flatMap(ProjectStatus.init) ?? .researching
    }
}
