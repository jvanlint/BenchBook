import SwiftUI

extension Binding {
    /// True while the value is set, for presenting an alert, dialog or file
    /// panel from an optional. Dismissing it clears the value.
    func isPresent<Wrapped>() -> Binding<Bool> where Value == Wrapped? {
        Binding<Bool>(
            get: { wrappedValue != nil },
            set: { if !$0 { wrappedValue = nil } }
        )
    }
}

extension Binding where Value: Collection & ExpressibleByArrayLiteral {
    /// True while the collection has something in it, for confirming what
    /// to do with a selection. Dismissing it empties the collection.
    func isNotEmpty() -> Binding<Bool> {
        Binding<Bool>(
            get: { !wrappedValue.isEmpty },
            set: { if !$0 { wrappedValue = [] } }
        )
    }
}

extension Binding<Bool> {
    /// True while `value` is set. Dismissing calls `dismiss`, for state its
    /// owner clears itself, such as a model cancelling an import.
    static func presenting<T>(_ value: T?, dismiss: @escaping () -> Void) -> Binding<Bool> {
        Binding(get: { value != nil }, set: { if !$0 { dismiss() } })
    }
}
