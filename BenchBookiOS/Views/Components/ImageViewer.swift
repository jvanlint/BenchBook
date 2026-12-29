import BenchBookModel
import BenchBookServices
import BenchBookUI
import SwiftData
import SwiftUI
import UIKit

/// An image to open full size: a build photo or an image reference.
enum ImageRoute: Hashable {
    case buildPhoto(UUID)
    case reference(UUID)

    var id: UUID {
        switch self {
        case .buildPhoto(let id), .reference(let id): id
        }
    }
}

/// The image a route names, with Previous and Next through the project's
/// images in the order the project shows them, and its notes.
struct ImageRouteView: View {
    let route: ImageRoute

    @Environment(\.modelContext) private var modelContext
    @Environment(\.libraryChanges) private var changes
    @State private var currentID: UUID?
    @State private var isShowingNotes = false

    var body: some View {
        _ = changes?.generation
        let id = currentID ?? route.id
        return Group {
            if let image = ViewerImage.find(id, in: modelContext) {
                viewer(image)
            } else {
                ContentUnavailableView("Image Deleted", systemImage: "photo")
            }
        }
    }

    private func viewer(_ image: ViewerImage) -> some View {
        let siblings = image.siblingIDs
        let index = siblings.firstIndex(of: image.id)
        let notes = image.sortedImageNotes
        return OriginalImageView(asset: image.asset)
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle(image.displayTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .bottomBar) {
                    Button("Previous Image", systemImage: "chevron.left") {
                        if let index, index > 0 { currentID = siblings[index - 1] }
                    }
                    .disabled((index ?? 0) == 0)
                    Spacer()
                    if !notes.isEmpty {
                        Button("\(notes.count) Notes", systemImage: "text.bubble") { isShowingNotes = true }
                    }
                    Spacer()
                    Button("Next Image", systemImage: "chevron.right") {
                        if let index, index + 1 < siblings.count { currentID = siblings[index + 1] }
                    }
                    .disabled(index.map { $0 + 1 >= siblings.count } ?? true)
                }
            }
            .sheet(isPresented: $isShowingNotes) {
                NavigationStack {
                    List(Array(notes.enumerated()), id: \.element.id) { number, note in
                        Label {
                            Text(note.text.isEmpty ? String(localized: "No text") : note.text)
                        } icon: {
                            Text("\(number + 1)")
                                .font(.caption.bold())
                                .frame(width: 22, height: 22)
                                .background(.yellow, in: .circle)
                        }
                    }
                    .navigationTitle("Notes")
                    .navigationBarTitleDisplayMode(.inline)
                }
                .presentationDetents([.medium, .large])
            }
    }
}

/// A file's original, full size, to zoom and pan. Shows its thumbnail while
/// the original loads.
struct OriginalImageView: View {
    let asset: ManagedAsset?

    @Environment(\.assetLibrary) private var library
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color(.systemBackground)
            if let image {
                ZoomableImage(image: image)
            } else {
                AssetThumbnailImage(asset: asset, contentMode: .fit) {
                    ProgressView()
                }
            }
        }
        .task(id: asset?.id) {
            image = nil
            guard let asset else { return }
            let url = library.ensureOriginal(for: asset)
            image = await Task.detached(priority: .userInitiated) {
                UIImage(contentsOfFile: url.path)?.preparingForDisplay()
            }.value
        }
    }
}

/// An image in a scroll view that pinches to zoom and double-taps to zoom in
/// or out.
private struct ZoomableImage: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> UIScrollView {
        let scrollView = UIScrollView()
        scrollView.delegate = context.coordinator
        scrollView.maximumZoomScale = 6
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        scrollView.addSubview(imageView)
        context.coordinator.imageView = imageView
        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.doubleTapped(_:)))
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)
        return scrollView
    }

    func updateUIView(_ scrollView: UIScrollView, context: Context) {
        if context.coordinator.imageView?.image !== image {
            context.coordinator.imageView?.image = image
            scrollView.zoomScale = 1
        }
        context.coordinator.layout(in: scrollView)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        var imageView: UIImageView?

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

        func scrollViewDidZoom(_ scrollView: UIScrollView) { center(in: scrollView) }

        /// Fits the image to the view at zoom 1, then centres it.
        func layout(in scrollView: UIScrollView) {
            guard let imageView, let image = imageView.image, scrollView.bounds.width > 0 else { return }
            if scrollView.zoomScale == 1 {
                let bounds = scrollView.bounds.size
                let scale = min(bounds.width / image.size.width, bounds.height / image.size.height)
                imageView.frame = CGRect(origin: .zero, size: CGSize(width: image.size.width * scale,
                                                                     height: image.size.height * scale))
                scrollView.contentSize = imageView.frame.size
            }
            center(in: scrollView)
        }

        private func center(in scrollView: UIScrollView) {
            guard let imageView else { return }
            let bounds = scrollView.bounds.size
            let content = imageView.frame.size
            scrollView.contentInset = UIEdgeInsets(
                top: max(0, (bounds.height - content.height) / 2), left: max(0, (bounds.width - content.width) / 2),
                bottom: 0, right: 0
            )
        }

        @objc func doubleTapped(_ gesture: UITapGestureRecognizer) {
            guard let scrollView = gesture.view as? UIScrollView else { return }
            if scrollView.zoomScale > 1 {
                scrollView.setZoomScale(1, animated: true)
            } else if let imageView {
                let point = gesture.location(in: imageView)
                scrollView.zoom(to: CGRect(x: point.x - 60, y: point.y - 60, width: 120, height: 120), animated: true)
            }
        }
    }
}
