import Foundation
import Testing
@testable import BenchBook

struct FeedbackEmailTests {
    private func parts(_ url: URL) throws -> (address: String, fields: [String: String]) {
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let fields = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        return (components.path, fields)
    }

    @Test func addressesSupportWithSubject() throws {
        let url = FeedbackEmail.url(appVersion: "1.3", build: "45", systemVersion: "26.2.0")
        let (address, fields) = try parts(url)
        #expect(url.scheme == "mailto")
        #expect(address == "support@deadfrogstudios.com")
        #expect(fields["subject"] == String(localized: "BenchBook Feedback"))
    }

    @Test func bodyEndsWithVersions() throws {
        let url = FeedbackEmail.url(appVersion: "1.3", build: "45", systemVersion: "26.2.0")
        let body = try #require(try parts(url).fields["body"])
        #expect(body.hasSuffix("—\nBenchBook 1.3 (45)\nmacOS 26.2.0"))
    }

    /// Characters that mean something in a link stay as text in the email.
    @Test func reservedCharactersSurvive() throws {
        let url = FeedbackEmail.url(appVersion: "1.3&cc=x+y", build: "4 5", systemVersion: "26=2")
        let (_, fields) = try parts(url)
        #expect(fields.keys.sorted() == ["body", "subject"])
        let body = try #require(fields["body"])
        #expect(body.contains("BenchBook 1.3&cc=x+y (4 5)"))
        #expect(body.contains("macOS 26=2"))
    }
}
