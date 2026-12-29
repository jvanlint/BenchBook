#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif
import BenchBookModel
import CoreGraphics
import Foundation
import PDFKit

#if canImport(AppKit)
public typealias PlatformColor = NSColor
typealias PlatformFont = NSFont
#else
public typealias PlatformColor = UIColor
typealias PlatformFont = UIFont
#endif

extension MarkupColor {
    /// The system colour a markup is drawn in, on either platform.
    public nonisolated var platformColor: PlatformColor {
        switch self {
        case .yellow: .systemYellow
        case .orange: .systemOrange
        case .red: .systemRed
        case .pink: .systemPink
        case .green: .systemGreen
        case .blue: .systemBlue
        }
    }
}

/// A markup as drawn: a snapshot of the record plus its number.
public nonisolated struct MarkupItem: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let pageIndex: Int
    public let kind: MarkupKind
    public let color: MarkupColor
    public let rect: CGRect
    public let points: [CGPoint]
    public let text: String
    public let number: Int

    public init(id: UUID = UUID(), pageIndex: Int, kind: MarkupKind, color: MarkupColor, rect: CGRect,
         points: [CGPoint] = [], text: String = "", number: Int = 0) {
        self.id = id
        self.pageIndex = pageIndex
        self.kind = kind
        self.color = color
        self.rect = rect
        self.points = points
        self.text = text
        self.number = number
    }

    /// The numbered items for a PDF's markups, in page order.
    @MainActor
    public static func items(for markups: [Markup]) -> [MarkupItem] {
        markups.enumerated().map { index, markup in
            MarkupItem(id: markup.id, pageIndex: markup.pageIndex, kind: markup.kind, color: markup.color,
                       rect: markup.rect, points: markup.strokePoints, text: markup.text, number: index + 1)
        }
    }

    /// A stroke being drawn, before it's saved.
    public static func preview(_ kind: MarkupKind, page: Int, points: [CGPoint], color: MarkupColor) -> MarkupItem {
        let width = kind == .arrow ? MarkupGeometry.arrowHeadLength : MarkupGeometry.highlightWidth
        return MarkupItem(pageIndex: page, kind: kind, color: color,
                          rect: MarkupGeometry.bounds(of: points, lineWidth: width), points: points)
    }

    /// A cross being drawn or resized, before it's saved.
    public static func crossPreview(page: Int, rect: CGRect, color: MarkupColor) -> MarkupItem {
        MarkupItem(pageIndex: page, kind: .cross, color: color, rect: rect)
    }

    /// This markup with a new box, as a cross is resized.
    public func resized(to newRect: CGRect) -> MarkupItem {
        MarkupItem(id: id, pageIndex: pageIndex, kind: kind, color: color, rect: newRect, points: points,
                   text: text, number: number)
    }

    public func offset(by delta: CGSize) -> MarkupItem {
        MarkupItem(id: id, pageIndex: pageIndex, kind: kind, color: color,
                   rect: rect.offsetBy(dx: delta.width, dy: delta.height),
                   points: points.map { CGPoint(x: $0.x + delta.width, y: $0.y + delta.height) },
                   text: text, number: number)
    }

    /// Where the number badge belongs: a note's top-left corner, or a stroke's start.
    public var badgeAnchor: CGPoint {
        switch kind {
        case .note, .cross: CGPoint(x: rect.minX, y: rect.maxY)
        case .highlight, .arrow: points.first ?? CGPoint(x: rect.minX, y: rect.maxY)
        }
    }

    /// Where the number badge is drawn on a page with these bounds.
    public func badgeCenter(within page: CGRect) -> CGPoint {
        MarkupGeometry.badgeCenter(for: badgeAnchor, within: page)
    }

    /// Everything drawn, including the badge and selection outline.
    public func drawingBounds(within page: CGRect) -> CGRect {
        let radius = MarkupGeometry.badgeDiameter / 2
        let center = badgeCenter(within: page)
        let badge = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        // Handles stick out from a selected cross's corners.
        let margin = kind == .cross ? MarkupGeometry.handleSize : 6
        return rect.union(badge).insetBy(dx: -margin, dy: -margin)
    }
}

