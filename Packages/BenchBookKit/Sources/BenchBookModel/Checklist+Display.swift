import Foundation

extension Project {
    /// The checklist in its order: by place, then oldest first.
    public var sortedChecklist: [ChecklistItem] {
        checklistItems.sorted {
            $0.sortIndex != $1.sortIndex ? $0.sortIndex < $1.sortIndex : $0.createdAt < $1.createdAt
        }
    }

    /// How many items aren't ticked yet, for the toolbar button.
    public var openChecklistCount: Int {
        checklistItems.count { !$0.isDone }
    }
}
