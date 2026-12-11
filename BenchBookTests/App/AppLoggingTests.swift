import BenchBookCore
import OSLog
import Testing

/// The log's subsystem comes from the bundle it runs in, so this is checked
/// in the app's tests, which run inside BenchBook. The rest of the logging
/// tests are in the package.
@Suite(.issue(80))
struct AppLoggingTests {
    @Test func appLogsUnderItsBundleID() {
        // The extensions log under their own ids.
        #expect(Logger.subsystem == "com.jasonvanlint.BenchBook")
    }
}
