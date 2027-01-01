import CoreGraphics

/// Lays pieces of a printout (a note's blocks, list items) out on pages
/// of a fixed height (#131). A piece goes on the next page when it doesn't
/// fit in what's left of this one; only a piece taller than a whole page is
/// cut, a page at a time.
public nonisolated enum PrintPagination {
    /// Where part of a piece goes on a page.
    public struct Placement: Equatable, Sendable {
        /// Which piece, as its index in the pieces given.
        public var piece: Int
        /// Where the piece's top goes, down from the top of the page's
        /// printable area. Negative for the rest of a cut piece.
        public var y: CGFloat
        /// The part of the page the piece may draw in: from `y` or the top
        /// of the page, down to the bottom of the page or the piece.
        public var visible: ClosedRange<CGFloat>

        public init(piece: Int, y: CGFloat, visible: ClosedRange<CGFloat>) {
            self.piece = piece
            self.y = y
            self.visible = visible
        }
    }

    /// A piece's height and the space to leave above it when something is
    /// above it on the same page.
    public struct Piece: Equatable, Sendable {
        public var height: CGFloat
        public var spaceAbove: CGFloat

        public init(height: CGFloat, spaceAbove: CGFloat) {
            self.height = height
            self.spaceAbove = spaceAbove
        }
    }

    /// The pages, each a list of placements, top to bottom. At least one
    /// page, even for no pieces.
    public static func pages(for pieces: [Piece], pageHeight: CGFloat,
                             firstPageTop: CGFloat = 0) -> [[Placement]] {
        precondition(pageHeight > 0)
        var pages: [[Placement]] = [[]]
        var y = min(firstPageTop, pageHeight)

        func newPage() {
            pages.append([])
            y = 0
        }

        for (index, piece) in pieces.enumerated() {
            let height = max(piece.height, 0)
            // Nothing above it yet on this page: no space above.
            var top = y == 0 ? 0 : y + piece.spaceAbove
            if top + height > pageHeight, y > 0 {
                // Start it on a new page, unless it's too tall for any page
                // and there's a fair amount of room left here.
                let tooTall = height > pageHeight
                if !tooTall || pageHeight - top < pageHeight / 4 {
                    newPage()
                    top = 0
                }
            }
            if top + height <= pageHeight {
                pages[pages.count - 1].append(Placement(piece: index, y: top, visible: top...(top + height)))
                y = top + height
                continue
            }
            // Cut it: the first part here, then a page at a time.
            var pieceTop = top
            while true {
                let visibleTop = max(pieceTop, 0)
                let visibleBottom = min(pieceTop + height, pageHeight)
                pages[pages.count - 1].append(Placement(piece: index, y: pieceTop, visible: visibleTop...visibleBottom))
                if pieceTop + height <= pageHeight {
                    y = pieceTop + height
                    break
                }
                newPage()
                pieceTop -= pageHeight
            }
        }
        return pages
    }
}
