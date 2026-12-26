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

    /// The CloudKit container the library syncs with. Never rename it.
    public static let iCloudContainerID = "iCloud.com.jasonvanlint.BenchBook"

    /// Whether this build offers iCloud sync at all: debug builds only, until
    /// the CloudKit schema is deployed to production and sync ships (#114).
    /// A release build then shows no iCloud tab and never syncs, even if a
    /// debug build turned the real library's setting on.
    public static let offersSync: Bool = {
        #if DEBUG
        true
        #else
        false
        #endif
    }()

    /// Whether this run may sync at all: only the real library. Tests,
    /// in-memory stores and `-BenchBookStoreName` runs never do, except a
    /// debug run also given `-BenchBookAllowsSync YES`, for trying sync
    /// without the real library. That one follows its own setting
    /// (`syncSettingKey`), turned on in Settings › iCloud like the real one.
    public static var canSync: Bool {
        if isRunningTests || !offersSync { return false }
        if storeOverride == nil { return true }
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "BenchBookAllowsSync")
        #else
        return false
        #endif
    }

    /// The `UserDefaults` key of the open library's sync setting: the real
    /// library's, or a test library's own.
    public static var syncSettingKey: String {
        AppSettings.syncsWithICloudKey(forStore: storeOverride)
    }

    /// Whether the open library syncs with iCloud: decided once, when it
    /// opens, from the setting.
    public private(set) static var isSyncing = false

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
        let syncs = canSync && UserDefaults.standard.bool(forKey: syncSettingKey)
        let opened = try LoggedOperation.run("Open library", .migration, details: { _ in
            "schema \(versionText)\(syncs ? ", syncing with iCloud" : "")"
        }) {
            try makeContainer(configuration: syncs ? syncingConfiguration : configuration)
        }
        isSyncing = syncs
        return opened
    }

    /// Opens a library, then converts any aftermarket parts from before the
    /// catalogue (#119), however they got there: an upgrade, a restored
    /// backup or a synced change from an older app.
    public static func makeContainer(configuration: ModelConfiguration) throws -> ModelContainer {
        let container = try ModelContainer(
            for: schema,
            migrationPlan: BenchBookMigrationPlan.self,
            configurations: [configuration]
        )
        let converted = try AftermarketUpgrade.run(in: ModelContext(container))
        if converted > 0 {
            Logger.migration.notice("Moved \(converted, privacy: .public) aftermarket parts into the catalogue")
        }
        return container
    }

    /// The on-disk store and file library, for backup and restore. Nil while
    /// tests run, as their store is in memory.
    public static var location: LibraryLocation? {
        guard !isRunningTests else { return nil }
        return LibraryLocation(storeURL: defaultConfiguration.url, libraryURL: makeAssetLibrary().rootURL)
    }

    /// Where original files live, next to the store. While the library
    /// syncs, it also keeps each new file's bytes in the store.
    public static func makeAssetLibrary() -> AssetLibrary {
        if isRunningTests {
            return AssetLibrary(rootURL: FileManager.default.temporaryDirectory
                .appending(path: "BenchBook-TestHost-\(UUID().uuidString)", directoryHint: .isDirectory))
        }
        let folderName = storeOverride.map { "\($0) Library" } ?? "Library"
        var library = AssetLibrary(rootURL: URL.applicationSupportDirectory
            .appending(path: folderName, directoryHint: .isDirectory))
        library.keepsBytesInStore = isSyncing
        return library
    }

    /// Never syncs. Named `.none` everywhere: SwiftData's default,
    /// `.automatic`, syncs any store of an app with the iCloud entitlement.
    private static var defaultConfiguration: ModelConfiguration {
        if isRunningTests {
            return ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        }
        return ModelConfiguration(storeOverride ?? defaultStoreName, schema: schema, cloudKitDatabase: .none)
    }

    /// The same store, syncing with the private database of the user's iCloud.
    private static var syncingConfiguration: ModelConfiguration {
        ModelConfiguration(storeOverride ?? defaultStoreName, schema: schema,
                           cloudKitDatabase: .private(iCloudContainerID))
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
