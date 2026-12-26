import BenchBookModel
import CoreGraphics
import Foundation
import SwiftData

/// Owns creating, moving, editing and deleting the markups on a PDF.
/// Positions are in page points; the PDF file is never touched.
public struct MarkupService {
    public let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    /// Adds an empty note with its top-left corner at `point`, kept on the page.
    @discardableResult
    public func addNote(to reference: Reference, page: Int, at point: CGPoint, pageBounds: CGRect,
                 color: MarkupColor = MarkupKind.note.defaultColor) throws -> Markup {
        let size = MarkupGeometry.noteSize(for: "")
        var rect = CGRect(x: point.x, y: point.y - size.height, width: size.width, height: size.height)
        let offset = MarkupGeometry.clampedOffset(.zero, moving: rect, within: pageBounds)
        rect = rect.offsetBy(dx: offset.width, dy: offset.height)
        let markup = Markup(
            reference: reference, pageIndex: page, kindRaw: MarkupKind.note.rawValue, colorName: color.rawValue,
            x: rect.minX, y: rect.minY, width: rect.width, height: rect.height
        )
        context.insert(markup)
        try context.saveOrRollback()
        return markup
    }

    /// Adds a highlight along `points`. Returns nil for strokes too short to be deliberate.
    @discardableResult
    public func addHighlight(to reference: Reference, page: Int, points: [CGPoint], pageBounds: CGRect,
                      color: MarkupColor = MarkupKind.highlight.defaultColor) throws -> Markup? {
        let points = MarkupGeometry.simplified(points.map { MarkupGeometry.clamp($0, to: pageBounds) })
        guard MarkupGeometry.length(of: points) >= MarkupGeometry.minimumStrokeLength else { return nil }
        return try addStroke(.highlight, to: reference, page: page, points: points,
                             lineWidth: MarkupGeometry.highlightWidth, color: color)
    }

    /// Adds an arrow pointing from `start` to `end`. Returns nil for arrows too short to be deliberate.
    @discardableResult
    public func addArrow(to reference: Reference, page: Int, from start: CGPoint, to end: CGPoint, pageBounds: CGRect,
                  color: MarkupColor = MarkupKind.arrow.defaultColor) throws -> Markup? {
        let points = [start, end].map { MarkupGeometry.clamp($0, to: pageBounds) }
        guard MarkupGeometry.length(of: points) >= MarkupGeometry.minimumStrokeLength else { return nil }
        return try addStroke(.arrow, to: reference, page: page, points: points,
                             lineWidth: MarkupGeometry.arrowHeadLength, color: color)
    }

    /// Adds a cross over `rect`, kept on the page (#118). Returns nil for a
    /// box too small to be deliberate.
    @discardableResult
    public func addCross(to reference: Reference, page: Int, rect: CGRect, pageBounds: CGRect,
                         color: MarkupColor = MarkupKind.cross.defaultColor) throws -> Markup? {
        let rect = rect.intersection(pageBounds)
        guard !rect.isNull, hypot(rect.width, rect.height) >= MarkupGeometry.minimumStrokeLength else { return nil }
        let markup = Markup(
            reference: reference, pageIndex: page, kindRaw: MarkupKind.cross.rawValue, colorName: color.rawValue,
            x: rect.minX, y: rect.minY, width: rect.width, height: rect.height
        )
        context.insert(markup)
        try context.saveOrRollback()
        return markup
    }

    /// Gives a cross a new box, kept on the page and no smaller than
    /// `MarkupGeometry.minimumCrossSide`.
    public func resize(_ markup: Markup, to rect: CGRect, within pageBounds: CGRect) throws {
        guard markup.kind == .cross else { return }
        var rect = rect.standardized.intersection(pageBounds)
        guard !rect.isNull else { return }
        rect.size.width = max(rect.width, MarkupGeometry.minimumCrossSide)
        rect.size.height = max(rect.height, MarkupGeometry.minimumCrossSide)
        guard rect != markup.rect else { return }
        markup.x = rect.minX
        markup.y = rect.minY
        markup.width = rect.width
        markup.height = rect.height
        markup.updatedAt = .now
        try context.saveOrRollback()
    }

    private func addStroke(_ kind: MarkupKind, to reference: Reference, page: Int, points: [CGPoint],
                           lineWidth: CGFloat, color: MarkupColor) throws -> Markup {
        let rect = MarkupGeometry.bounds(of: points, lineWidth: lineWidth)
        let markup = Markup(
            reference: reference, pageIndex: page, kindRaw: kind.rawValue, colorName: color.rawValue,
            x: rect.minX, y: rect.minY, width: rect.width, height: rect.height,
            points: MarkupGeometry.flatten(points)
        )
        context.insert(markup)
        try context.saveOrRollback()
        return markup
    }

    /// Moves a markup by `offset`, as far as its page allows.
    public func move(_ markup: Markup, by offset: CGSize, within pageBounds: CGRect) throws {
        let offset = MarkupGeometry.clampedOffset(offset, moving: markup.rect, within: pageBounds)
        guard offset != .zero else { return }
        markup.x += offset.width
        markup.y += offset.height
        markup.points = MarkupGeometry.flatten(markup.strokePoints.map {
            CGPoint(x: $0.x + offset.width, y: $0.y + offset.height)
        })
        markup.updatedAt = .now
        try context.saveOrRollback()
    }

    /// Updates the text without saving; call `commit()` when editing ends.
    /// A note grows or shrinks to fit, keeping its top edge in place.
    public func setText(_ text: String, on markup: Markup) {
        guard markup.text != text else { return }
        if markup.kind == .note {
            // Its frame as typing began, so making the edit again gives the same frame.
            let top = markup.y + markup.height
            let size = MarkupGeometry.noteSize(for: text)
            context.type(on: markup, \Markup.text) {
                markup.text = text
                markup.width = size.width
                markup.height = size.height
                markup.y = top - size.height
                markup.updatedAt = .now
            }
        } else {
            context.type(on: markup, \Markup.text) {
                markup.text = text
                markup.updatedAt = .now
            }
        }
    }

    public func setColor(_ color: MarkupColor, on markup: Markup) throws {
        guard markup.color != color else { return }
        markup.colorName = color.rawValue
        markup.updatedAt = .now
        try context.saveOrRollback()
    }

    public func delete(_ markup: Markup) throws {
        context.delete(markup)
        try context.saveOrRollback()
    }

    /// Saves pending edits, such as typed text.
    public func commit() throws {
        guard context.hasChanges else { return }
        try context.saveOrRollback()
    }

}
