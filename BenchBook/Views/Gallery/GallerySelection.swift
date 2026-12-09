import Foundation
import SwiftUI

/// Selection in a gallery of tiles, as in Finder: click, ⌘-click and
/// ⇧-click, a selection rectangle dragged across empty space (with
/// auto-scrolling), Select All, Esc and Delete. References and Build Photos
/// each own one; `SelectableGallery` and `.galleryTile` connect it to the
/// grid, and each gallery keeps only its own menus and actions.
@Observable
final class GallerySelection {
    /// The name of the gallery's coordinate space, for tile positions.
    nonisolated static let coordinateSpace = "gallery"

    /// Selected tiles.
    var selected = Set<UUID>()
    /// Where a ⇧-click range starts.
    private(set) var anchorID: UUID?
    /// The tile with keyboard focus, mirrored from the gallery's focus state.
    var focusedID: UUID?
    /// Whether the window is in front.
    var windowIsActive = false
    /// The last click in this window was in the gallery, so its selection
    /// shows in the accent colour and Delete applies to it. Keyboard focus
    /// can't be used for this: macOS doesn't keep it on the gallery after a
    /// drag across empty space.
    var wasClicked = false
    /// The rectangle being dragged to select tiles, in grid coordinates.
    private(set) var rectangle: CGRect?
    /// Tiles waiting for the user to confirm deleting them.
    var pendingDeletion: [UUID] = []
    /// A tile to scroll to once, e.g. one found by search.
    var scrollTarget: UUID?
    /// A tile the arrow keys moved to, for the gallery to focus and scroll into view.
    var focusRequest: UUID?
    /// Tiles Project › Edit Tags… asked to tag, for the gallery to open its tag sheet.
    var tagEditRequest: [UUID]?
    var scrollPosition = ScrollPosition()
    /// So empty space below the last row can start a selection rectangle.
    var viewportHeight: CGFloat = 0

    /// Every tile in grid order, kept up to date by the gallery.
    @ObservationIgnored var order: [UUID] = []
    /// Tile positions and the drag in progress, kept out of observation so
    /// tiles appearing and the gallery scrolling don't redraw it.
    @ObservationIgnored let marquee = GalleryMarquee()

    /// Whether selected tiles show in the accent colour: the window is in
    /// front and the gallery, not the search field or sidebar, was used last.
    var isActive: Bool {
        windowIsActive && (focusedID != nil || wasClicked || rectangle != nil)
    }

    /// Selected tiles in grid order.
    var selectedInOrder: [UUID] {
        order.filter { selected.contains($0) }
    }

    /// What an action on `id` applies to: the whole selection when the tile
    /// is part of it, otherwise just that tile.
    func targets(for id: UUID) -> [UUID] {
        selected.contains(id) && selected.count > 1 ? selectedInOrder : [id]
    }

    // MARK: Clicks and keys

    /// ⌘ adds or removes the tile, ⇧ selects from the anchor to it, and a
    /// plain click selects it alone.
    func click(_ id: UUID, command: Bool, shift: Bool) {
        if command {
            if selected.contains(id) {
                selected.remove(id)
            } else {
                selected.insert(id)
            }
            anchorID = id
        } else if shift, let anchorID,
                  let start = order.firstIndex(of: anchorID),
                  let end = order.firstIndex(of: id) {
            selected = Set(order[min(start, end)...max(start, end)])
        } else {
            selectOnly(id)
        }
    }

    /// Selects just this tile, e.g. when keyboard focus moves to it.
    func selectOnly(_ id: UUID) {
        selected = [id]
        anchorID = id
    }

    /// Selects a tile found elsewhere, such as by search, and scrolls to it.
    func reveal(_ id: UUID) {
        focusedID = id
        selectOnly(id)
        scrollTarget = id
    }

    func selectAll() {
        selected = Set(order)
    }

    func clear() {
        selected = []
        anchorID = nil
    }

    /// Forgets tiles that have been deleted or moved away.
    func deselect(_ ids: some Sequence<UUID>) {
        selected.subtract(ids)
    }

    /// Project › Edit Tags…, on the selected tiles.
    func editTagsOfSelection() {
        if !selected.isEmpty { tagEditRequest = selectedInOrder }
    }

    /// What Delete applies to: the selection, or the focused tile when
    /// nothing is selected. Nil when Delete shouldn't ask now.
    func deleteKeyTargets() -> [UUID]? {
        guard isActive, rectangle == nil, pendingDeletion.isEmpty else { return nil }
        let targets = selected.isEmpty ? order.filter { $0 == focusedID } : selectedInOrder
        return targets.isEmpty ? nil : targets
    }

    // MARK: Arrow keys

    enum Direction {
        case left, right, up, down
    }

    /// Moves to the next tile in `direction`: ← and → through the grid in
    /// order, ↑ and ↓ to the nearest tile in the row above or below. With
    /// `extending` (⇧), the selection runs from the anchor to that tile;
    /// otherwise the tile is selected alone. With nothing focused or
    /// selected, the first tile is chosen. Returns the tile, or nil at an edge.
    @discardableResult
    func move(_ direction: Direction, extending: Bool) -> UUID? {
        let current = focusedID.flatMap { order.contains($0) ? $0 : nil } ?? selectedInOrder.last
        let target: UUID?
        if let current {
            target = neighbour(of: current, direction)
        } else {
            target = order.first
        }
        guard let target else { return nil }
        if extending, let from = anchorID ?? current,
           let start = order.firstIndex(of: from), let end = order.firstIndex(of: target) {
            selected = Set(order[min(start, end)...max(start, end)])
            anchorID = from
        } else {
            selectOnly(target)
        }
        focusRequest = target
        return target
    }

