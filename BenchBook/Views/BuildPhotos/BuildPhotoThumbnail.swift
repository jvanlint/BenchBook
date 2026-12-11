import AppKit
import BenchBookModel
import SwiftUI

/// A build photo's thumbnail, for small rows.
struct BuildPhotoThumbnail: View {
    let photo: BuildPhoto

    @Environment(\.thumbnailStore) private var thumbnailStore
    @State private var thumbnail: NSImage?

    var body: some View {
        Color.clear
            .overlay {
                if let thumbnail {
                    Image(nsImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "photo")
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityHidden(true)
            .task(id: photo.asset?.id) {
                if let thumbnailStore, let asset = photo.asset {
                    thumbnail = await thumbnailStore.thumbnail(assetID: asset.id, originalRelativePath: asset.originalRelativePath)
                }
            }
    }
}
