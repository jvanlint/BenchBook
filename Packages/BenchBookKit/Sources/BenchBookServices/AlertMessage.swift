import Foundation

/// Something to tell the user in an alert with an OK button, such as how an
/// import went. Shown with `View.messageAlert(_:)`.
public struct AlertMessage: Equatable, Sendable {
    public var title: String
    public var message: String

    public init(title: String, message: String) {
        self.title = title
        self.message = message
    }
}