    private func neighbour(of id: UUID, _ direction: Direction) -> UUID? {
        guard let index = order.firstIndex(of: id) else { return nil }
        switch direction {
        case .left:
            return index > 0 ? order[index - 1] : nil
        case .right:
            return index + 1 < order.count ? order[index + 1] : nil
        case .up, .down:
            return tile(from: id, at: index, goingDown: direction == .down)
        }
    }

    /// The tile in the nearest row above or below whose middle is closest
    /// to this one's, from where the tiles are laid out. Without positions,
    /// it steps by the number of tiles in this tile's row.
    private func tile(from id: UUID, at index: Int, goingDown: Bool) -> UUID? {
        guard let frame = marquee.frames[id] else {
            let step = goingDown ? 1 : -1
            return order.indices.contains(index + step) ? order[index + step] : nil
        }
        let candidates = order.compactMap { other -> (id: UUID, frame: CGRect)? in
            guard other != id, let rect = marquee.frames[other] else { return nil }
            let isBeyond = goingDown ? rect.minY >= frame.maxY - 1 : rect.maxY <= frame.minY + 1
            return isBeyond ? (other, rect) : nil
        }
        // Tiles in a row can differ in height, so a row is the tiles that
        // overlap vertically. The nearest row first, then the closest tile across.
        let sameRow = { (a: CGRect, b: CGRect) in a.minY < b.maxY && a.maxY > b.minY }
        let rowDistance = { (rect: CGRect) in goingDown ? rect.minY - frame.maxY : frame.minY - rect.maxY }
        guard let nearest = candidates.min(by: { rowDistance($0.frame) < rowDistance($1.frame) }) else {
            let columns = max(1, marquee.frames.values.filter { sameRow($0, frame) }.count)
            let next = index + (goingDown ? columns : -columns)
            return order.indices.contains(next) ? order[next] : nil
        }
        return candidates
            .filter { sameRow($0.frame, nearest.frame) }
            .min { abs($0.frame.midX - frame.midX) < abs($1.frame.midX - frame.midX) }?
            .id
    }

    // MARK: Selection rectangle

    /// Dragging across empty space selects the tiles the rectangle touches:
    /// ⇧ adds them to the selection, ⌘ flips them, Esc cancels.
    func drag(from start: CGPoint, to point: CGPoint, command: Bool, shift: Bool) {
        if marquee.drag == nil { beginDrag(at: start, command: command, shift: shift) }
        guard var drag = marquee.drag, !drag.isCancelled else { return }
        drag.pointerX = point.x
        drag.pointerYInView = point.y - (marquee.scroll?.visibleRect.minY ?? 0)
        marquee.drag = drag
        updateDrag(to: point)
        startAutoscroll()
    }

    private func beginDrag(at start: CGPoint, command: Bool, shift: Bool) {
        marquee.drag = GalleryMarquee.Drag(
            start: start,
            base: selected,
            mode: SelectionRectangle.Mode(command: command, shift: shift),
            pointerX: start.x,
            pointerYInView: start.y - (marquee.scroll?.visibleRect.minY ?? 0)
        )
        marquee.keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53 else { return event } // Escape
            MainActor.assumeIsolated { self?.cancelDrag() }
            return nil
        }
    }

    private func updateDrag(to point: CGPoint) {
        guard let drag = marquee.drag else { return }
        let rect = SelectionRectangle.rect(from: drag.start, to: point)
        rectangle = rect
        let hits = SelectionRectangle.hits(rect, frames: marquee.frames, among: order)
        let updated = SelectionRectangle.selection(base: drag.base, hits: hits, mode: drag.mode)
        if updated != selected { selected = updated }
    }

    /// Esc: puts back the selection from before the drag.
    func cancelDrag() {
        guard var drag = marquee.drag else { return }
        drag.isCancelled = true
        marquee.drag = drag
        selected = drag.base
        rectangle = nil
        marquee.stop()
    }

    func endDrag() {
        marquee.stop()
        // Like Finder, a ⇧-click range starts from what was selected.
        if marquee.drag?.isCancelled == false, let first = selectedInOrder.first {
            anchorID = first
        }
        marquee.drag = nil
        rectangle = nil
    }

    /// Scrolls while the pointer is held near or past the top or bottom,
    /// growing the rectangle with it.
    private func startAutoscroll() {
        guard marquee.autoscroll == nil else { return }
        marquee.autoscroll = Task { [weak self] in
            while !Task.isCancelled, self?.autoscrollStep() == true {
                try? await Task.sleep(for: .milliseconds(16))
            }
            // A cancelled loop may already have been replaced by a newer one.
            if !Task.isCancelled { self?.marquee.autoscroll = nil }
        }
    }

    /// One step of auto-scrolling; false once the pointer leaves the edges.
    private func autoscrollStep() -> Bool {
        guard let drag = marquee.drag, !drag.isCancelled, let scroll = marquee.scroll else { return false }
        let visible = scroll.visibleRect
        let pointerY = visible.minY + drag.pointerYInView
        let step = SelectionRectangle.autoscrollStep(pointerY: pointerY, visibleMinY: visible.minY, visibleMaxY: visible.maxY)
        guard step != 0 else { return false }
        let lowest = -scroll.contentInsets.top
        let highest = max(lowest, scroll.contentSize.height + scroll.contentInsets.bottom - scroll.containerSize.height)
        let offset = min(max(scroll.contentOffset.y + step, lowest), highest)
        if offset != scroll.contentOffset.y {
            scrollPosition.scrollTo(y: offset)
            updateDrag(to: CGPoint(x: drag.pointerX, y: pointerY + offset - scroll.contentOffset.y))
        }
        return true
    }
}
