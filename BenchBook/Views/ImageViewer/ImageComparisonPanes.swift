import BenchBookCore
import Foundation
import SwiftUI

/// One image in a comparison: its picture, zoom and selected note.
@Observable
final class ImageComparisonPane {
    var loaded: ImageLoader.Loaded?
    var loadError: String?
    let controller = ImageCanvasController()
    var selection: UUID?
    /// Set to a new note's ID to move the cursor into its text.
    var noteToFocus: UUID?

    var image: CGImage? { loaded?.image }

    var imageSize: CGSize {
        image.map { CGSize(width: $0.width, height: $0.height) } ?? .zero
    }
}

/// Each image's pane while the window is open, so zoom and loaded images
/// survive layout changes. Not observed: panes are made on first use,
/// while views update.
final class ImageComparisonPanes {
    private var panes: [UUID: ImageComparisonPane] = [:]

    func pane(for id: UUID) -> ImageComparisonPane {
        if let pane = panes[id] { return pane }
        let pane = ImageComparisonPane()
        panes[id] = pane
        return pane
    }

    func keep(only ids: [UUID]) {
        panes = panes.filter { ids.contains($0.key) }
    }
}
