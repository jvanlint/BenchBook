import BenchBookCore
import BenchBookModel
import BenchBookServices
import Foundation
import SwiftData

/// Keeps the project and tag lists the Share and Safari extensions offer
/// up to date: publishes them when the library opens and after each save.
/// `ProjectDirectory.publish` only writes when something has changed.
@MainActor
final class ShareExtensionFeed {
    private let context: ModelContext
    private let directory: ProjectDirectory

    private var saveObserver: LibrarySaveObserver?

    init(context: ModelContext, directory: ProjectDirectory) {
        self.context = context
        self.directory = directory
        publish()
        saveObserver = LibrarySaveObserver(container: context.container) { [weak self] _ in
            self?.publish()
        }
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
