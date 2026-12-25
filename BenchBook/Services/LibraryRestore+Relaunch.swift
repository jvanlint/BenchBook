import AppKit
import BenchBookCore
import BenchBookServices
import Foundation
import OSLog

/// Relaunching to finish a restore is the Mac's part of it: the rest of
/// `LibraryRestore` is shared with the other apps.
extension LibraryRestore {
    /// Opens a new BenchBook, which waits for this one to quit and then
    /// finishes the restore, and quits this one.
    static func relaunch(onFailure: @escaping @MainActor (Error) -> Void) {
        // The new BenchBook waits for this one to quit before it finishes
        // launching, so don't wait for it to report back before quitting.
        let relaunch = Relaunch(onFailure: onFailure)
        Logger.restore.notice("Relaunching to finish")
        let arguments = Array(ProcessInfo.processInfo.arguments.dropFirst())
        #if DEBUG
        // Debug runs keep their -BenchBookStoreName. Launch Services drops
        // the arguments of an opened app, so the executable is started directly.
        if !arguments.isEmpty, let executable = Bundle.main.executableURL {
            let process = Process()
            process.executableURL = executable
            process.arguments = arguments
            do {
                try process.run()
                relaunch.finish(nil)
            } catch {
                relaunch.finish(error)
            }
            return
        }
        #endif
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, error in
            Task { @MainActor in relaunch.finish(error) }
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            relaunch.finish(nil)
        }
    }

    /// Whichever comes first, the new BenchBook reporting back or two
    /// seconds passing, decides: quit, or report why it couldn't open.
    private final class Relaunch {
        private var isFinished = false
        private let onFailure: (Error) -> Void

        init(onFailure: @escaping (Error) -> Void) {
            self.onFailure = onFailure
        }

        func finish(_ error: Error?) {
            guard !isFinished else { return }
            isFinished = true
            if let error {
                Logger.restore.error("Relaunch failed: \((error as NSError).domain, privacy: .public) \((error as NSError).code, privacy: .public)")
                onFailure(error)
            } else {
                NSApp.terminate(nil)
            }
        }
    }
}
