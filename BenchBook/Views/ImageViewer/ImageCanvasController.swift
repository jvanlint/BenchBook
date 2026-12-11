import AppKit
import BenchBookServices

/// Lets SwiftUI controls drive the canvas (zoom, draw mode) and shows the zoom level.
@Observable
final class ImageCanvasController {
    /// 100% means one image pixel per screen pixel.
    private(set) var zoomPercent = 100
    var isDrawing = false
    /// While true, the image refits whenever the window resizes.
    private(set) var isFitting = true
    /// Set when an image should open at actual size; applied at the next
    /// layout, once the scroll view has its size.
    @ObservationIgnored var opensAtActualSizePending = false
    /// Whether images open at actual size; from Settings, replaceable in tests.
    @ObservationIgnored var opensAtActualSize: () -> Bool = { AppSettings.opensImagesAtActualSize() }

    @ObservationIgnored weak var scrollView: NSScrollView?

    static let minimumMagnification: CGFloat = 0.02
    static let maximumMagnification: CGFloat = 16

    func zoomIn() { zoom(by: 1.5) }
    func zoomOut() { zoom(by: 1 / 1.5) }

    func zoomToFit() {
        isFitting = true
        fit()
    }

    /// One image pixel per screen pixel. `centered` shows the middle of the
    /// image, as when one opens; otherwise the view zooms about its centre.
    func actualSize(centered: Bool = false) {
        guard let scrollView else { return }
        isFitting = false
        let scale = 1 / backingScale(of: scrollView)
        if centered, let document = scrollView.documentView {
            scrollView.setMagnification(clamp(scale), centeredAt: CGPoint(x: document.bounds.midX, y: document.bounds.midY))
            updateZoomPercent()
        } else {
            setMagnification(scale, in: scrollView)
        }
    }

    /// Zooms so the box (image pixels) fills most of the view, centred.
    func zoom(toPixelRect rect: CGRect) {
        guard let scrollView, let document = scrollView.documentView else { return }
        isFitting = false
        let margin = max(rect.width, rect.height, 80) * 0.5
        let target = rect.insetBy(dx: -margin, dy: -margin).intersection(document.bounds)
        scrollView.magnify(toFit: target.isEmpty ? rect : target)
        if scrollView.magnification > Self.maximumMagnification {
            setMagnification(Self.maximumMagnification, in: scrollView)
        }
        updateZoomPercent()
    }

    /// How a newly shown image starts: fitted, or at actual size (Settings).
    func showNewImage() {
        if opensAtActualSize() {
            isFitting = false
            if let size = scrollView?.contentSize, size.width > 0, size.height > 0 {
                actualSize(centered: true)
            } else {
                opensAtActualSizePending = true
            }
        } else {
            opensAtActualSizePending = false
            zoomToFit()
        }
    }

    func fit() {
        guard let scrollView, let document = scrollView.documentView,
              document.bounds.width > 0, document.bounds.height > 0
        else { return }
        let available = scrollView.contentSize
        let scale = min(available.width / document.bounds.width, available.height / document.bounds.height)
        scrollView.magnification = clamp(scale)
        updateZoomPercent()
    }

    func userDidZoom() {
        isFitting = false
        updateZoomPercent()
    }

    /// Zooms keeping `point` (document coordinates) under the pointer.
    func zoom(by factor: CGFloat, around point: CGPoint) {
        guard let scrollView else { return }
        isFitting = false
        scrollView.setMagnification(clamp(scrollView.magnification * factor), centeredAt: point)
        updateZoomPercent()
    }

    private func zoom(by factor: CGFloat) {
        guard let scrollView else { return }
        isFitting = false
        setMagnification(scrollView.magnification * factor, in: scrollView)
    }

    private func setMagnification(_ value: CGFloat, in scrollView: NSScrollView) {
        let center = CGPoint(x: scrollView.documentVisibleRect.midX, y: scrollView.documentVisibleRect.midY)
        scrollView.setMagnification(clamp(value), centeredAt: center)
        updateZoomPercent()
    }

    func updateZoomPercent() {
        guard let scrollView else { return }
        zoomPercent = Int((scrollView.magnification * backingScale(of: scrollView) * 100).rounded())
        (scrollView.documentView as? CanvasDocumentView)?.overlay.needsDisplay = true
    }

    private func clamp(_ value: CGFloat) -> CGFloat {
        min(max(value, Self.minimumMagnification), Self.maximumMagnification)
    }

    private func backingScale(of view: NSView) -> CGFloat {
        view.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
    }
}
