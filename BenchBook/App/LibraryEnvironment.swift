import BenchBookCore
import BenchBookServices
import OSLog
import SwiftData
import SwiftUI

/// Everything the window needs to work with one open library.
final class LibraryEnvironment {
    let container: ModelContainer
    let assetLibrary: AssetLibrary
    let thumbnails: ThumbnailStore
    let capture: CaptureCoordinator
    let linkInfo: LinkInfoService
    let imageSuggestions: ImageSuggestionService
    let search: SearchIndex
    /// Nil for tests and debug stores, which don't take part in sharing.
    let projectDirectory: ProjectDirectory?
    /// Nil for tests, whose store is in memory.
    let location: LibraryLocation?
    let restoreNotice: RestoreNotice
    let changes: LibraryChanges
    let viewerRequests = ViewerRequests()
    /// Where Paste goes when no focused view takes it; the app delegate forwards it here.
    let pasteRouter = PasteRouter()
    /// Publishes projects and tags to the extensions; nil when they don't share this library.
    let shareFeed: ShareExtensionFeed?
    /// Settings › Library and Backup.
    let maintenance: LibraryMaintenanceModel
    /// iCloud sync, and Settings › iCloud.
    let sync: SyncMonitor

    init() throws {
        // A restore confirmed before relaunch replaces the library before it opens.
        location = PersistenceController.location
        // So does a deletion: the old library is moved aside first.
        let deletion = location.flatMap { LibraryDeletion.finishPending(for: $0) }
        var outcome = deletion ?? location.flatMap { LibraryRestore.finishPending(for: $0) }
        do {
            container = try PersistenceController.makeContainer()
        } catch {
            if let location { LibraryDeletion.logFilesBesideStore(location, after: error) }
            // A library moved aside for deletion is only removed once a new
            // one opens. If it won't, the deleted library is put back.
            guard let location, LibraryDeletion.hasDeletedLibrary(for: location),
                  (try? LibraryDeletion.putBack(for: location)) != nil
            else { throw error }
            container = try PersistenceController.makeContainer()
            outcome = .deleteFailed(String(localized: "BenchBook couldn't open a new library, so your library has been put back as it was. \(error.localizedDescription)"))
        }
        restoreNotice = RestoreNotice(outcome)
        // The new library opened in place of the one deleted at this launch,
        // so that one can go for good. Anything else is left for the user.
        if let location, deletion == .deleted, outcome == .deleted {
            LibraryDeletion.removeDeletedLibrary(for: location)
        }
        assetLibrary = PersistenceController.makeAssetLibrary()
        thumbnails = ThumbnailStore(library: assetLibrary)

        let sharesWithExtension = PersistenceController.usesDefaultLibrary
        let inbox = sharesWithExtension ? AppGroup.inboxURL.map(CaptureInboxStore.init) : nil
        projectDirectory = sharesWithExtension ? AppGroup.defaults.map(ProjectDirectory.init) : nil
        let results = sharesWithExtension ? AppGroup.resultsURL.map(CaptureResultStore.init) : nil
        capture = CaptureCoordinator(context: container.mainContext, library: assetLibrary, inbox: inbox, results: results)
        linkInfo = LinkInfoService(context: container.mainContext, library: assetLibrary)
        capture.linkInfo = linkInfo
        imageSuggestions = ImageSuggestionService(context: container.mainContext, library: assetLibrary)
        capture.imageSuggestions = imageSuggestions
        search = SearchIndex(context: container.mainContext)
        changes = LibraryChanges(container: container)
        if let projectDirectory {
            shareFeed = ShareExtensionFeed(context: container.mainContext, directory: projectDirectory)
        } else {
            shareFeed = nil
        }
        maintenance = LibraryMaintenanceModel(
            context: container.mainContext, library: assetLibrary, thumbnails: thumbnails, location: location
        )

        sync = SyncMonitor(container: container, library: assetLibrary, isSyncing: PersistenceController.isSyncing)

        _ = try? AssetCleanup(context: container.mainContext, library: assetLibrary).reconcileLibrary()
        // Links saved while offline, or before their details were fetched.
        linkInfo.fetchMissing()
        sync.start()
    }
}

extension EnvironmentValues {
    @Entry var assetLibrary = AssetLibrary(rootURL: FileManager.default.temporaryDirectory)
    @Entry var thumbnailStore: ThumbnailStore?
    @Entry var captureCoordinator: CaptureCoordinator?
    @Entry var linkInfoService: LinkInfoService?
    @Entry var imageSuggestionService: ImageSuggestionService?
    @Entry var searchIndex: SearchIndex?
    @Entry var projectDirectory: ProjectDirectory?
    @Entry var libraryLocation: LibraryLocation?
    @Entry var restoreNotice: RestoreNotice?
    @Entry var libraryChanges: LibraryChanges?
    @Entry var viewerRequests: ViewerRequests?
    @Entry var pasteRouter: PasteRouter?
    @Entry var libraryMaintenance: LibraryMaintenanceModel?
    @Entry var syncMonitor: SyncMonitor?
}
