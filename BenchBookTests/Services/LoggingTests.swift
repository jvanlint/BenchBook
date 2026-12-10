import BenchBookCore
import Foundation
import OSLog
import Testing
@testable import BenchBook

/// What `LoggedOperation` does around the work it logs. Whether entries
/// reach the system log isn't tested here: reading the log store takes tens
/// of seconds on a busy machine. Check it with `log show` (see README).
@Suite(.issue(80))
struct LoggingTests {
    struct SampleError: Error {}

    /// A logger that writes nothing.
    let quiet = Logger(OSLog.disabled)

    @Test func returnsTheResultAndDescribesIt() {
        var described: [Int] = []
        let value = LoggedOperation.run("Sample", quiet, details: { described.append($0); return "\($0) files" }) { 42 }
        #expect(value == 42)
        #expect(described == [42])
    }

    @Test func rethrowsAFailureWithoutDescribingIt() {
        var described = 0
        #expect(throws: SampleError.self) {
            try LoggedOperation.run("Failing", quiet, details: { (_: Int) in described += 1; return "" }) {
                throw SampleError()
            }
        }
        #expect(described == 0)
    }

    @Test func worksAcrossAwait() async throws {
        let value = try await LoggedOperation.run("Async", quiet) { () async throws -> String in
            try await Task.sleep(for: .milliseconds(1))
            return "done"
        }
        #expect(value == "done")
    }

    @Test func appLogsUnderItsBundleID() {
        // The tests run inside the app; the extensions log under their own ids.
        #expect(Logger.subsystem == "com.jasonvanlint.BenchBook")
    }
}
