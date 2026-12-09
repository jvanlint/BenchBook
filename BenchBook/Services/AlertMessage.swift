import Foundation

/// Something to tell the user in an alert with an OK button, such as how an
/// import went. Shown with `View.messageAlert(_:)`.
struct AlertMessage: Equatable {
    var title: String
    var message: String
}
