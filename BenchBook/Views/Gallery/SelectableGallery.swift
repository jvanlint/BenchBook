import AppKit
import SwiftUI

/// A scrolling gallery whose tiles select as in Finder, driven by a
/// `GallerySelection`. The caller lays out the tiles, each marked with
/// `.galleryTile`; this view adds clicking and dragging across empty space,
/// auto-scrolling, Select All, Esc and the Delete key.
struct SelectableGallery<Content: View>: View {
    let selection: GallerySelection
    /// Every tile in grid order.
    let order: [UUID]
    var focusedID: FocusState<UUID?>.Binding
    @ViewBuilder let content: Content

    @Environment(\.appearsActive) private var appearsActive

    var body: some View {
        @Bindable var selection = selection
        ScrollViewReader { proxy in
            ScrollView {
                content
                    .padding(20)
                    .frame(maxWidth: .infinity, minHeight: selection.viewportHeight, alignment: .topLeading)
                    // Clicking between tiles clears the selection; dragging there
                    // draws a selection rectangle.
                    .background {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture { selection.clear() }
                            .gesture(rectangleDrag)
                    }
                    .overlay(alignment: .topLeading) {
                        if let rectangle = selection.rectangle {
                            Rectangle()
                                .fill(Color.secondary.opacity(0.15))
                                .overlay { Rectangle().strokeBorder(Color.secondary.opacity(0.7), lineWidth: 1) }
                                .frame(width: rectangle.width, height: rectangle.height)
                                .offset(x: rectangle.minX, y: rectangle.minY)
                                .allowsHitTesting(false)
                        }
                    }
                    .coordinateSpace(.named(GallerySelection.coordinateSpace))
            }
            .background { ViewAnchor { selection.marquee.galleryView = $0 } }
            .onAppear(perform: watchClicks)
            .onDisappear {
                selection.marquee.stopWatchingClicks()
                selection.marquee.stop()
            }
            .scrollPosition($selection.scrollPosition)
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.containerSize.height - geometry.contentInsets.top - geometry.contentInsets.bottom
            } action: { _, height in
                selection.viewportHeight = height
            }
            .onScrollGeometryChange(for: ScrollGeometry.self) { $0 } action: { _, geometry in
                selection.marquee.scroll = geometry
            }
            // Positions of tiles out of view are out of date once the layout changes.
            .onScrollGeometryChange(for: CGFloat.self) { $0.containerSize.width } action: { _, _ in
                selection.marquee.forgetOffscreenFrames()
            }
            .onChange(of: order, initial: true) { _, order in
                selection.order = order
                selection.marquee.forgetOffscreenFrames()
            }
            .onCommand(#selector(NSResponder.selectAll(_:))) { selection.selectAll() }
            .onExitCommand { selection.clear() }
            .onChange(of: focusedID.wrappedValue, initial: true) { old, new in
                selection.focusedID = new
                guard NSApp.currentEvent?.type == .keyDown else { return }
                if let new {
                    // Moving focus with the keyboard, e.g. Tab, selects that
                    // tile alone. The arrow keys have already chosen the selection.
                    if !selection.selected.contains(new) { selection.selectOnly(new) }
                } else if old != nil {
                    // Focus moving from a tile to somewhere else, e.g. ⌘F to
                    // search. A click can also drop tile focus, as macOS won't
                    // always let a click focus a tile; `watchClicks` handles those.
                    selection.wasClicked = false
                }
            }
            .onChange(of: appearsActive, initial: true) { _, active in selection.windowIsActive = active }
            .onChange(of: selection.scrollTarget, initial: true) { _, id in
                guard let id else { return }
                withAnimation { proxy.scrollTo(id, anchor: .center) }
                selection.scrollTarget = nil
            }
            // The arrow keys moved: focus that tile and scroll just enough to show it.
            .onChange(of: selection.focusRequest) { _, id in
                guard let id else { return }
                focusedID.wrappedValue = id
                proxy.scrollTo(id)
                selection.focusRequest = nil
            }
        }
    }

