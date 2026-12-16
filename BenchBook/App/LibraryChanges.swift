import BenchBookServices
import Foundation
import SwiftData

/// Counts the library's saves. Windows that look their records up by ID,
/// such as the image and PDF viewers and the comparison window, read
/// `generation` so they redraw and look again after any save, including one
/// that deletes what they show. Nothing has to tell them about a deletion.
@Observable
final class LibraryChanges {
    private(set) var generation = 0

    @ObservationIgnored private var saveObserver: LibrarySaveObserver?

    /// Counts the saves of the library in `container`, not of any other.
    init(container: ModelContainer) {
        saveObserver = LibrarySaveObserver(container: container) { [weak self] _ in
            self?.generation += 1
        }
    }
}
