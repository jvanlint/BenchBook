import BenchBookCore
import BenchBookModel
import Foundation
import SwiftData

/// Editable copy of a Project's fields. Forms edit a draft, so nothing touches
/// the store until the user saves.
public struct ProjectDraft: Equatable, Sendable {
    public var name = ""
    public var subject = ""
    public var markingsScheme = ""
    public var notes = ""
    public var status = ProjectStatus.researching

    public init() {}

    public init(project: Project) {
        name = project.name
        subject = project.subject
        markingsScheme = project.markingsScheme ?? ""
        notes = project.notes ?? ""
        status = project.status
    }

    public var hasValidName: Bool {
        !name.trimmed.isEmpty
    }
}

public enum ProjectServiceError: LocalizedError {
    case blankName

    public var errorDescription: String? {
        switch self {
        case .blankName:
            "A project needs a name."
        }
    }
}

/// Owns Project validation and saves, so views don't duplicate these rules.
public struct ProjectService {
    public let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    /// A new project using `kits` from the catalogue. A kit in another
    /// project moves to this one.
    @discardableResult
    public func createProject(from draft: ProjectDraft, kits: [Kit] = []) throws -> Project {
        guard draft.hasValidName else { throw ProjectServiceError.blankName }

        let project = Project(name: draft.name.trimmed)
        apply(draft, to: project)
        context.insert(project)
        for kit in kits {
            if let previous = kit.project { previous.updatedAt = .now }
            kit.project = project
            kit.follow(project.status)
        }
        try context.saveOrRollback()
        return project
    }

    public func update(_ project: Project, from draft: ProjectDraft) throws {
        guard draft.hasValidName else { throw ProjectServiceError.blankName }
        guard draft != ProjectDraft(project: project) else { return }

        let statusChanged = draft.status != project.status
        apply(draft, to: project)
        if statusChanged { kitsFollow(project) }
        project.updatedAt = .now
        try context.saveOrRollback()
    }

    public func setStatus(_ status: ProjectStatus, for project: Project) throws {
        guard project.statusRaw != status.rawValue else { return }
        project.statusRaw = status.rawValue
        kitsFollow(project)
        project.updatedAt = .now
        try context.saveOrRollback()
    }

    /// Adds the project to Favourites, or takes it out. A favourite is the
    /// user's own marker, not work on the build, so `updatedAt` stays as it
    /// was and the project doesn't move up when sorted by Last Updated.
    public func setFavorite(_ isFavorite: Bool, for project: Project) throws {
        guard project.isFavorite != isFavorite else { return }
        project.isFavorite = isFavorite
        try context.saveOrRollback(touchingProjects: false)
    }

    // MARK: Sorting references (#116)

    /// Sorts the project's References tab, in that sort's own direction.
    /// Like a favourite, it's arranging, not work on the build, so no
    /// `updatedAt` changes.
    public func setReferenceSort(_ sort: ReferenceSort, for project: Project) throws {
        guard project.referenceSort != sort else { return }
        project.referenceSort = sort
        project.referenceSortAscending = nil
        try context.saveOrRollback(touchingProjects: false)
    }

    /// Name A to Z or Z to A, Date Added oldest or newest first.
    public func setReferencesAscending(_ ascending: Bool, for project: Project) throws {
        guard project.referencesAscending != ascending else { return }
        project.referenceSortAscending = ascending == project.referenceSort.defaultAscending ? nil : ascending
        try context.saveOrRollback(touchingProjects: false)
    }

    /// Makes `order` the project's custom order and sorts by it. References
    /// the order leaves out follow, in their current custom order. Only
    /// references whose place changes are written.
    public func arrangeReferences(of project: Project, in order: [UUID]) throws {
        let byID = Dictionary(project.references.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var arranged = order.compactMap { byID[$0] }
        let listed = Set(arranged.map(\.id))
        arranged += ReferenceOrder.sorted(project.references.filter { !listed.contains($0.id) }, by: .custom, ascending: true)
        for (index, reference) in arranged.enumerated() where reference.sortIndex != index {
            reference.sortIndex = index
        }
        project.referenceSort = .custom
        project.referenceSortAscending = nil
        try context.saveOrRollback(touchingProjects: false)
    }

    /// In Progress makes the project's BNIB and Opened kits and aftermarket
    /// parts WIP; Completed makes them Built (`Kit.follow`).
    private func kitsFollow(_ project: Project) {
        for kit in project.kits { kit.follow(project.status) }
        for item in project.aftermarketItems { item.follow(project.status) }
    }

    /// Deletes the project with its references, image notes and paint list,
    /// then any stored files nothing else uses. Catalogue paints, ownership,
    /// tags, kits and aftermarket parts are kept.
    public func delete(_ project: Project, library: AssetLibrary) throws {
        let assets = project.references.compactMap(\.asset) + project.buildPhotos.compactMap(\.asset)
        let posters = project.references.map { library.posterURL(referenceID: $0.id) }
        context.delete(project)
        try context.saveOrRollback()

        for poster in posters {
            try? FileManager.default.removeItem(at: poster)
        }
        try AssetCleanup(context: context, library: library).removeIfUnused(assets)
    }

    private func apply(_ draft: ProjectDraft, to project: Project) {
        project.name = draft.name.trimmed
        project.subject = draft.subject.trimmed
        project.markingsScheme = draft.markingsScheme.trimmedOrNil
        project.notes = draft.notes.trimmedOrNil
        project.statusRaw = draft.status.rawValue
    }

}
