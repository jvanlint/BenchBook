import AppKit
import Testing
@testable import BenchBook

@Suite(.tags(.appKit))
@MainActor
struct WindowFrameAutosaveTests {
    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 400, height: 300),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        return window
    }

    @Test func savesFrameChangesAndRestoresThemInTheNextWindow() async throws {
        let suite = try TemporaryDefaults()
        let defaults = suite.defaults
        let name = "Main"

        // First launch: the user resizes and moves the window.
        let first = makeWindow()
        defer { first.close() }
        let firstView = WindowFrameAutosaveView(name: name, defaults: defaults)
        first.contentView?.addSubview(firstView)
        await firstView.placement?.value
        let chosen = NSRect(x: 150, y: 120, width: 900, height: 640)
        first.setFrame(chosen, display: false)
        #expect(defaults.string(forKey: firstView.defaultsKey) != nil)
        first.close()  // saves the frame, as at quit

        // Next launch: the window opens at the default size, then the saved
        // frame is applied after SwiftUI would have placed it.
        let second = makeWindow()
        defer { second.close() }
        let secondView = WindowFrameAutosaveView(name: name, defaults: defaults)
        second.contentView?.addSubview(secondView)
        #expect(second.frame.size != chosen.size)
        await secondView.placement?.value
        #expect(second.frame.size == chosen.size)
    }

    /// Placing the window at its default frame mustn't overwrite the saved one.
    @Test func initialPlacementIsNotSaved() throws {
        let suite = try TemporaryDefaults()
        let defaults = suite.defaults

        let window = makeWindow()
        defer { window.close() }
        let view = WindowFrameAutosaveView(name: "Main", defaults: defaults)
        window.contentView?.addSubview(view)
        window.setFrame(NSRect(x: 0, y: 0, width: 500, height: 400), display: false)  // as SwiftUI does
        #expect(defaults.string(forKey: view.defaultsKey) == nil)
    }
}
