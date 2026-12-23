import AppKit
import BenchBookModel
import SwiftUI

/// The zoomable, pannable image with its note boxes.
struct ImageCanvas: NSViewRepresentable {
    let image: CGImage
    let notes: [NoteBox]
    /// When false the image is shown clean and boxes can't be clicked.
    var showsBoxes = true
    /// What drawing makes: a box or an oval.
    var newShape: MarkupShape = .box
    @Binding var selection: UUID?
    let controller: ImageCanvasController
    var onCreate: (CGRect) -> Void
    var onMove: (UUID, CGRect) -> Void
    var onDelete: (UUID) -> Void
    /// Any click in the image, e.g. to make its pane the active one.
    var onClick: () -> Void = {}
    /// A double-click on the image away from any box.
    var onDoubleClick: (() -> Void)?

    final class Coordinator {
        var magnifyObserver: NSObjectProtocol?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    static func dismantleNSView(_ scrollView: NSScrollView, coordinator: Coordinator) {
        if let observer = coordinator.magnifyObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = FittingScrollView()
        scrollView.contentView = CenteringClipView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.allowsMagnification = true
        scrollView.minMagnification = ImageCanvasController.minimumMagnification
        scrollView.maxMagnification = ImageCanvasController.maximumMagnification
        scrollView.backgroundColor = .underPageBackgroundColor
        scrollView.drawsBackground = true
        scrollView.controller = controller

        let document = CanvasDocumentView(image: image)
        scrollView.documentView = document
        controller.scrollView = scrollView
        controller.showNewImage()

        context.coordinator.magnifyObserver = NotificationCenter.default.addObserver(
            forName: NSScrollView.didEndLiveMagnifyNotification, object: scrollView, queue: .main
        ) { [weak controller] _ in
            MainActor.assumeIsolated { controller?.userDidZoom() }
        }
        update(document.overlay)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let document = scrollView.documentView as? CanvasDocumentView else { return }
        if document.image !== image {
            document.setImage(image)
            controller.showNewImage()
        }
        update(document.overlay)
    }

    private func update(_ overlay: NoteOverlayView) {
        overlay.notes = notes
        overlay.showsBoxes = showsBoxes
        overlay.newShape = newShape
        overlay.selectedID = selection
        overlay.isDrawing = controller.isDrawing
        overlay.onSelect = { id in selection = id }
        overlay.onCreate = onCreate
        overlay.onMove = onMove
        overlay.onDelete = onDelete
        overlay.onFinishDrawing = { controller.isDrawing = false }
        overlay.onClick = onClick
        overlay.onDoubleClick = onDoubleClick
    }
}

// MARK: - AppKit views
