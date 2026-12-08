import Foundation
import SwiftData

/// Counts the library's saves. Windows that look their records up by ID,
/// such as the image and PDF viewers and the comparison window, read
/// `generation` so they redraw and look again after any save, including one
/// that deletes what they show. Nothing has to tell them about a deletion.
@Observable
final class LibraryChanges {
    private(set) var generation = 0

    /// Set once in `init` and read only in `deinit`, so it's never shared
    /// between threads.
    @ObservationIgnored private nonisolated(unsafe) var saveObserver: NSObjectProtocol?

    init() {
        saveObserver = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.generation += 1 }
        }
    }

    deinit {
        if let saveObserver { NotificationCenter.default.removeObserver(saveObserver) }
    }
}
