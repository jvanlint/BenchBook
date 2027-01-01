import BenchBookCore
import CoreGraphics
import Testing

struct PrintPaginationTests {
    private typealias Placement = PrintPagination.Placement

    private func pieces(_ heights: [CGFloat], space: CGFloat = 10) -> [PrintPagination.Piece] {
        heights.map { .init(height: $0, spaceAbove: space) }
    }

    @Test func putsPiecesOneBelowAnother() {
        let pages = PrintPagination.pages(for: pieces([20, 30]), pageHeight: 100)
        #expect(pages == [[
            Placement(piece: 0, y: 0, visible: 0...20),
            Placement(piece: 1, y: 30, visible: 30...60),
        ]])
    }

    @Test func startsBelowTheHeading() {
        let pages = PrintPagination.pages(for: pieces([20]), pageHeight: 100, firstPageTop: 40)
        #expect(pages == [[Placement(piece: 0, y: 50, visible: 50...70)]])
    }

    @Test func movesAPieceThatDoesntFitToTheNextPage() {
        let pages = PrintPagination.pages(for: pieces([60, 35]), pageHeight: 100)
        #expect(pages == [
            [Placement(piece: 0, y: 0, visible: 0...60)],
            // No space above at the top of a page.
            [Placement(piece: 1, y: 0, visible: 0...35)],
        ])
    }

    @Test func cutsAPieceTallerThanAPage() {
        // Plenty of room left on the first page, so it starts there.
        let pages = PrintPagination.pages(for: pieces([20, 250]), pageHeight: 100)
        #expect(pages == [
            [Placement(piece: 0, y: 0, visible: 0...20), Placement(piece: 1, y: 30, visible: 30...100)],
            [Placement(piece: 1, y: -70, visible: 0...100)],
            [Placement(piece: 1, y: -170, visible: 0...80)],
        ])
    }

    @Test func startsATallPieceOnANewPageWhenLittleIsLeft() {
        let pages = PrintPagination.pages(for: pieces([80, 150]), pageHeight: 100)
        #expect(pages == [
            [Placement(piece: 0, y: 0, visible: 0...80)],
            [Placement(piece: 1, y: 0, visible: 0...100)],
            [Placement(piece: 1, y: -100, visible: 0...50)],
        ])
    }

    @Test func hasAPageForAnEmptyNote() {
        #expect(PrintPagination.pages(for: [], pageHeight: 100) == [[]])
    }
}
