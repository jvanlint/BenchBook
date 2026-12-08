import Foundation

/// Asks a viewer window to show one of its image notes or PDF markups,
/// e.g. from search. Keyed by the Reference or build photo the window shows;
/// the viewer clears the request once it has shown it. One per library,
/// passed through the environment.
@Observable
final class ViewerRequests {
    /// Image or build photo ID → note box to select.
    var noteToShow: [UUID: UUID] = [:]
    /// PDF reference ID → markup to select.
    var markupToShow: [UUID: UUID] = [:]
}
