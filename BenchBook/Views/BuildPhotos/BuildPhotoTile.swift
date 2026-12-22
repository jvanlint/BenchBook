import AppKit
import BenchBookCore
import BenchBookModel
import SwiftUI

/// One build photo in the grid: the photo, its caption or date, stage and tags.
struct BuildPhotoTile: View {
    let photo: BuildPhoto
    var isProjectPhoto = false
    var highlight: TileHighlight = .none

    @Environment(\.thumbnailStore) private var thumbnailStore
    @Environment(\.galleryTileSize) private var tileSize
    @State private var thumbnail: NSImage?

    private var isOnAccent: Bool { highlight == .emphasized }
    private static let textOnAccent = Color(nsColor: .alternateSelectedControlTextColor)

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: GalleryTileSize.previewHeight(tileSize))
                .overlay { preview }
                .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(alignment: .topTrailing) {
                    if isProjectPhoto {
                        ProjectPhotoBadge()
                    }
                }

            Text(photo.displayTitle)
                .lineLimit(2)
                .foregroundStyle(isOnAccent ? AnyShapeStyle(Self.textOnAccent) : AnyShapeStyle(.primary))

            Label(detailLine, systemImage: photo.stage.systemImage)
                .font(.caption)
                .foregroundStyle(isOnAccent ? AnyShapeStyle(Self.textOnAccent.opacity(0.8)) : AnyShapeStyle(.secondary))
                .lineLimit(1)

            if !photo.tags.isEmpty {
                TagChips(tags: photo.tags)
                    .padding(.top, 2)
                    .environment(\.backgroundProminence, isOnAccent ? .increased : .standard)
            }
        }
        .padding(8)
        .background(highlightColor, in: RoundedRectangle(cornerRadius: 10))
        .contentShape(RoundedRectangle(cornerRadius: 10))
        .task(id: photo.asset?.id) { await loadThumbnail() }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(highlight != .none ? .isSelected : [])
    }

    @ViewBuilder
    private var preview: some View {
        if let thumbnail {
            Image(nsImage: thumbnail)
                .resizable()
                .scaledToFill()
                .accessibilityHidden(true)
        } else {
            Image(systemName: "photo")
                .font(.system(size: 36))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
    }

    /// e.g. "WIP · 2 notes" or "Completed · 14:05".
    private var detailLine: String {
        var parts = [photo.stage.displayName]
        if photo.caption != nil {
            parts.append(photo.takenAt.formatted(date: .omitted, time: .shortened))
        }
        let count = photo.markups.count
        if count > 0 {
            parts.append(String(localized: "\(count) notes"))
        }
        return parts.joined(separator: " · ")
    }

    private var highlightColor: Color {
        switch highlight {
        case .none: .clear
        case .emphasized: Color(nsColor: .selectedContentBackgroundColor)
        case .unemphasized: Color(nsColor: .unemphasizedSelectedContentBackgroundColor)
        }
    }

    private func loadThumbnail() async {
        guard let thumbnailStore, let asset = photo.asset else { return }
        thumbnail = await thumbnailStore.thumbnail(assetID: asset.id, originalRelativePath: asset.originalRelativePath)
    }
}

/// The star on a build photo's or image reference's tile when it's the
/// project photo.
struct ProjectPhotoBadge: View {
    var body: some View {
        Image(systemName: "star.fill")
            .font(.caption)
            .foregroundStyle(.yellow)
            .padding(5)
            .background(.black.opacity(0.55), in: Circle())
            .padding(6)
            .help("Project photo")
            .accessibilityLabel("Project photo")
    }
}
