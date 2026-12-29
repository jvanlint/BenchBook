import SwiftUI

extension Binding where Value == Bool {
    /// True while `optional` has a value; setting it false clears the value.
    init<Wrapped>(_ optional: Binding<Wrapped?>) {
        self.init(get: { optional.wrappedValue != nil }, set: { if !$0 { optional.wrappedValue = nil } })
    }
}
