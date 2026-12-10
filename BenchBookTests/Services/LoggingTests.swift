import Foundation
import OSLog
import Testing
@testable import BenchBook

@MainActor
@Suite(.tags(.slow), .issue(80))
struct LoggingTests {
    struct SampleError: Error {
        let detail: String
    }

    /// This process's BenchBook log entries since `date`.
    private func entries(since date: Date) throws -> [OSLogEntryLog] {
        let store = try OSLogStore(scope: .currentProcessIdentifier)
        return try store.getEntries(at: store.position(date: date))
            .compactMap { $0 as? OSLogEntryLog }
            .filter { $0.subsystem == Logger.subsystem }
    }

    @Test func logsAnOperationsStartAndFinish() throws {
        let start = Date.now.addingTimeInterval(-1)
        let value = LoggedOperation.run("Sample operation", .backup, details: { "\($0) files" }) { 42 }
        #expect(value == 42)

        let messages = try entries(since: start).filter { $0.category == "backup" }.map(\.composedMessage)
        #expect(messages.contains("Sample operation: started"))
        #expect(messages.contains { $0.hasPrefix("Sample operation: finished in ") && $0.hasSuffix(" s 42 files") })
    }

    @Test func logsAFailureWithItsCode() throws {
        let start = Date.now.addingTimeInterval(-1)
        #expect(throws: SampleError.self) {
            try LoggedOperation.run("Failing operation", .restore) { () throws -> Int in
                throw SampleError(detail: "/Users/someone/Secret Project")
            }
        }
        let failure = try #require(try entries(since: start).first {
            $0.category == "restore" && $0.composedMessage.hasPrefix("Failing operation: failed after ")
        })
        #expect(failure.level == .error)
        #expect(failure.composedMessage.contains("SampleError"))
    }

    @Test func extensionsLogUnderTheirOwnSubsystem() {
        // The tests run inside the app, whose bundle id is the subsystem.
        #expect(Logger.subsystem == "com.jasonvanlint.BenchBook")
    }
}
