import BenchBookCore
import BenchBookModel
import Foundation
import OSLog
import SwiftData

public enum PersistenceController {
    /// Name of the on-disk store. Inside the app sandbox it lives at
    /// ~/Library/Containers/<bundle id>/Data/Library/Application Support/BenchBook.store.
    private static let defaultStoreName = "BenchBook"

    public static let schema = Schema(versionedSchema: CurrentSchema.self)

    /// True when running against the real library, false for tests and
    /// `-BenchBookStoreName` debug runs. Only the real library takes part
    /// in Share-extension handoff.
    public static var usesDefaultLibrary: Bool {
        storeOverride == nil && !isRunningTests
    }

    /// Opens the local library. Failure is reported to the caller; the store
    /// is never deleted or recreated to recover from an error. A library that
    /// needs upgrading is copied first (`LibraryUpgradeCopy`).
    public static func makeContainer() throws -> ModelContainer {
        let configuration = defaultConfiguration
        let version = CurrentSchema.versionIdentifier
        let versionText = "\(version.major).\(version.minor).\(version.patch)"
        if !configuration.isStoredInMemoryOnly {
            do {
                if let copy = try LibraryUpgradeCopy.makeIfNeeded(storeURL: configuration.url, models: CurrentSchema.models,
                                                                  version: version) {
                    Logger.migration.notice("Upgrading the library to schema \(versionText, privacy: .public); copy kept as \(copy.lastPathComponent, privacy: .public)")
                }
            } catch {
                LoggedOperation("Copy the library before upgrading", .migration).fail(error)
                throw error
            }
        }
        return try LoggedOperation.run("Open library", .migration, details: { _ in "schema \(versionText)" }) {
            try makeContainer(configuration: configuration)
        }
    }

    public static func makeContainer(configuration: ModelConfiguration) throws -> ModelContainer {
        try ModelContainer(
            for: schema,
            migrationPlan: BenchBookMigrationPlan.self,
            configurations: [configuration]
        )
    }

    /// The on-disk store and file library, for backup and restore. Nil while
    /// tests run, as their store is in memory.
    public static var location: LibraryLocation? {
        guard !isRunningTests else { return nil }
        return LibraryLocation(storeURL: defaultConfiguration.url, libraryURL: makeAssetLibrary().rootURL)
    }

    /// Where original files live, next to the store.
    public static func makeAssetLibrary() -> AssetLibrary {
        if isRunningTests {
            return AssetLibrary(rootURL: FileManager.default.temporaryDirectory
                .appending(path: "BenchBook-TestHost-\(UUID().uuidString)", directoryHint: .isDirectory))
        }
        let folderName = storeOverride.map { "\($0) Library" } ?? "Library"
        return AssetLibrary(rootURL: URL.applicationSupportDirectory
            .appending(path: folderName, directoryHint: .isDirectory))
    }

    private static var defaultConfiguration: ModelConfiguration {
        if isRunningTests {
            return ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        }
        return ModelConfiguration(storeOverride ?? defaultStoreName, schema: schema)
    }

    /// While tests run, the store is kept in memory and files go to a
    /// temporary folder: the app's tests run inside the app, and the
    /// package's run outside any sandbox, where Application Support is the
    /// real one. Xcode sets the variable; `swift test` runs its own helper.
    private static var isRunningTests: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || ["xctest", "swiftpm-testing-helper"].contains(ProcessInfo.processInfo.processName)
        #else
        false
        #endif
    }

    /// Debug builds can be launched with `-BenchBookStoreName <name>` to use a
    /// separate store and file library, so manual testing never touches the real one.
    private static var storeOverride: String? {
        #if DEBUG
        if let name = UserDefaults.standard.string(forKey: "BenchBookStoreName"), !name.isEmpty {
            return name
        }
        #endif
        return nil
    }
}
