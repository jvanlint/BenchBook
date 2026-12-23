#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif
import CoreGraphics
import Foundation

/// What a markup is.
public nonisolated enum MarkupKind: String, CaseIterable, Sendable {
    case note, highlight, arrow

    public var displayName: String {
        switch self {
        case .note: String(localized: "Note", bundle: #bundle)
        case .highlight: String(localized: "Highlight", bundle: #bundle)
        case .arrow: String(localized: "Arrow", bundle: #bundle)
        }
    }

    public var systemImage: String {
        switch self {
        case .note: "note.text"
        case .highlight: "highlighter"
        case .arrow: "arrow.up.right"
        }
    }

    /// The colour new markups of this kind start with.
    public var defaultColor: MarkupColor {
        switch self {
        case .note, .highlight: .yellow
        case .arrow: .red
        }
    }
}

/// The outline of a markup on an image or build photo. A box is stored as
/// kind `note`, an oval as `ellipse`; versions before ovals read any other
/// kind as a note, so they show an oval as a box.
public nonisolated enum MarkupShape: String, CaseIterable, Sendable {
    case box, oval

    /// The `kindRaw` a markup of this shape is stored with.
    public var kindRaw: String {
        switch self {
        case .box: MarkupKind.note.rawValue
        case .oval: "ellipse"
        }
    }

    public init(kindRaw: String) {
        self = kindRaw == MarkupShape.oval.kindRaw ? .oval : .box
    }

    public var displayName: String {
        switch self {
        case .box: String(localized: "Box", bundle: #bundle)
        case .oval: String(localized: "Oval", bundle: #bundle)
        }
    }

    public var systemImage: String {
        switch self {
        case .box: "rectangle.dashed"
        case .oval: "circle.dashed"
        }
    }
}

/// The colours a markup can be, from the system palette.
public nonisolated enum MarkupColor: String, CaseIterable, Identifiable, Sendable {
    case yellow, orange, red, pink, green, blue

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .yellow: String(localized: "Yellow", bundle: #bundle)
        case .orange: String(localized: "Orange", bundle: #bundle)
        case .red: String(localized: "Red", bundle: #bundle)
        case .pink: String(localized: "Pink", bundle: #bundle)
        case .green: String(localized: "Green", bundle: #bundle)
        case .blue: String(localized: "Blue", bundle: #bundle)
        }
    }
}

/// Sizes and hit testing for markups, in page points.
public nonisolated enum MarkupGeometry {
    public static let noteWidth: CGFloat = 180
    public static let notePadding: CGFloat = 8
    public static let noteMinimumHeight: CGFloat = 32
    public static let noteFontSize: CGFloat = 12
    public static let highlightWidth: CGFloat = 14
    public static let arrowWidth: CGFloat = 3
    public static let arrowHeadLength: CGFloat = 14
    public static let badgeDiameter: CGFloat = 18
    /// Strokes shorter than this are treated as accidental clicks.
    public static let minimumStrokeLength: CGFloat = 8

    /// A note's size for its text, at its fixed width.
    public static func noteSize(for text: String) -> CGSize {
        let textWidth = noteWidth - notePadding * 2
        let bounds = NSAttributedString(string: text.isEmpty ? " " : text, attributes: noteTextAttributes)
            .boundingRect(with: CGSize(width: textWidth, height: .greatestFiniteMagnitude),
                          options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        return CGSize(width: noteWidth, height: max(noteMinimumHeight, ceil(bounds.height) + notePadding * 2))
    }

    public static var noteTextAttributes: [NSAttributedString.Key: Any] {
        #if canImport(AppKit)
        [.font: NSFont.systemFont(ofSize: noteFontSize), .foregroundColor: NSColor.black]
        #else
        [.font: UIFont.systemFont(ofSize: noteFontSize), .foregroundColor: UIColor.black]
        #endif
    }

    /// The area a stroke covers, including its width.
    public static func bounds(of points: [CGPoint], lineWidth: CGFloat) -> CGRect {
        guard let first = points.first else { return .null }
        var rect = CGRect(origin: first, size: .zero)
        for point in points.dropFirst() { rect = rect.union(CGRect(origin: point, size: .zero)) }
        return rect.insetBy(dx: -lineWidth / 2, dy: -lineWidth / 2)
    }

    public static func length(of points: [CGPoint]) -> CGFloat {
        zip(points, points.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
    }

    /// Drops points closer than `spacing` to the last kept one, keeping the end.
    public static func simplified(_ points: [CGPoint], spacing: CGFloat = 1.5) -> [CGPoint] {
        guard var last = points.first else { return [] }
        var result = [last]
        for point in points.dropFirst() where hypot(point.x - last.x, point.y - last.y) >= spacing {
            result.append(point)
            last = point
        }
        if let end = points.last, end != result.last { result.append(end) }
        return result
    }

    /// How far `point` is from the polyline through `points`.
    public static func distance(from point: CGPoint, to points: [CGPoint]) -> CGFloat {
        guard let first = points.first else { return .infinity }
        guard points.count > 1 else { return hypot(point.x - first.x, point.y - first.y) }
        return zip(points, points.dropFirst()).map { segmentDistance(point, $0.0, $0.1) }.min() ?? .infinity
    }

    private static func segmentDistance(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y
        let lengthSquared = dx * dx + dy * dy
        guard lengthSquared > 0 else { return hypot(p.x - a.x, p.y - a.y) }
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / lengthSquared))
        return hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
    }

    /// Whether a click at `point` lands on a markup. `tolerance` is in page
    /// points, so it can grow when zoomed out.
    public static func hits(_ point: CGPoint, kind: MarkupKind, rect: CGRect, points: [CGPoint], tolerance: CGFloat) -> Bool {
        switch kind {
        case .note:
            rect.insetBy(dx: -tolerance, dy: -tolerance).contains(point)
        case .highlight:
            distance(from: point, to: points) <= highlightWidth / 2 + tolerance
        case .arrow:
            distance(from: point, to: points) <= arrowWidth / 2 + tolerance
        }
    }

    /// `offset` limited so `rect` stays on the page.
    public static func clampedOffset(_ offset: CGSize, moving rect: CGRect, within page: CGRect) -> CGSize {
        let dx = min(max(offset.width, page.minX - rect.minX), page.maxX - rect.maxX)
        let dy = min(max(offset.height, page.minY - rect.minY), page.maxY - rect.maxY)
        // A markup bigger than the page can't be kept inside it; let it move freely.
        return CGSize(width: rect.width > page.width ? offset.width : dx,
                      height: rect.height > page.height ? offset.height : dy)
    }

    /// Where a number badge is drawn: at `anchor`, moved inward just enough
    /// for the whole circle to be on the page, since nothing outside the page
    /// is shown. On a page narrower than the badge, it's centred.
    public static func badgeCenter(for anchor: CGPoint, within page: CGRect) -> CGPoint {
        let radius = badgeDiameter / 2
        func fit(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
            low > high ? (low + high) / 2 : min(max(value, low), high)
        }
        return CGPoint(x: fit(anchor.x, page.minX + radius, page.maxX - radius),
                       y: fit(anchor.y, page.minY + radius, page.maxY - radius))
    }

    public static func clamp(_ point: CGPoint, to page: CGRect) -> CGPoint {
        CGPoint(x: min(max(point.x, page.minX), page.maxX), y: min(max(point.y, page.minY), page.maxY))
    }

    /// Flattens points into stored x, y pairs, and back.
    public static func flatten(_ points: [CGPoint]) -> [Double] {
        points.flatMap { [Double($0.x), Double($0.y)] }
    }

    public static func points(from values: [Double]) -> [CGPoint] {
        stride(from: 0, to: values.count - 1, by: 2).map { CGPoint(x: values[$0], y: values[$0 + 1]) }
    }
}

extension Markup {
    public var kind: MarkupKind { MarkupKind(rawValue: kindRaw) ?? .note }

    public var color: MarkupColor { MarkupColor(rawValue: colorName) ?? kind.defaultColor }

    /// On an image or build photo: a box or an oval.
    public var shape: MarkupShape { MarkupShape(kindRaw: kindRaw) }

    public var rect: CGRect { CGRect(x: x, y: y, width: width, height: height) }

    public var strokePoints: [CGPoint] { MarkupGeometry.points(from: points) }
}

extension Reference {
    /// Markups in page order, then the order they were added, which is also their number.
    public var sortedMarkups: [Markup] {
        markups.sorted { ($0.pageIndex, $0.createdAt) < ($1.pageIndex, $1.createdAt) }
    }

    /// An image's notes in the order they were added, which is also their
    /// number. Empty for other kinds, whose markups aren't image notes.
    public var sortedImageNotes: [Markup] {
        guard kind == .image else { return [] }
        return markups.sorted { $0.createdAt < $1.createdAt }
    }
}