/// Draws markups in page coordinates, for the viewer and for export.
/// Not tied to the main actor: PDFKit may draw annotations on other threads.
public nonisolated enum MarkupRenderer {
    /// `page` is the page's bounds, which the number badge is kept inside.
    public static func draw(_ item: MarkupItem, selected: Bool = false, showsNumber: Bool = true, page: CGRect,
                     in context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }
        switch item.kind {
        case .note: drawNote(item, in: context)
        case .highlight: drawHighlight(item, in: context)
        case .arrow: drawArrow(item, in: context)
        case .cross: drawCross(item, in: context)
        }
        if selected {
            context.setStrokeColor(selectionColor.cgColor)
            context.setLineWidth(1.5)
            if item.kind == .cross {
                // Its box, with a handle on each corner to resize it by.
                context.setLineDash(phase: 0, lengths: [4, 3])
                context.stroke(item.rect)
                context.setLineDash(phase: 0, lengths: [])
                let size = MarkupGeometry.handleSize
                for corner in MarkupCorner.allCases {
                    let center = corner.point(of: item.rect)
                    let handle = CGRect(x: center.x - size / 2, y: center.y - size / 2, width: size, height: size)
                    context.setFillColor(PlatformColor.white.cgColor)
                    context.fill(handle)
                    context.stroke(handle)
                }
            } else {
                context.setLineDash(phase: 0, lengths: [4, 3])
                context.stroke(item.rect.insetBy(dx: -4, dy: -4))
                context.setLineDash(phase: 0, lengths: [])
            }
        }
        if showsNumber, item.number > 0 {
            drawBadge(item.number, at: item.badgeCenter(within: page), color: selected ? selectionColor : item.color.platformColor,
                      in: context)
        }
    }

    private static func drawNote(_ item: MarkupItem, in context: CGContext) {
        let fill = whitened(item.color.platformColor, by: 0.6)
        context.setShadow(offset: CGSize(width: 0, height: -1), blur: 3,
                          color: PlatformColor.black.withAlphaComponent(0.25).cgColor)
        context.setFillColor(fill.cgColor)
        context.fill(item.rect)
        context.setShadow(offset: .zero, blur: 0, color: nil)
        context.setStrokeColor(item.color.platformColor.cgColor)
        context.setLineWidth(1)
        context.stroke(item.rect.insetBy(dx: 0.5, dy: 0.5))

        guard !item.text.isEmpty else { return }
        let inset = MarkupGeometry.notePadding
        drawText(NSAttributedString(string: item.text, attributes: MarkupGeometry.noteTextAttributes),
                 in: item.rect.insetBy(dx: inset, dy: inset), context: context)
    }

    private static func drawHighlight(_ item: MarkupItem, in context: CGContext) {
        guard let first = item.points.first else { return }
        context.setBlendMode(.multiply)
        context.setStrokeColor(item.color.platformColor.withAlphaComponent(0.45).cgColor)
        context.setLineWidth(MarkupGeometry.highlightWidth)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.move(to: first)
        for point in item.points.dropFirst() { context.addLine(to: point) }
        context.strokePath()
    }

    private static func drawArrow(_ item: MarkupItem, in context: CGContext) {
        guard let start = item.points.first, let end = item.points.last, start != end else { return }
        let color = item.color.platformColor.cgColor
        let angle = atan2(end.y - start.y, end.x - start.x)
        let head = MarkupGeometry.arrowHeadLength
        let spread: CGFloat = .pi / 7
        // Stop the line short of the tip so it doesn't poke through the head.
        let lineEnd = CGPoint(x: end.x - cos(angle) * head * 0.8, y: end.y - sin(angle) * head * 0.8)

        context.setStrokeColor(color)
        context.setFillColor(color)
        context.setLineWidth(MarkupGeometry.arrowWidth)
        context.setLineCap(.round)
        context.move(to: start)
        context.addLine(to: lineEnd)
        context.strokePath()

        context.move(to: end)
        context.addLine(to: CGPoint(x: end.x - cos(angle - spread) * head, y: end.y - sin(angle - spread) * head))
        context.addLine(to: CGPoint(x: end.x - cos(angle + spread) * head, y: end.y - sin(angle + spread) * head))
        context.closePath()
        context.fillPath()
    }

    private static func drawCross(_ item: MarkupItem, in context: CGContext) {
        context.setStrokeColor(item.color.platformColor.withAlphaComponent(0.85).cgColor)
        context.setLineWidth(MarkupGeometry.crossLineWidth(for: item.rect))
        context.setLineCap(.round)
        for line in MarkupGeometry.crossLines(in: item.rect) {
            guard let start = line.first, let end = line.last else { continue }
            context.move(to: start)
            context.addLine(to: end)
        }
        context.strokePath()
    }

    private static func drawBadge(_ number: Int, at center: CGPoint, color: PlatformColor, in context: CGContext) {
        let diameter = MarkupGeometry.badgeDiameter
        let circle = CGRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter)
        context.setFillColor(color.cgColor)
        context.fillEllipse(in: circle)
        context.setStrokeColor(PlatformColor.white.cgColor)
        context.setLineWidth(1.5)
        context.strokeEllipse(in: circle)

        let textColor: PlatformColor = color == .systemYellow || color == .systemGreen ? .black : .white
        let label = NSAttributedString(string: "\(number)", attributes: [
            .font: PlatformFont.monospacedDigitSystemFont(ofSize: 10, weight: .bold),
            .foregroundColor: textColor,
        ])
        let size = label.size()
        drawText(label, in: CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2,
                                   width: size.width, height: size.height), context: context)
    }

    // MARK: Platform

    private static var selectionColor: PlatformColor {
        #if canImport(AppKit)
        .controlAccentColor
        #else
        .systemBlue
        #endif
    }

    /// `color` mixed with `fraction` of white.
    private static func whitened(_ color: PlatformColor, by fraction: CGFloat) -> PlatformColor {
        #if canImport(AppKit)
        return color.blended(withFraction: fraction, of: .white) ?? color
        #else
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard color.getRed(&r, green: &g, blue: &b, alpha: &a) else { return color }
        return UIColor(red: r + (1 - r) * fraction, green: g + (1 - g) * fraction, blue: b + (1 - b) * fraction, alpha: a)
        #endif
    }

    /// Draws text into `rect` of a page, whose coordinates run upwards.
    private static func drawText(_ text: NSAttributedString, in rect: CGRect, context: CGContext) {
        #if canImport(AppKit)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        text.draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading])
        NSGraphicsContext.restoreGraphicsState()
        #else
        // UIKit draws text top-down, so turn the box the right way up first.
        context.saveGState()
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(context)
        text.draw(with: CGRect(origin: .zero, size: rect.size), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        UIGraphicsPopContext()
        context.restoreGState()
        #endif
    }
}

/// Shows one markup on a page of the viewer. It exists only in memory and
/// is never saved into the PDF. PDFKit may draw it off the main thread.
public nonisolated final class MarkupAnnotation: PDFAnnotation {
    public let item: MarkupItem
    public let isMarkupSelected: Bool
    public let pageBounds: CGRect

    /// `pageBounds` is the page as shown, so the number badge stays on it.
    public init(_ item: MarkupItem, selected: Bool, pageBounds: CGRect) {
        self.item = item
        self.isMarkupSelected = selected
        self.pageBounds = pageBounds
        super.init(bounds: item.drawingBounds(within: pageBounds), forType: .stamp, withProperties: nil)
        shouldPrint = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override public func draw(with box: PDFDisplayBox, in context: CGContext) {
        MarkupRenderer.draw(item, selected: isMarkupSelected, page: pageBounds, in: context)
    }
}

