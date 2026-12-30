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
/// images in the order the project shows them, and its numbered note boxes.
struct ImageRouteView: View {
    let route: ImageRoute

    @Environment(\.modelContext) private var modelContext
    @Environment(\.libraryChanges) private var changes
    @State private var currentID: UUID?
    @State private var isShowingNotes = false
    @State private var selectedNoteID: UUID?
    @State private var focus: NoteFocus?
    @State private var showsBoxes = AppSettings.showsNoteBoxes()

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
        return OriginalImageView(asset: image.asset, notes: showsBoxes ? notes : [], focus: focus) { id in
            selectedNoteID = id
            isShowingNotes = true
        }
        .ignoresSafeArea(edges: .bottom)
        .navigationTitle(image.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !notes.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(showsBoxes ? "Hide Note Boxes" : "Show Note Boxes",
                           systemImage: showsBoxes ? "rectangle.dashed" : "rectangle.slash") {
                        showsBoxes.toggle()
                        UserDefaults.standard.set(showsBoxes, forKey: AppSettings.showsNoteBoxesKey)
                    }
                }
            }
            ToolbarItemGroup(placement: .bottomBar) {
                Button("Previous Image", systemImage: "chevron.left") {
                    if let index, index > 0 {
                        focus = nil
                        currentID = siblings[index - 1]
                    }
                }
                .disabled((index ?? 0) == 0)
                Spacer()
                if !notes.isEmpty {
                    Button("\(notes.count) Notes", systemImage: "text.bubble") {
                        selectedNoteID = nil
                        isShowingNotes = true
                    }
                }
                Spacer()
                Button("Next Image", systemImage: "chevron.right") {
                    if let index, index + 1 < siblings.count {
                        focus = nil
                        currentID = siblings[index + 1]
                    }
                }
                .disabled(index.map { $0 + 1 >= siblings.count } ?? true)
            }
        }
        .sheet(isPresented: $isShowingNotes) {
            NavigationStack {
                ScrollViewReader { proxy in
                    List(Array(notes.enumerated()), id: \.element.id) { number, note in
                        // Tapping a note closes the sheet and zooms to its box.
                        Button {
                            focus = NoteFocus(note: NoteFrame(note), request: (focus?.request ?? 0) + 1)
                            isShowingNotes = false
                        } label: {
                            Label {
                                Text(note.text.isEmpty ? String(localized: "No text") : note.text)
                                    .foregroundStyle(.primary)
                            } icon: {
                                Text("\(number + 1)")
                                    .font(.caption.bold())
                                    .foregroundStyle(.black)
                                    .frame(width: 22, height: 22)
                                    .background(.yellow, in: .circle)
                            }
                        }
                        .listRowBackground(note.id == selectedNoteID ? Color.yellow.opacity(0.2) : nil)
                    }
                    .onAppear {
                        if let selectedNoteID { proxy.scrollTo(selectedNoteID, anchor: .center) }
                    }
                }
                .navigationTitle("Notes")
                .navigationBarTitleDisplayMode(.inline)
            }
            .presentationDetents([.medium, .large])
        }
    }
}

/// A file's original, full size, to zoom and pan, with its note boxes drawn
/// over it. Shows its thumbnail while the original loads.
struct OriginalImageView: View {
    let asset: ManagedAsset?
    var notes: [Markup] = []
    var focus: NoteFocus?
    var onSelectNote: (UUID) -> Void = { _ in }

    @Environment(\.assetLibrary) private var library
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color(.systemBackground)
            if let image {
                ZoomableImage(image: image, notes: notes.map(NoteFrame.init), focus: focus, onSelectNote: onSelectNote)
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

/// A request to zoom to a note's box. `request` goes up on every tap, so
/// tapping the same note again zooms to it again.
struct NoteFocus: Equatable {
    let note: NoteFrame
    let request: Int
}

/// Where a note sits on its image, as fractions of the image, read once so
/// the UIKit views don't hold the model.
struct NoteFrame: Equatable {
    let id: UUID
    let x, y, width, height: Double
    let shape: MarkupShape

    init(_ note: Markup) {
        id = note.id
        x = note.x
        y = note.y
        width = note.width
        height = note.height
        shape = note.shape
    }
}

/// An image in a scroll view that pinches to zoom and double-taps to zoom in
/// or out. Note boxes are drawn on a layer above it, so their lines and
/// numbers stay the same size and sharp at any zoom.
private struct ZoomableImage: UIViewRepresentable {
    let image: UIImage
    var notes: [NoteFrame] = []
    var focus: NoteFocus?
    var onSelectNote: (UUID) -> Void = { _ in }

    func makeUIView(context: Context) -> UIView {
        let container = LayoutReportingView()
        let scrollView = UIScrollView()
        scrollView.delegate = context.coordinator
        scrollView.maximumZoomScale = 6
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.frame = container.bounds
        scrollView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        scrollView.addSubview(imageView)
        container.addSubview(scrollView)

        let overlay = NoteOverlayView(frame: container.bounds)
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.isUserInteractionEnabled = false
        overlay.isOpaque = false
        overlay.backgroundColor = .clear
        container.addSubview(overlay)

        context.coordinator.scrollView = scrollView
        context.coordinator.imageView = imageView
        context.coordinator.overlay = overlay
        // SwiftUI first updates the view before it has a size, so the image
        // is fitted again whenever the view is laid out. Without this it
        // stayed at full size with nothing to scroll until a pinch.
        container.onLayout = { [weak coordinator = context.coordinator] in
            guard let coordinator, let scrollView = coordinator.scrollView else { return }
            coordinator.layout(in: scrollView)
        }

        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.doubleTapped(_:)))
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        tap.require(toFail: doubleTap)
        scrollView.addGestureRecognizer(tap)
        return container
    }

