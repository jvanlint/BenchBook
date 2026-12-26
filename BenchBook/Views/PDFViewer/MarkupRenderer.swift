import AppKit
import BenchBookModel
import PDFKit

/// A markup as drawn: a snapshot of the record plus its number.
nonisolated struct MarkupItem: Equatable, Identifiable, Sendable {
    let id: UUID
    let pageIndex: Int
    let kind: MarkupKind
    let color: MarkupColor
    let rect: CGRect
    let points: [CGPoint]
    let text: String
    let number: Int

    init(id: UUID = UUID(), pageIndex: Int, kind: MarkupKind, color: MarkupColor, rect: CGRect,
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
    static func items(for markups: [Markup]) -> [MarkupItem] {
        markups.enumerated().map { index, markup in
            MarkupItem(id: markup.id, pageIndex: markup.pageIndex, kind: markup.kind, color: markup.color,
                       rect: markup.rect, points: markup.strokePoints, text: markup.text, number: index + 1)
        }
    }

    /// A stroke being drawn, before it's saved.
    static func preview(_ kind: MarkupKind, page: Int, points: [CGPoint], color: MarkupColor) -> MarkupItem {
        let width = kind == .arrow ? MarkupGeometry.arrowHeadLength : MarkupGeometry.highlightWidth
        return MarkupItem(pageIndex: page, kind: kind, color: color,
                          rect: MarkupGeometry.bounds(of: points, lineWidth: width), points: points)
    }

    /// A cross being drawn or resized, before it's saved.
    static func crossPreview(page: Int, rect: CGRect, color: MarkupColor) -> MarkupItem {
        MarkupItem(pageIndex: page, kind: .cross, color: color, rect: rect)
    }

    /// This markup with a new box, as a cross is resized.
    func resized(to newRect: CGRect) -> MarkupItem {
        MarkupItem(id: id, pageIndex: pageIndex, kind: kind, color: color, rect: newRect, points: points,
                   text: text, number: number)
    }

    func offset(by delta: CGSize) -> MarkupItem {
        MarkupItem(id: id, pageIndex: pageIndex, kind: kind, color: color,
                   rect: rect.offsetBy(dx: delta.width, dy: delta.height),
                   points: points.map { CGPoint(x: $0.x + delta.width, y: $0.y + delta.height) },
                   text: text, number: number)
    }

    /// Where the number badge belongs: a note's top-left corner, or a stroke's start.
    var badgeAnchor: CGPoint {
        switch kind {
        case .note, .cross: CGPoint(x: rect.minX, y: rect.maxY)
        case .highlight, .arrow: points.first ?? CGPoint(x: rect.minX, y: rect.maxY)
        }
    }

    /// Where the number badge is drawn on a page with these bounds.
    func badgeCenter(within page: CGRect) -> CGPoint {
        MarkupGeometry.badgeCenter(for: badgeAnchor, within: page)
    }

    /// Everything drawn, including the badge and selection outline.
    func drawingBounds(within page: CGRect) -> CGRect {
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
nonisolated enum MarkupRenderer {
    /// `page` is the page's bounds, which the number badge is kept inside.
    static func draw(_ item: MarkupItem, selected: Bool = false, showsNumber: Bool = true, page: CGRect,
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
            context.setStrokeColor(NSColor.controlAccentColor.cgColor)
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
                    context.setFillColor(NSColor.white.cgColor)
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
            drawBadge(item.number, at: item.badgeCenter(within: page), color: selected ? .controlAccentColor : item.color.nsColor,
                      in: context)
        }
    }

    private static func drawNote(_ item: MarkupItem, in context: CGContext) {
        let fill = item.color.nsColor.blended(withFraction: 0.6, of: .white) ?? item.color.nsColor
        context.setShadow(offset: CGSize(width: 0, height: -1), blur: 3,
                          color: NSColor.black.withAlphaComponent(0.25).cgColor)
        context.setFillColor(fill.cgColor)
        context.fill(item.rect)
        context.setShadow(offset: .zero, blur: 0, color: nil)
        context.setStrokeColor(item.color.nsColor.cgColor)
        context.setLineWidth(1)
        context.stroke(item.rect.insetBy(dx: 0.5, dy: 0.5))

        guard !item.text.isEmpty else { return }
        let inset = MarkupGeometry.notePadding
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        NSAttributedString(string: item.text, attributes: MarkupGeometry.noteTextAttributes)
            .draw(with: item.rect.insetBy(dx: inset, dy: inset), options: [.usesLineFragmentOrigin, .usesFontLeading])
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func drawHighlight(_ item: MarkupItem, in context: CGContext) {
        guard let first = item.points.first else { return }
        context.setBlendMode(.multiply)
        context.setStrokeColor(item.color.nsColor.withAlphaComponent(0.45).cgColor)
        context.setLineWidth(MarkupGeometry.highlightWidth)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.move(to: first)
        for point in item.points.dropFirst() { context.addLine(to: point) }
        context.strokePath()
    }

    private static func drawArrow(_ item: MarkupItem, in context: CGContext) {
        guard let start = item.points.first, let end = item.points.last, start != end else { return }
        let color = item.color.nsColor.cgColor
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
        context.setStrokeColor(item.color.nsColor.withAlphaComponent(0.85).cgColor)
        context.setLineWidth(MarkupGeometry.crossLineWidth(for: item.rect))
        context.setLineCap(.round)
        for line in MarkupGeometry.crossLines(in: item.rect) {
            guard let start = line.first, let end = line.last else { continue }
            context.move(to: start)
            context.addLine(to: end)
        }
        context.strokePath()
    }

    private static func drawBadge(_ number: Int, at center: CGPoint, color: NSColor, in context: CGContext) {
        let diameter = MarkupGeometry.badgeDiameter
        let circle = CGRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter)
        context.setFillColor(color.cgColor)
        context.fillEllipse(in: circle)
        context.setStrokeColor(NSColor.white.cgColor)
        context.setLineWidth(1.5)
        context.strokeEllipse(in: circle)

        let textColor: NSColor = color == .systemYellow || color == .systemGreen ? .black : .white
        let label = NSAttributedString(string: "\(number)", attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .bold),
            .foregroundColor: textColor,
        ])
        let size = label.size()
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        label.draw(at: CGPoint(x: center.x - size.width / 2, y: center.y - size.height / 2))
        NSGraphicsContext.restoreGraphicsState()
    }
}

