import BenchBookCore
import BenchBookModel
import Foundation
import SwiftData

/// Keeps the project and tag lists the Share and Safari extensions offer
/// up to date: publishes them when the library opens and after each save.
/// `ProjectDirectory.publish` only writes when something has changed.
@MainActor
final class ShareExtensionFeed {
    private let context: ModelContext
    private let directory: ProjectDirectory

    /// Set once in `init` and read only in `deinit`, so it's never shared
    /// between threads.
    private nonisolated(unsafe) var saveObserver: NSObjectProtocol?

    init(context: ModelContext, directory: ProjectDirectory) {
        self.context = context
        self.directory = directory
        publish()
        saveObserver = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.publish() }
        }
    }

    deinit {
        if let saveObserver { NotificationCenter.default.removeObserver(saveObserver) }
    }

    func publish() {
        let projects = (try? context.fetch(FetchDescriptor<Project>(
            sortBy: [SortDescriptor(\.name, comparator: .localizedStandard)]
        ))) ?? []
        directory.publish(projects.map { ProjectSummary(id: $0.id, name: $0.name, detail: $0.summary) })
        let tags = (try? context.fetch(FetchDescriptor<Tag>(
            sortBy: [SortDescriptor(\.name, comparator: .localizedStandard)]
        ))) ?? []
        directory.publishTags(tags.map(\.name))
    }
}