    func updateUIView(_ container: UIView, context: Context) {
        let coordinator = context.coordinator
        coordinator.notes = notes
        coordinator.onSelectNote = onSelectNote
        guard let scrollView = coordinator.scrollView else { return }
        if coordinator.imageView?.image !== image {
            coordinator.imageView?.image = image
            scrollView.zoomScale = 1
        }
        coordinator.layout(in: scrollView)
        if focus != coordinator.focus {
            coordinator.focus = focus
            if let focus { coordinator.zoom(to: focus.note) }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        var scrollView: UIScrollView?
        var imageView: UIImageView?
        var overlay: NoteOverlayView?
        var notes: [NoteFrame] = [] { didSet { if notes != oldValue { updateOverlay() } } }
        var onSelectNote: (UUID) -> Void = { _ in }
        var focus: NoteFocus?

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            center(in: scrollView)
            updateOverlay()
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) { updateOverlay() }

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
            updateOverlay()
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

        /// The note boxes in the image view's own (unzoomed) coordinates.
        private var boxesInImage: [(frame: NoteFrame, box: NoteBox)] {
            guard let imageView else { return [] }
            let size = imageView.bounds.size
            return notes.enumerated().map { index, note in
                let rect = NoteGeometry.pixelRect(x: note.x, y: note.y, width: note.width, height: note.height, in: size)
                return (note, NoteBox(id: note.id, rect: rect, number: index + 1, shape: note.shape))
            }
        }

        /// Moves the boxes to where the image now is on screen.
        func updateOverlay() {
            guard let overlay, let imageView else { return }
            overlay.boxes = boxesInImage.map { _, box in
                var onScreen = box
                onScreen.rect = imageView.convert(box.rect, to: overlay)
                return onScreen
            }
        }

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            guard let imageView, let scrollView, !notes.isEmpty else { return }
            let point = gesture.location(in: imageView)
            // About 22 points on screen, whatever the zoom.
            let tolerance = 22 / scrollView.zoomScale
            // The last drawn is on top, so it wins.
            if let hit = boxesInImage.last(where: {
                NoteGeometry.contains(point, in: $0.box.rect, shape: $0.box.shape, tolerance: tolerance)
            }) {
                onSelectNote(hit.box.id)
            }
        }

        /// Zooms so the note's box, with a margin round it, fills the view.
        func zoom(to note: NoteFrame) {
            guard let scrollView, let imageView, imageView.bounds.width > 0 else { return }
            let rect = NoteGeometry.pixelRect(x: note.x, y: note.y, width: note.width, height: note.height,
                                              in: imageView.bounds.size)
            let margin = max(rect.width, rect.height) * 0.3 + 12
            scrollView.zoom(to: rect.insetBy(dx: -margin, dy: -margin), animated: true)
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

/// Tells its owner each time it lays out, so the image can be fitted to
/// its real size.
private final class LayoutReportingView: UIView {
    var onLayout: (() -> Void)?

    override func layoutSubviews() {
        super.layoutSubviews()
        onLayout?()
    }
}

/// Draws numbered note boxes and ovals in screen points, as the Mac viewer
/// does: a yellow outline with a dark halo, and a number badge at the
/// top-left.
private final class NoteOverlayView: UIView {
    var boxes: [NoteBox] = [] { didSet { if boxes != oldValue { setNeedsDisplay() } } }

    override func draw(_ rect: CGRect) {
        for box in boxes { draw(box) }
    }

    private static func path(for shape: MarkupShape, in rect: CGRect) -> UIBezierPath {
        switch shape {
        case .box: UIBezierPath(rect: rect)
        case .oval: UIBezierPath(ovalIn: rect)
        }
    }

    private func draw(_ note: NoteBox) {
        let rect = note.rect
        // A dark halo keeps boxes visible on bright skies and pale paint.
        let halo = Self.path(for: note.shape, in: rect)
        halo.lineWidth = 4
        UIColor.black.withAlphaComponent(0.45).setStroke()
        halo.stroke()

        let outline = Self.path(for: note.shape, in: rect)
        outline.lineWidth = 2
        UIColor.systemYellow.setStroke()
        outline.stroke()

        // Number badge at the top-left corner, or on an oval's edge there.
        let diameter: CGFloat = 22
        let anchor = NoteGeometry.badgeAnchor(for: rect, shape: note.shape)
        let inset = note.shape == .box ? diameter / 3 : diameter / 2
        let badge = CGRect(x: anchor.x - inset, y: anchor.y - inset, width: diameter, height: diameter)
        UIColor.systemYellow.setFill()
        UIBezierPath(ovalIn: badge).fill()
        let text = NSAttributedString(string: "\(note.number)", attributes: [
            .font: UIFont.systemFont(ofSize: 12, weight: .bold),
            .foregroundColor: UIColor.black,
        ])
        let size = text.size()
        text.draw(at: CGPoint(x: badge.midX - size.width / 2, y: badge.midY - size.height / 2))
    }
}