/// Shows one markup on a page of the viewer. It exists only in memory and
/// is never saved into the PDF. PDFKit may draw it off the main thread.
nonisolated final class MarkupAnnotation: PDFAnnotation {
    let item: MarkupItem
    let isMarkupSelected: Bool
    let pageBounds: CGRect

    /// `pageBounds` is the page as shown, so the number badge stays on it.
    init(_ item: MarkupItem, selected: Bool, pageBounds: CGRect) {
        self.item = item
        self.isMarkupSelected = selected
        self.pageBounds = pageBounds
        super.init(bounds: item.drawingBounds(within: pageBounds), forType: .stamp, withProperties: nil)
        shouldPrint = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func draw(with box: PDFDisplayBox, in context: CGContext) {
        MarkupRenderer.draw(item, selected: isMarkupSelected, page: pageBounds, in: context)
    }
}

/// Saves a separate copy of a PDF with its markups drawn into the pages.
enum MarkupExporter {
    /// Each page of `document` as it appears in the viewer (its crop box and
    /// rotation), with `markups` drawn on top. Notes show their text on the
    /// page; highlights and arrows with text keep their number, and a last
    /// page lists what each number says.
    static func markedUpData(of document: PDFDocument, markups: [MarkupItem]) -> Data? {
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let output = CGContext(consumer: consumer, mediaBox: nil, nil) else { return nil }
        let byPage = Dictionary(grouping: markups, by: \.pageIndex)
        var lastPageSize = CGSize.zero

        for index in 0..<document.pageCount {
            guard let page = document.page(at: index), let source = page.pageRef else { continue }
            let crop = page.bounds(for: .cropBox)
            let turned = abs(page.rotation) % 180 == 90
            var mediaBox = CGRect(origin: .zero, size: turned ? CGSize(width: crop.height, height: crop.width) : crop.size)
            lastPageSize = mediaBox.size
            output.beginPage(mediaBox: &mediaBox)
            output.saveGState()
            // Maps page coordinates onto the output page, turning it as the page says.
            output.concatenate(source.getDrawingTransform(.cropBox, rect: mediaBox, rotate: 0, preserveAspectRatio: true))
            output.clip(to: crop)
            output.drawPDFPage(source)
            for item in byPage[index] ?? [] {
                MarkupRenderer.draw(item, showsNumber: isListed(item), page: crop, in: output)
            }
            output.restoreGState()
            output.endPage()
        }
        // The list matches the PDF's pages, unless they're too small to read it on.
        let letter = CGSize(width: 612, height: 792)
        let listSize = lastPageSize.width >= letter.width && lastPageSize.height >= letter.height ? lastPageSize : letter
        drawList(markups.filter { isListed($0) }, pageSize: listSize, in: output)
        output.closePDF()
        return data as Data
    }

    /// Highlights and arrows whose text only shows in the panel.
    static func isListed(_ item: MarkupItem) -> Bool {
        item.kind != .note && !item.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The text of listed markups, e.g. "3. Page 2 · Highlight: Paint XF-1", over as many pages as it needs.
    private static func drawList(_ items: [MarkupItem], pageSize: CGSize, in output: CGContext) {
        guard !items.isEmpty else { return }
        let text = NSMutableAttributedString(string: String(localized: "Markup Notes") + "\n\n", attributes: [
            .font: NSFont.boldSystemFont(ofSize: 16), .foregroundColor: NSColor.black,
        ])
        for item in items {
            let heading = String(localized: "\(item.number). Page \(item.pageIndex + 1) · \(item.kind.displayName)")
            text.append(NSAttributedString(string: heading + "\n", attributes: [
                .font: NSFont.boldSystemFont(ofSize: 11), .foregroundColor: NSColor.black,
            ]))
            text.append(NSAttributedString(string: item.text + "\n\n", attributes: [
                .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.black,
            ]))
        }
        let framesetter = CTFramesetterCreateWithAttributedString(text)
        let margin: CGFloat = 54
        let frameRect = CGRect(x: margin, y: margin, width: pageSize.width - margin * 2, height: pageSize.height - margin * 2)
        var start = 0
        while start < text.length {
            var mediaBox = CGRect(origin: .zero, size: pageSize)
            output.beginPage(mediaBox: &mediaBox)
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: start, length: 0), CGPath(rect: frameRect, transform: nil), nil)
            CTFrameDraw(frame, output)
            let visible = CTFrameGetVisibleStringRange(frame).length
            output.endPage()
            guard visible > 0 else { break }
            start += visible
        }
    }
}
