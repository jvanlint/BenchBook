import BenchBookModel
import SwiftUI
import Testing
@testable import BenchBook

/// The bindings alerts and dialogs are presented with.
struct PresentationBindingTests {
    /// Holds the state a view would, so the bindings have somewhere to write.
    final class Box<Value> {
        var value: Value
        init(_ value: Value) { self.value = value }
        var binding: Binding<Value> { Binding(get: { self.value }, set: { self.value = $0 }) }
    }

    @Test func anOptionalIsPresentedWhileSetAndClearedOnDismissal() {
        let box = Box<String?>(nil)
        #expect(box.binding.isPresent().wrappedValue == false)
        box.value = "Disk full"
        #expect(box.binding.isPresent().wrappedValue)
        box.binding.isPresent().wrappedValue = false
        #expect(box.value == nil)
    }

    @Test func aSelectionIsConfirmedWhileNotEmptyAndEmptiedOnDismissal() {
        let box = Box<Set<Int>>([1, 2])
        #expect(box.binding.isNotEmpty().wrappedValue)
        box.binding.isNotEmpty().wrappedValue = false
        #expect(box.value.isEmpty)
    }

    @Test func presentingLeavesClearingToItsOwner() {
        var dismissals = 0
        let binding = Binding<Bool>.presenting("Kit A") { dismissals += 1 }
        #expect(binding.wrappedValue)
        binding.wrappedValue = true
        #expect(dismissals == 0)
        binding.wrappedValue = false
        #expect(dismissals == 1)
        #expect(Binding<Bool>.presenting(String?.none) {}.wrappedValue == false)
    }
}
