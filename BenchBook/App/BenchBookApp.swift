import BenchBookServices
import BenchBookUI
import SwiftData
import SwiftUI

@main
struct BenchBookApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    #if DEBUG
    /// Before the library opens: a debug run can set up the CloudKit schema and quit.
    private let cloudKitSchemaSetup: Void = CloudKitSchemaSetup.runIfRequested()
    #endif
    private let library = Result { try LibraryEnvironment() }
    /// Starts Sparkle at launch, so its scheduled checks run.
    private let updater = AppUpdater.shared

    init() {
        Onboarding.start()
    }

    var body: some Scene {
        WindowGroup {
            switch library {
            case .success(let library):
                ContentView()
                    .libraryEnvironment(library)
                    .windowFrameAutosave("BenchBook Main Window")
                    .onAppear {
                        appDelegate.pasteRouter = library.pasteRouter
                        library.capture.startInbox()
                    }
                    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                        library.capture.processInbox()
                    }
            case .failure(let error):
                LibraryErrorView(error: error)
            }
        }
        .commands {
            CheckForUpdatesCommand(updater: updater)
            SidebarCommands()
            BenchBookCommands()
            // File › Import from iPhone or iPad (Continuity Camera).
            ImportFromDevicesCommands()
        }

        // One window per image; reopening an image brings its window forward.
        WindowGroup("Image", id: ImageViewerWindow.id, for: UUID.self) { $referenceID in
            if case .success(let library) = library {
                ImageViewerWindow(referenceID: $referenceID)
                    .libraryEnvironment(library)
            }
        }
        .defaultSize(width: 1100, height: 760)

        // One window per PDF; reopening a PDF brings its window forward.
        WindowGroup("PDF", id: PDFViewerWindow.id, for: UUID.self) { $referenceID in
            if case .success(let library) = library {
                PDFViewerWindow(referenceID: $referenceID)
                    .libraryEnvironment(library)
            }
        }
        .defaultSize(width: 1000, height: 820)

        // One window per project's entry sheet; reopening it brings the window forward.
        WindowGroup("Entry Sheet", id: EntrySheetWindow.id, for: UUID.self) { $projectID in
            if case .success(let library) = library {
                EntrySheetWindow(projectID: $projectID)
                    .libraryEnvironment(library)
            }
        }
        .defaultSize(width: 1200, height: 820)

        // Two to four images side by side; the same images bring the same window forward.
        WindowGroup("Compare Images", id: ImageComparisonWindow.id, for: [UUID].self) { $referenceIDs in
            if case .success(let library) = library {
                ImageComparisonWindow(referenceIDs: $referenceIDs)
                    .libraryEnvironment(library)
            }
        }
        .defaultSize(width: 1500, height: 840)

        Settings {
            if case .success(let library) = library {
                SettingsView()
                    .libraryEnvironment(library)
            }
        }
    }
}

private extension View {
    /// The store and services every window needs.
    func libraryEnvironment(_ library: LibraryEnvironment) -> some View {
        modelContainer(library.container)
            .environment(\.assetLibrary, library.assetLibrary)
            .environment(\.thumbnailStore, library.thumbnails)
            .environment(\.captureCoordinator, library.capture)
            .environment(\.linkInfoService, library.linkInfo)
            .environment(\.imageSuggestionService, library.imageSuggestions)
            .environment(\.searchIndex, library.search)
            .environment(\.projectDirectory, library.projectDirectory)
            .environment(\.libraryLocation, library.location)
            .environment(\.restoreNotice, library.restoreNotice)
            .environment(\.libraryChanges, library.changes)
            .environment(\.viewerRequests, library.viewerRequests)
            .environment(\.pasteRouter, library.pasteRouter)
            .environment(\.libraryMaintenance, library.maintenance)
            .environment(\.syncMonitor, library.sync)
    }
}

/// Shown if the library can't be opened. The store is left untouched.
private struct LibraryErrorView: View {
    let error: Error

    var body: some View {
        ContentUnavailableView {
            Label("Can't Open Your Library", systemImage: "exclamationmark.triangle")
        } description: {
            Text("BenchBook didn't change any of your data. Quit and reopen the app to try again.")
            Text(error.localizedDescription)
                .textSelection(.enabled)
        } actions: {
            if let storeURL = PersistenceController.location?.storeURL {
                Button("Show Library in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([storeURL])
                }
            }
        }
        .frame(minWidth: 480, minHeight: 320)
    }
}
