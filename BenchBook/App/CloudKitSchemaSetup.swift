#if DEBUG
import BenchBookCore
import BenchBookModel
import BenchBookServices
import CoreData
import Foundation
import OSLog
import SwiftData

/// Debug only (#114): launched with `-BenchBookInitializeCloudKitSchema YES`,
/// BenchBook creates every record type and field of the current schema in the
/// CloudKit development environment, then quits. SwiftData only creates a
/// record type when a record of it is first saved, and the development schema
/// must be complete before it's deployed to production. It uses an empty,
/// temporary store and never opens a library.
enum CloudKitSchemaSetup {
    static func runIfRequested() {
        guard UserDefaults.standard.bool(forKey: "BenchBookInitializeCloudKitSchema") else { return }
        let operation = LoggedOperation("Initialize the CloudKit development schema", .sync)
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "CloudKitSchema-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        do {
            guard let model = NSManagedObjectModel.makeManagedObjectModel(for: CurrentSchema.models) else {
                throw CocoaError(.featureUnsupported)
            }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let description = NSPersistentStoreDescription(url: folder.appending(path: "Schema.store"))
            description.cloudKitContainerOptions = NSPersistentCloudKitContainerOptions(
                containerIdentifier: PersistenceController.iCloudContainerID
            )
            description.shouldAddStoreAsynchronously = false
            let container = NSPersistentCloudKitContainer(name: "Schema", managedObjectModel: model)
            container.persistentStoreDescriptions = [description]
            var loadError: Error?
            container.loadPersistentStores { _, error in loadError = error }
            if let loadError { throw loadError }
            try container.initializeCloudKitSchema(options: [])
            operation.finish("\(model.entities.count) record types")
        } catch {
            operation.fail(error)
        }
        exit(0)
    }
}
#endif
