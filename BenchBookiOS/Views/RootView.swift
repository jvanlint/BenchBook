import SwiftUI

/// The app's sections: tabs along the bottom on iPhone, a sidebar on iPad.
struct RootView: View {
    enum Section: String {
        case projects, stash, capture, search, settings
    }

    @SceneStorage("section") private var section = Section.projects

    var body: some View {
        TabView(selection: $section) {
            Tab("Projects", systemImage: "book", value: .projects) {
                ProjectsView()
            }
            Tab("Stash", systemImage: "tag", value: .stash) {
                StashView()
            }
            Tab("Capture", systemImage: "camera", value: .capture) {
                CaptureView()
            }
            Tab("Settings", systemImage: "gearshape", value: .settings) {
                SettingsView()
            }
            Tab(value: .search, role: .search) {
                SearchView()
            }
        }
        .tabViewStyle(.sidebarAdaptable)
    }
}
