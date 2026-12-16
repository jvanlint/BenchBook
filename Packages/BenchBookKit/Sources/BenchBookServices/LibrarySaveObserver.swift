import Foundation
import SwiftData

/// Calls `onSave` on the main actor each time a library saves, with what the
/// save changed (#92). Delivered as the save happens when it's made on the
/// main actor, as the library's are, so a search or a redraw straight after
/// a save sees it. Stops when released.
public final class LibrarySaveObserver {
    /// What one save changed, as `ModelContext.didSave` reports it.
    public struct Save: Sendable {
        public var inserted: [PersistentIdentifier] = []
        public var updated: [PersistentIdentifier] = []
        public var deleted: [PersistentIdentifier] = []
        /// False when the save didn't say what it changed, so anything may have.
        public var saysWhatChanged = true

        public init(inserted: [PersistentIdentifier] = [], updated: [PersistentIdentifier] = [],
                    deleted: [PersistentIdentifier] = [], saysWhatChanged: Bool = true) {
            self.inserted = inserted
            self.updated = updated
            self.deleted = deleted
            self.saysWhatChanged = saysWhatChanged
        }

        /// Reads a `ModelContext.didSave` notification's user info.
        public nonisolated init(_ userInfo: [AnyHashable: Any]) {
            func ids(_ key: ModelContext.NotificationKey) -> [PersistentIdentifier]? {
                userInfo[key.rawValue] as? [PersistentIdentifier]
            }
            inserted = ids(.insertedIdentifiers) ?? []
            updated = ids(.updatedIdentifiers) ?? []
            deleted = ids(.deletedIdentifiers) ?? []
            let invalidatedAll = userInfo[ModelContext.NotificationKey.invalidatedAllIdentifiers.rawValue] != nil
            let listed = [ids(.insertedIdentifiers), ids(.updatedIdentifiers), ids(.deletedIdentifiers)].contains { $0 != nil }
            saysWhatChanged = listed && !invalidatedAll
        }
    }

    /// Set once in `init` and read only in `deinit`, so it's never shared
    /// between threads.
    private nonisolated(unsafe) var token: NSObjectProtocol?

    /// Saves by any of the container's contexts: the whole library.
    public convenience init(container: ModelContainer, _ onSave: @escaping @MainActor (Save) -> Void) {
        self.init(object: nil, accepting: { $0?.container === container }, onSave)
    }

    /// Saves by this context only.
    public convenience init(context: ModelContext, _ onSave: @escaping @MainActor (Save) -> Void) {
        self.init(object: context, accepting: { _ in true }, onSave)
    }

    private init(object: ModelContext?, accepting: @escaping @MainActor (ModelContext?) -> Bool,
                 _ onSave: @escaping @MainActor (Save) -> Void) {
        token = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: object, queue: nil) { note in
            let save = Save(note.userInfo ?? [:])
            nonisolated(unsafe) let saver = note.object as? ModelContext
            if Thread.isMainThread {
                MainActor.assumeIsolated { if accepting(saver) { onSave(save) } }
            } else {
                Task { @MainActor in if accepting(saver) { onSave(save) } }
            }
        }
    }

    deinit {
        if let token { NotificationCenter.default.removeObserver(token) }
    }
}
