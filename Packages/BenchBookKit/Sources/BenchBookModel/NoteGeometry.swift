import CoreGraphics

/// Converts note boxes between stored fractions (0...1 of the image) and
/// image pixels, and works out what a click hits.
public nonisolated enum NoteGeometry {
    /// Boxes smaller than this, in image pixels, are treated as accidental clicks.
    public static let minimumSide: CGFloat = 8

    public enum Handle: CaseIterable {
        case topLeft, topRight, bottomLeft, bottomRight
    }

    /// Fractions → pixel rect in an image of `imageSize` (top-left origin).
    public static func pixelRect(x: Double, y: Double, width: Double, height: Double, in imageSize: CGSize) -> CGRect {
        CGRect(
            x: x * imageSize.width,
            y: y * imageSize.height,
            width: width * imageSize.width,
            height: height * imageSize.height
        )
    }

    /// Pixel rect → fractions, clamped so the box stays inside the image.
    public static func fractions(of rect: CGRect, in imageSize: CGSize) -> (x: Double, y: Double, width: Double, height: Double) {
        let clamped = clamp(rect, to: imageSize)
        guard imageSize.width > 0, imageSize.height > 0 else { return (0, 0, 0, 0) }
        return (
            clamped.minX / imageSize.width,
            clamped.minY / imageSize.height,
            clamped.width / imageSize.width,
            clamped.height / imageSize.height
        )
    }

    /// Keeps `rect` within the image, preserving its size where possible.
    public static func clamp(_ rect: CGRect, to imageSize: CGSize) -> CGRect {
        let bounds = CGRect(origin: .zero, size: imageSize)
        var r = rect.standardized
        r.size.width = min(r.width, bounds.width)
        r.size.height = min(r.height, bounds.height)
        r.origin.x = min(max(r.minX, 0), bounds.maxX - r.width)
        r.origin.y = min(max(r.minY, 0), bounds.maxY - r.height)
        return r
    }

    /// The rect spanned by a drag from `start` to `end`, limited to the image.
    /// `square` (Shift held) keeps it square, so an oval is a circle: the
    /// shorter side wins, growing from `start` towards `end`.
    public static func rect(from start: CGPoint, to end: CGPoint, in imageSize: CGSize, square: Bool = false) -> CGRect {
        let bounds = CGRect(origin: .zero, size: imageSize)
        func inside(_ p: CGPoint) -> CGPoint {
            CGPoint(x: min(max(p.x, bounds.minX), bounds.maxX), y: min(max(p.y, bounds.minY), bounds.maxY))
        }
        let a = inside(start)
        var b = inside(end)
        if square {
            // Both corners are inside the image, so a square between them is too.
            let side = min(abs(b.x - a.x), abs(b.y - a.y))
            b = CGPoint(x: a.x + (b.x < a.x ? -side : side), y: a.y + (b.y < a.y ? -side : side))
        }
        return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    /// Whether a click at `point` hits a markup: anywhere in a box, but only
    /// inside an oval's outline, not the corners around it.
    public static func contains(_ point: CGPoint, in rect: CGRect, shape: MarkupShape, tolerance: CGFloat) -> Bool {
        let outer = rect.insetBy(dx: -tolerance / 2, dy: -tolerance / 2)
        switch shape {
        case .box:
            return outer.contains(point)
        case .oval:
            guard outer.width > 0, outer.height > 0 else { return false }
            let dx = (point.x - outer.midX) / (outer.width / 2)
            let dy = (point.y - outer.midY) / (outer.height / 2)
            return dx * dx + dy * dy <= 1
        }
    }

    /// Where the number badge goes, top-left origin: a box's top-left
    /// corner, or the point on an oval's outline towards its top-left.
    public static func badgeAnchor(for rect: CGRect, shape: MarkupShape) -> CGPoint {
        switch shape {
        case .box:
            return CGPoint(x: rect.minX, y: rect.minY)
        case .oval:
            let factor = 1 - 1 / 2.0.squareRoot()
            return CGPoint(x: rect.minX + rect.width / 2 * factor, y: rect.minY + rect.height / 2 * factor)
        }
    }

    public static func isLargeEnough(_ rect: CGRect) -> Bool {
        rect.width >= minimumSide && rect.height >= minimumSide
    }

    public static func point(of handle: Handle, in rect: CGRect) -> CGPoint {
        switch handle {
        case .topLeft: CGPoint(x: rect.minX, y: rect.minY)
        case .topRight: CGPoint(x: rect.maxX, y: rect.minY)
        case .bottomLeft: CGPoint(x: rect.minX, y: rect.maxY)
        case .bottomRight: CGPoint(x: rect.maxX, y: rect.maxY)
        }
    }

    /// The handle within `tolerance` of `point`, if any.
    public static func handle(at point: CGPoint, in rect: CGRect, tolerance: CGFloat) -> Handle? {
        Handle.allCases.first { handle in
            let p = self.point(of: handle, in: rect)
            return abs(p.x - point.x) <= tolerance && abs(p.y - point.y) <= tolerance
        }
    }

    /// `rect` with `handle` dragged to `point`; the opposite corner stays put.
    /// `square` keeps it square, as when drawing.
    public static func resize(_ rect: CGRect, moving handle: Handle, to point: CGPoint, in imageSize: CGSize,
                              square: Bool = false) -> CGRect {
        let anchor: CGPoint = switch handle {
        case .topLeft: CGPoint(x: rect.maxX, y: rect.maxY)
        case .topRight: CGPoint(x: rect.minX, y: rect.maxY)
        case .bottomLeft: CGPoint(x: rect.maxX, y: rect.minY)
        case .bottomRight: CGPoint(x: rect.minX, y: rect.minY)
        }
        return self.rect(from: anchor, to: point, in: imageSize, square: square)
    }
}
