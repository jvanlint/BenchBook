import BenchBookCore
import CoreGraphics
import Foundation
import SwiftUI

/// A note drawn as it looks in the preview, on PDF pages ready to print
/// (#131). The title and subtitle head the first page. Pages break between
/// blocks and between list items; only a block taller than a page is cut.
/// Always in light colours.
public enum MarkdownNotesPrintout {
    /// The PDF, or nil when it couldn't be drawn.
    /// - Parameters:
    ///   - paperSize: The whole sheet, in points.
    ///   - margins: The space to leave on each side of the sheet.
    public static func pdf(notes: String, title: String, subtitle: String?,
                           paperSize: CGSize, margins: EdgeInsets) -> Data? {
        let width = paperSize.width - margins.leading - margins.trailing
        let pageHeight = paperSize.height - margins.top - margins.bottom
        guard width > 0, pageHeight > 0 else { return nil }

        let header = rendered(PrintHeader(title: title, subtitle: subtitle), width: width)
        let pieces = Self.pieces(of: MarkdownNotes.blocks(notes)).map {
            (piece: $0, renderer: rendered($0.view, width: width))
        }
        let pages = PrintPagination.pages(
            for: pieces.map { .init(height: $0.renderer.size.height, spaceAbove: $0.piece.spaceAbove) },
            pageHeight: pageHeight,
            firstPageTop: header.size.height + 14)

        let data = NSMutableData()
        var mediaBox = CGRect(origin: .zero, size: paperSize)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, [
                kCGPDFContextTitle: title,
                kCGPDFContextCreator: "BenchBook",
              ] as CFDictionary)
        else { return nil }

        for (number, placements) in pages.enumerated() {
            context.beginPDFPage(nil)
            // Top-left of the printable area, y going down, as SwiftUI draws.
            let pageTop = paperSize.height - margins.top
            if number == 0 {
                header.draw(in: context, at: CGPoint(x: margins.leading, y: pageTop), size: header.size)
            }
            for placement in placements {
                let renderer = pieces[placement.piece].renderer
                context.saveGState()
                context.clip(to: CGRect(x: margins.leading,
                                        y: pageTop - placement.visible.upperBound,
                                        width: width,
                                        height: placement.visible.upperBound - placement.visible.lowerBound))
                renderer.draw(in: context, at: CGPoint(x: margins.leading, y: pageTop - placement.y),
                              size: renderer.size)
                context.restoreGState()
            }
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }

    /// The parts a note is printed in: its blocks, with lists taken apart
    /// into their items so a page can break between them.
    static func pieces(of blocks: [MarkdownBlock]) -> [Piece] {
        var pieces: [Piece] = []
        for block in blocks {
            if case .list(let items) = block {
                let widest = items.compactMap(\.number).max()
                for (index, item) in items.enumerated() {
                    pieces.append(Piece(content: .listItem(item, widestNumber: widest), spaceAbove: index == 0 ? 10 : 4))
                }
            } else {
                pieces.append(Piece(content: .block(block), spaceAbove: 10))
            }
        }
        return pieces
    }

    struct Piece {
        enum Content {
            case block(MarkdownBlock)
            /// With the widest number in its list, so the numbers line up
            /// from item to item.
            case listItem(MarkdownListItem, widestNumber: Int?)
        }

        var content: Content
        var spaceAbove: CGFloat

        @ViewBuilder var view: some View {
            switch content {
            case .block(let block):
                MarkdownBlocksView(blocks: [block], spacing: 0)
            case .listItem(let item, let widestNumber):
                MarkdownListItemView(item: item)
                    .markdownListWidestNumber(widestNumber)
            }
        }
    }

    private static func rendered(_ view: some View, width: CGFloat) -> RenderedView {
        let renderer = ImageRenderer(content: AnyView(view
            .frame(width: width, alignment: .leading)
            .environment(\.colorScheme, .light)))
        renderer.proposedSize = ProposedViewSize(width: width, height: nil)
        return RenderedView(renderer: renderer)
    }
}

/// A view drawn once to find its size, then drawn wherever it's placed.
private struct RenderedView {
    let renderer: ImageRenderer<AnyView>
    let size: CGSize

    init(renderer: ImageRenderer<AnyView>) {
        self.renderer = renderer
        var size = CGSize.zero
        renderer.render { rendered, _ in size = rendered }
        self.size = size
    }

    /// Draws the view with its top-left at `point`, in a context whose y
    /// goes up.
    func draw(in context: CGContext, at point: CGPoint, size: CGSize) {
        renderer.render { _, draw in
            context.saveGState()
            context.translateBy(x: point.x, y: point.y - size.height)
            draw(context)
            context.restoreGState()
        }
    }
}

private struct PrintHeader: View {
    let title: String
    let subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.title.bold())
            if let subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Divider()
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
