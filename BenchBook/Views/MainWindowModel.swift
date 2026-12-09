import Foundation

/// Somewhere the main window can show: a sidebar item, optionally with one
/// record in it to reveal (scrolled to and selected).
enum Destination: Equatable {
    case project(UUID)
    case reference(UUID, project: UUID)
    case buildPhoto(UUID, project: UUID)
    case aftermarketItem(UUID, project: UUID)
    case kit(UUID)
    case paint(UUID)
    case tag(UUID)

    /// The sidebar item that shows it.
    var sidebarItem: SidebarItem {
        switch self {
        case .project(let id), .reference(_, let id), .buildPhoto(_, let id), .aftermarketItem(_, let id): .project(id)
        case .kit: .kits
        case .paint: .paints
        case .tag(let id): .tag(id)
        }
    }

    /// A reference, in the project that holds it. Nil when it has none.
    static func reference(_ reference: Reference) -> Destination? {
        reference.project.map { .reference(reference.id, project: $0.id) }
    }

    static func buildPhoto(_ photo: BuildPhoto) -> Destination? {
        photo.project.map { .buildPhoto(photo.id, project: $0.id) }
    }

    static func aftermarketItem(_ item: AftermarketItem) -> Destination? {
        item.project.map { .aftermarketItem(item.id, project: $0.id) }
    }
}

/// Where one main window is: what the sidebar has selected, the search,
/// the record waiting to be revealed and the project editor. Screens call
/// `show(_:)` to go somewhere instead of each passing a closure back up.
@Observable
final class MainWindowModel {
    var selection: SidebarItem?
    var searchText = ""
    var searchTokens: [SearchTagToken] = []
    /// The project editor sheet, when it's showing.
    var editorRequest: ProjectEditorRequest?
    /// Where `show(_:)` went last, until the screen showing it has revealed its record.
    private(set) var pending: Destination?

    /// Leaves search, selects the sidebar item, and asks its screen to
    /// reveal the record.
    func show(_ destination: Destination?) {
        guard let destination else { return }
        endSearch()
        selection = destination.sidebarItem
        pending = destination
    }

    func endSearch() {
        searchText = ""
        searchTokens = []
    }

    // MARK: Records to reveal
    //
    // Each screen takes a binding to the record it should reveal, and sets
    // it to nil once shown, which clears the pending destination.

    var revealReferenceID: UUID? {
        get { if case .reference(let id, _) = pending { id } else { nil } }
        set { if newValue == nil, revealReferenceID != nil { pending = nil } }
    }

    var revealBuildPhotoID: UUID? {
        get { if case .buildPhoto(let id, _) = pending { id } else { nil } }
        set { if newValue == nil, revealBuildPhotoID != nil { pending = nil } }
    }

    var revealAftermarketID: UUID? {
        get { if case .aftermarketItem(let id, _) = pending { id } else { nil } }
        set { if newValue == nil, revealAftermarketID != nil { pending = nil } }
    }

    var revealKitID: UUID? {
        get { if case .kit(let id) = pending { id } else { nil } }
        set {
            if let newValue {
                // The Kits screen reveals a kit it has just added.
                pending = .kit(newValue)
            } else if revealKitID != nil {
                pending = nil
            }
        }
    }

    var revealPaintID: UUID? {
        get { if case .paint(let id) = pending { id } else { nil } }
        set { if newValue == nil, revealPaintID != nil { pending = nil } }
    }
}
