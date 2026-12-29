import BenchBookCore
import BenchBookServices
import BenchBookUI
import SwiftData
import SwiftUI

/// Everything the app needs to work with the open library. On iPhone and
/// iPad the library always syncs with iCloud, so it fills from the Mac's.
final class AppLibrary {
    let container: ModelContainer
    let assetLibrary: AssetLibrary
    let thumbnails: ThumbnailStore
    let search: SearchIndex
    let changes: LibraryChanges
    let sync: SyncMonitor

    init() throws {
        container = try PersistenceController.makeContainer()
        assetLibrary = PersistenceController.makeAssetLibrary()
        thumbnails = ThumbnailStore(library: assetLibrary)
        search = SearchIndex(context: container.mainContext)
        changes = LibraryChanges(container: container)
        sync = SyncMonitor(container: container, library: assetLibrary, isSyncing: PersistenceController.isSyncing)
        _ = try? AssetCleanup(context: container.mainContext, library: assetLibrary).reconcileLibrary()
        sync.start()
        #if DEBUG
        if SampleLibrary.isRequested {
            let container = container, assetLibrary = assetLibrary
            Task { try? await SampleLibrary.fillIfEmpty(container, library: assetLibrary) }
        }
        #endif
    }
}

extension View {
    /// Gives the view and everything in it the library and its services.
    func libraryEnvironment(_ library: AppLibrary) -> some View {
        modelContainer(library.container)
            .environment(\.assetLibrary, library.assetLibrary)
            .environment(\.thumbnailStore, library.thumbnails)
            .environment(\.searchIndex, library.search)
            .environment(\.libraryChanges, library.changes)
            .environment(\.syncMonitor, library.sync)
    }
}
