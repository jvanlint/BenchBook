import BenchBookModel
import BenchBookServices
import BenchBookUI
import PhotosUI
import SwiftUI

/// A project's build photos, newest day first, as the Mac's Build Photos
/// tab groups them.
struct BuildLogView: View {
    let project: Project

    @Environment(\.libraryChanges) private var changes
    @State private var isTakingPhoto = false

    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 4)]

    var body: some View {
        _ = changes?.generation
        let groups = BuildPhotoGroup.groups(project.sortedBuildPhotos).reversed()
        return ScrollView {
            LazyVGrid(columns: columns, spacing: 4, pinnedViews: .sectionHeaders) {
                ForEach(Array(groups)) { group in
                    Section {
                        ForEach(group.photos.reversed()) { photo in
                            NavigationLink(value: ImageRoute.buildPhoto(photo.id)) {
                                AssetThumbnailImage(asset: photo.asset)
                                    .aspectRatio(1, contentMode: .fill)
                                    .clipped()
                                    .overlay(alignment: .bottomLeading) {
                                        if !photo.sortedImageNotes.isEmpty {
                                            Image(systemName: "text.bubble.fill")
                                                .font(.caption)
                                                .foregroundStyle(.white)
                                                .shadow(radius: 2)
                                                .padding(6)
                                        }
                                    }
                            }
                            .accessibilityLabel(photo.displayTitle)
                        }
                    } header: {
                        Text(group.title)
                            .font(.headline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal)
                            .padding(.vertical, 8)
                            .background(.bar)
                    }
                }
            }
        }
        .overlay {
            if project.buildPhotos.isEmpty {
                ContentUnavailableView("No Build Photos", systemImage: "camera",
                                       description: Text("Photos of the build, taken here or on the Mac, appear here by day."))
            }
        }
        .navigationTitle("Build Log")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: ImageRoute.self) { route in
            ImageRouteView(route: route)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add Photo", systemImage: "camera") { isTakingPhoto = true }
            }
        }
        .fullScreenCover(isPresented: $isTakingPhoto) {
            BuildPhotoCapture(project: project)
        }
    }
}
