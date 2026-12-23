import Foundation
import OSLog

/// BenchBook's log, one category per area. The subsystem is the bundle id,
/// so the Share and Safari extensions log as com.jasonvanlint.BenchBook.Share
/// and .Safari. To see everything:
/// `log show --last 1h --info --predicate 'subsystem BEGINSWITH "com.jasonvanlint.BenchBook"'`.
///
/// Personal details (paths, names, URLs, notes, error messages) are logged
/// `.private`; counts, versions, durations and error codes are public.
extension Logger {
    public nonisolated static let subsystem = Bundle.main.bundleIdentifier ?? "com.jasonvanlint.BenchBook"

    public nonisolated static let backup = Logger(subsystem: subsystem, category: "backup")
    public nonisolated static let restore = Logger(subsystem: subsystem, category: "restore")
    /// Deleting the library, and the library failing to open.
    public nonisolated static let library = Logger(subsystem: subsystem, category: "library")
    public nonisolated static let migration = Logger(subsystem: subsystem, category: "migration")
    /// Project export and import.
    public nonisolated static let transfer = Logger(subsystem: subsystem, category: "transfer")
    /// CSV imports and paint lists.
    public nonisolated static let catalogueImport = Logger(subsystem: subsystem, category: "import")
    /// Drops, pastes and the capture inbox.
    public nonisolated static let capture = Logger(subsystem: subsystem, category: "capture")
    /// The Share and Safari extensions.
    public nonisolated static let `extension` = Logger(subsystem: subsystem, category: "extension")
    /// Link previews and video details.
    public nonisolated static let network = Logger(subsystem: subsystem, category: "network")
    public nonisolated static let updates = Logger(subsystem: subsystem, category: "updates")
    /// iCloud sync: its setup, imports, exports and errors, and moving file
    /// bytes into and out of the store.
    public nonisolated static let sync = Logger(subsystem: subsystem, category: "sync")
}

/// One operation in the log: started, then finished with how long it took,
/// or failed with the error's domain and code. It's also a signpost
/// interval, so Instruments can time it.
public nonisolated struct LoggedOperation {
    public let name: StaticString
    public let logger: Logger
    private let signposter: OSSignposter
    private let interval: OSSignpostIntervalState
    private let started = ContinuousClock.now

    public init(_ name: StaticString, _ logger: Logger) {
        self.name = name
        self.logger = logger
        signposter = OSSignposter(logger: logger)
        interval = signposter.beginInterval(name, id: signposter.makeSignpostID())
        logger.notice("\(name, privacy: .public): started")
    }

    private var elapsed: String {
        let duration = ContinuousClock.now - started
        return (Double(duration.components.attoseconds) / 1e18 + Double(duration.components.seconds))
            .formatted(.number.precision(.fractionLength(2)).locale(Locale(identifier: "en_US_POSIX")))
    }

    /// `details` is public, so give it counts and versions only.
    public func finish(_ details: String = "") {
        signposter.endInterval(name, interval)
        logger.notice("\(name, privacy: .public): finished in \(elapsed, privacy: .public) s \(details, privacy: .public)")
    }

    public func fail(_ error: Error) {
        signposter.endInterval(name, interval)
        let nsError = error as NSError
        logger.error("""
            \(name, privacy: .public): failed after \(elapsed, privacy: .public) s, \
            \(nsError.domain, privacy: .public) \(nsError.code, privacy: .public): \
            \(String(describing: error), privacy: .private)
            """)
    }

    /// Runs `body`, logging its start, finish or failure.
    @discardableResult
    public static func run<T>(_ name: StaticString, _ logger: Logger, details: (T) -> String = { _ in "" },
                       _ body: () throws -> T) rethrows -> T {
        let operation = LoggedOperation(name, logger)
        do {
            let result = try body()
            operation.finish(details(result))
            return result
        } catch {
            operation.fail(error)
            throw error
        }
    }

    @discardableResult
    public static func run<T>(_ name: StaticString, _ logger: Logger, details: (T) -> String = { _ in "" },
                       _ body: () async throws -> T) async rethrows -> T {
        let operation = LoggedOperation(name, logger)
        do {
            let result = try await body()
            operation.finish(details(result))
            return result
        } catch {
            operation.fail(error)
            throw error
        }
    }
}
