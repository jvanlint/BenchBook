import BenchBookServices
import SwiftUI

extension View {
    /// An alert with an OK button, shown while `message` is set and cleared
    /// when it's dismissed. The title says what couldn't be done.
    func errorAlert(_ title: LocalizedStringKey = "Something Went Wrong", message: Binding<String?>) -> some View {
        alert(title, isPresented: message.isPresent(), presenting: message.wrappedValue) { _ in
            Button("OK", role: .cancel) {}
        } message: { message in
            Text(message)
        }
    }

    /// An alert with an OK button showing `message`'s title and text while
    /// it's set, cleared when it's dismissed.
    func messageAlert(_ message: Binding<AlertMessage?>) -> some View {
        alert(message.wrappedValue?.title ?? "", isPresented: message.isPresent(), presenting: message.wrappedValue) { _ in
            Button("OK", role: .cancel) {}
        } message: { message in
            Text(message.message)
        }
    }

    /// The same, for a message its owner clears itself when it.s dismissed.
    func messageAlert(_ message: AlertMessage?, dismiss: @escaping () -> Void) -> some View {
        alert(message?.title ?? "", isPresented: .presenting(message, dismiss: dismiss), presenting: message) { _ in
            Button("OK", role: .cancel) {}
        } message: { message in
            Text(message.message)
        }
    }
}
