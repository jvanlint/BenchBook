import BenchBookModel
import BenchBookServices
import SwiftUI

/// A tag in a Tags menu, ticked when every chosen record has it. Choosing
/// it runs `action`, which adds it to them all or takes it off.
struct TagToggle: View {
    let tag: Tag
    let state: TagState
    /// How many of the chosen records have it, and how many were chosen.
    let count: Int
    let of: Int
    let action: () -> Void

    var body: some View {
        Toggle(isOn: Binding(get: { state == .all }, set: { _ in action() })) {
            Text(state == .some ? "\(tag.name) (\(count) of \(of))" : tag.name)
        }
    }
}
