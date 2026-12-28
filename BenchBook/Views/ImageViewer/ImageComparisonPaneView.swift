import AppKit
import BenchBookCore
import BenchBookModel
import BenchBookUI
import SwiftUI

/// One image in the comparison window, with a title bar.
struct ImageComparisonPaneView: View {
    struct Actions {
        var activate: () -> Void
        var toggleExpanded: () -> Void
        var remove: () -> Void
        var create: (CGRect) -> Void
        var move: (UUID, CGRect) -> Void
        var delete: (UUID) -> Void
    }

    let item: ViewerImage
    @Bindable var pane: ImageComparisonPane
    /// The image the toolbar and Notes panel act on.
    let isActive: Bool
    let isExpanded: Bool
    /// More than one image in the window.
    let isComparing: Bool
    let showsBoxes: Bool
    let isDropTarget: Bool
    let actions: Actions
    @AppStorage(MarkupShape.storageKey) private var newShape = MarkupShape.box

    @Environment(\.assetLibrary) private var assetLibrary

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(nsColor: .underPageBackgroundColor))
        .overlay {
            if isActive {
                Rectangle()
                    .strokeBorder(Color.accentColor, lineWidth: 2)
                    .allowsHitTesting(false)
            }
        }
        .overlay {
            if isDropTarget {
                ZStack {
                    Color.accentColor.opacity(0.18)
                    Label("Replace This Image", systemImage: "arrow.left.arrow.right")
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.regularMaterial, in: Capsule())
                }
                .allowsHitTesting(false)
            }
        }
        .task(id: item.id) { await load() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(item.displayTitle)
    }

    private var header: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Text(item.displayTitle)
                    .fontWeight(isActive ? .semibold : .regular)
                    .layoutPriority(1)
                if let project = item.project?.name {
                    Text(project)
                        .foregroundStyle(.secondary)
                }
            }
            .font(.callout)
            .lineLimit(1)
            .truncationMode(.middle)
            .frame(maxWidth: .infinity, alignment: .leading)

            if isComparing {
                Button(
                    isExpanded ? "Show All Images" : "Fill Window",
                    systemImage: isExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                    action: actions.toggleExpanded
                )
                .help(isExpanded ? "Show all the images again (or double-click the image)" : "Show only this image (or double-click it)")

                Button("Remove from Comparison", systemImage: "xmark", action: actions.remove)
                    .help("Remove this image from the window")
            }
        }
        .buttonStyle(.borderless)
        .labelStyle(.iconOnly)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.bar)
        .contentShape(Rectangle())
        .onTapGesture { actions.activate() }
    }

    @ViewBuilder
    private var content: some View {
        if let image = pane.image {
            ImageCanvas(
                image: image,
                notes: NoteBox.boxes(for: item.sortedImageNotes, in: pane.imageSize),
                showsBoxes: showsBoxes,
                newShape: newShape,
                selection: $pane.selection,
                controller: pane.controller,
                onCreate: actions.create,
                onMove: actions.move,
                onDelete: actions.delete,
                onClick: actions.activate,
                onDoubleClick: isComparing ? actions.toggleExpanded : nil
            )
        } else if let loadError = pane.loadError {
            ContentUnavailableView("Can't Show Image", systemImage: "exclamationmark.triangle", description: Text(loadError))
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// Once per pane; the pane keeps the image when the layout changes.
    private func load() async {
        guard pane.loaded == nil, pane.loadError == nil else { return }
        do {
            pane.loaded = try await ImageLoader.load(item, from: assetLibrary)
        } catch {
            pane.loadError = error.localizedDescription
        }
    }
}
