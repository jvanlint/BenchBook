import BenchBookServices
import BenchBookUI
import SwiftUI

/// BenchBook on iPhone and iPad: a companion to the Mac app that shares its
/// library through iCloud.
@main
struct BenchBookiOSApp: App {
    @State private var opening = Result { try AppLibrary() }

    var body: some Scene {
        WindowGroup {
            switch opening {
            case .success(let library):
                RootView()
                    .libraryEnvironment(library)
            case .failure(let error):
                ContentUnavailableView {
                    Label("BenchBook Couldn't Open Your Library", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(error.localizedDescription)
                }
            }
        }
    }
}
