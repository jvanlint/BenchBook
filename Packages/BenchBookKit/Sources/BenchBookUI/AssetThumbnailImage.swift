import BenchBookModel
import BenchBookServices
import SwiftUI

/// A file's thumbnail, filling its frame, with `placeholder` until it loads
/// or when there's no file or no thumbnail. Made from the original the first
/// time, which with iCloud may first need the file from the library.
public struct AssetThumbnailImage<Placeholder: View>: View {
    let asset: ManagedAsset?
    var contentMode: ContentMode
    let placeholder: Placeholder

    @Environment(\.thumbnailStore) private var thumbnails
    @State private var image: PlatformImage?

    public init(asset: ManagedAsset?, contentMode: ContentMode = .fill, @ViewBuilder placeholder: () -> Placeholder) {
        self.asset = asset
        self.contentMode = contentMode
        self.placeholder = placeholder()
    }

    public var body: some View {
        ZStack {
            if let image {
                Image(platformImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                placeholder
            }
        }
        .task(id: asset?.id) {
            guard let asset, let thumbnails else {
                image = nil
                return
            }
            image = await thumbnails.thumbnail(for: asset)
        }
    }
}

extension AssetThumbnailImage where Placeholder == Color {
    /// With a plain grey placeholder.
    public init(asset: ManagedAsset?, contentMode: ContentMode = .fill) {
        self.init(asset: asset, contentMode: contentMode) { Color.secondary.opacity(0.15) }
    }
}