    private var rectangleDrag: some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named(GallerySelection.coordinateSpace))
            .onChanged { value in
                let flags = NSEvent.modifierFlags
                selection.drag(from: value.startLocation, to: value.location,
                               command: flags.contains(.command), shift: flags.contains(.shift))
            }
            .onEnded { _ in selection.endDrag() }
    }

    /// Notes whether each click in this window lands in the gallery, and
    /// handles Delete, ⌘A and the arrow keys while it does. Tiles only get
    /// keys while one has keyboard focus, which a click or a selection
    /// rectangle often doesn't give them.
    private func watchClicks() {
        let marquee = selection.marquee
        marquee.stopWatchingClicks()
        marquee.clickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak selection] event in
            MainActor.assumeIsolated {
                if let selection, let gallery = selection.marquee.galleryView, event.window === gallery.window {
                    let inside = gallery.bounds.contains(gallery.convert(event.locationInWindow, from: nil))
                    if selection.wasClicked != inside { selection.wasClicked = inside }
                }
            }
            return event
        }
        marquee.commandKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak selection] event in
            MainActor.assumeIsolated { selection.map { Self.handleKey(event, in: $0) } ?? false } ? nil : event
        }
    }

    /// Delete, Forward Delete or ⌘Delete asks to delete the selected tiles;
    /// ⌘A selects them all; the arrow keys move, and ⇧ with them extends
    /// the selection. Only while the gallery is in use and no text field is
    /// being typed in. Returns whether it handled the key.
    private static func handleKey(_ event: NSEvent, in selection: GallerySelection) -> Bool {
        guard let gallery = selection.marquee.galleryView, let window = gallery.window,
              event.window === window, window.isKeyWindow,
              !(window.firstResponder is NSText)  // typing in a field
        else { return false }
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        switch event.keyCode {
        case 51, 117:  // Delete, Forward Delete
            guard modifiers.isEmpty || modifiers == .command, let targets = selection.deleteKeyTargets() else { return false }
            selection.pendingDeletion = targets
            return true
        case 0 where modifiers == .command && event.charactersIgnoringModifiers?.lowercased() == "a":
            guard selection.isActive else { return false }
            selection.selectAll()
            return true
        case 123, 124, 125, 126:  // ←, →, ↓, ↑
            guard modifiers.isEmpty || modifiers == .shift, selection.isActive, selection.rectangle == nil else { return false }
            let direction: GallerySelection.Direction = switch event.keyCode {
            case 123: .left
            case 124: .right
            case 125: .down
            default: .up
            }
            selection.move(direction, extending: modifiers == .shift)
            return true
        default:
            return false
        }
    }
}

extension View {
    /// Makes this view a tile of a `SelectableGallery`: it can be focused,
    /// clicked, ⌘- and ⇧-clicked, double-clicked to open, deleted, and
    /// reached by a selection rectangle.
    func galleryTile(_ id: UUID, selection: GallerySelection, focusedID: FocusState<UUID?>.Binding,
                     onOpen: @escaping () -> Void) -> some View {
        modifier(GalleryTile(id: id, selection: selection, focusedID: focusedID, onOpen: onOpen))
    }
}

private struct GalleryTile: ViewModifier {
    let id: UUID
    let selection: GallerySelection
    var focusedID: FocusState<UUID?>.Binding
    let onOpen: () -> Void

    func body(content: Content) -> some View {
        content
            .id(id)
            .focusable()
            .focused(focusedID, equals: id)
            .onTapGesture(count: 2, perform: onOpen)
            .onTapGesture(perform: click)
            .onDeleteCommand { selection.pendingDeletion = selection.targets(for: id) }
            // Where each tile is, for selection rectangles. Kept after it
            // scrolls away, as the rectangle may still reach it.
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(GallerySelection.coordinateSpace)) } action: { frame in
                selection.marquee.frames[id] = frame
            }
            .onAppear { selection.marquee.onScreen.insert(id) }
            .onDisappear { selection.marquee.onScreen.remove(id) }
    }

    private func click() {
        let flags = NSEvent.modifierFlags
        focusedID.wrappedValue = id
        selection.click(id, command: flags.contains(.command), shift: flags.contains(.shift))
    }
}
