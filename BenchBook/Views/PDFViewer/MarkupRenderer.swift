import AppKit
import BenchBookModel
import BenchBookServices
import PDFKit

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
