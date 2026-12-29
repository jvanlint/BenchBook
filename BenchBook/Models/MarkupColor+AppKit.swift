import AppKit
import BenchBookModel
import BenchBookServices

/// Markup colours as AppKit draws them.
extension MarkupColor {
    nonisolated var nsColor: NSColor { platformColor }

    /// A filled circle for menus, drawn in colour rather than as a template.
    @MainActor
    var swatch: NSImage {
        let color = nsColor
        let image = NSImage(size: NSSize(width: 12, height: 12), flipped: false) { rect in
            color.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5)).fill()
            NSColor.black.withAlphaComponent(0.2).setStroke()
            NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5)).stroke()
            return true
        }
        image.isTemplate = false
        return image
    }
}
