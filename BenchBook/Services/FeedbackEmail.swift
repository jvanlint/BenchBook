import Foundation

/// The email Help › Send Feedback… starts: addressed to support, with a few
/// prompts and the app and macOS versions filled in. Nothing else about the
/// user or their library goes in, and they see all of it before sending.
enum FeedbackEmail {
    static let address = "support@deadfrogstudios.com"

    /// A `mailto:` link for this copy of BenchBook on this Mac.
    static var url: URL {
        let info = Bundle.main.infoDictionary
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return url(
            appVersion: info?["CFBundleShortVersionString"] as? String ?? "?",
            build: info?["CFBundleVersion"] as? String ?? "?",
            systemVersion: "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
        )
    }

    static func url(appVersion: String, build: String, systemVersion: String) -> URL {
        let subject = String(localized: "BenchBook Feedback", comment: "Subject of the feedback email.")
        let body = [
            String(localized: "What happened, or what would you like BenchBook to do?", comment: "Prompt in the feedback email."),
            "",
            "",
            String(localized: "If something went wrong, what did you expect to happen?", comment: "Prompt in the feedback email."),
            "",
            "",
            "—",
            "BenchBook \(appVersion) (\(build))",
            "macOS \(systemVersion)",
        ].joined(separator: "\n")
        return URL(string: "mailto:\(address)?subject=\(encoded(subject))&body=\(encoded(body))")!
    }

    /// Percent-encodes everything but unreserved characters, so `&`, `=`,
    /// `+` and line breaks in the text survive as text.
    private static func encoded(_ text: String) -> String {
        let unreserved = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        return text.addingPercentEncoding(withAllowedCharacters: unreserved)!
    }
}
