import Foundation
import SwiftData

extension ModelContext {
    /// Makes an edit the user is typing, which isn't saved until editing
    /// ends or typing pauses, and remembers it until the next save.
    ///
    /// A failed save rolls back everything unsaved in the context, including
    /// typing in another window that has nothing to do with it (#90). Rolling
    /// back with `rollbackKeepingTyping()` makes these edits again afterwards.
    /// `edit` sets the field to a value, so making it again is harmless.
    public func type(on model: any PersistentModel, _ field: AnyKeyPath, _ edit: @escaping () -> Void) {
        edit()
        TypingInProgress.of(self, creating: true)?.record(model, field, edit)
    }

    /// Discards unsaved changes, then makes again the typing that hasn't
    /// been saved yet, on records that are still in the library.
    public func rollbackKeepingTyping() {
        let typing = TypingInProgress.of(self, creating: false)?.edits ?? [:]
        rollback()
        for (model, edit) in typing.values where !model.isDeleted && model.modelContext === self {
            edit()
        }
    }
}

/// The typing in one context that hasn't been saved yet: the latest edit to
/// each field, forgotten once the context saves.
final class TypingInProgress {
    struct Field: Hashable {
        let model: PersistentIdentifier
        let keyPath: AnyKeyPath
    }

    private(set) var edits: [Field: (model: any PersistentModel, edit: () -> Void)] = [:]

    /// Set once in `init` and read only in `deinit`, so it's never shared
    /// between threads.
    private nonisolated(unsafe) var saveObserver: NSObjectProtocol?

    /// Contexts by identity, held weakly: `ModelContext` isn't Hashable.
    private static let all = NSMapTable<ModelContext, TypingInProgress>(
        keyOptions: [.weakMemory, .objectPointerPersonality], valueOptions: .strongMemory
    )

    static func of(_ context: ModelContext, creating: Bool) -> TypingInProgress? {
        if let typing = all.object(forKey: context) { return typing }
        guard creating else { return nil }
        let typing = TypingInProgress(context: context)
        all.setObject(typing, forKey: context)
        return typing
    }

    private init(context: ModelContext) {
        // Only this context's saves, as they happen: once saved, a rollback
        // can't undo the typing, and making an old edit again could undo a
        // later change. Typing is on the main context, which saves on the
        // main actor.
        saveObserver = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: context, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { self?.edits.removeAll() }
        }
    }

    deinit {
        if let saveObserver { NotificationCenter.default.removeObserver(saveObserver) }
    }

    func record(_ model: any PersistentModel, _ keyPath: AnyKeyPath, _ edit: @escaping () -> Void) {
        edits[Field(model: model.persistentModelID, keyPath: keyPath)] = (model, edit)
    }
}
