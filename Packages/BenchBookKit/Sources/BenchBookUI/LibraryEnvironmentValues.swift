import BenchBookCore
import BenchBookServices
import Foundation
import SwiftUI

/// The open library's services, for views in either app. Each app sets them
/// once, on its root view.
extension EnvironmentValues {
    @Entry public var assetLibrary = AssetLibrary(rootURL: FileManager.default.temporaryDirectory)
    @Entry public var thumbnailStore: ThumbnailStore?
    @Entry public var captureCoordinator: CaptureCoordinator?
    @Entry public var linkInfoService: LinkInfoService?
    @Entry public var imageSuggestionService: ImageSuggestionService?
    @Entry public var searchIndex: SearchIndex?
    @Entry public var projectDirectory: ProjectDirectory?
    @Entry public var libraryLocation: LibraryLocation?
    @Entry public var restoreNotice: RestoreNotice?
    @Entry public var libraryChanges: LibraryChanges?
    @Entry public var syncMonitor: SyncMonitor?
}

extension Image {
    /// An image from the platform's own image type.
    public init(platformImage: PlatformImage) {
        #if canImport(AppKit)
        self.init(nsImage: platformImage)
        #else
        self.init(uiImage: platformImage)
        #endif
    }
}
