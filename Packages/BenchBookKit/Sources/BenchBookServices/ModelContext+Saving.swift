import Foundation
import SwiftData

extension ModelContext {
    /// Saves at the end of a workflow. On failure, unsaved changes are
    /// rolled back before the error is thrown, so the UI never shows edits
    /// that aren't stored, except typing still in progress elsewhere, which
    /// is kept (`rollbackKeepingTyping()`).
    ///
    /// `touchingProjects` marks each project with changes, to itself or
    /// anything in it, as updated (`touchEditedProjects`). Pass false for
    /// work the user didn't do to a project: background fetches and
    /// suggestions, changes to tags themselves, and kit edits, which the
    /// spec says don't change a project's last updated date by themselves.
    public func saveOrRollback(touchingProjects: Bool = true, now: Date = .now) throws {
        do {
            if touchingProjects { touchEditedProjects(now: now) }
            try save()
        } catch {
            rollbackKeepingTyping()
            throw error
        }
    }
}
