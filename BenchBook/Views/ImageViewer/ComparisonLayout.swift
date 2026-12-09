import SwiftUI

/// Splits the window evenly into rows of images, 1 point apart.
struct ComparisonLayout: Layout {
    var arrangement: ImageComparison.Arrangement
    var spacing: CGFloat = 1

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 900, height: 600))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = ImageComparison.rows(count: subviews.count, arrangement: arrangement)
        guard !rows.isEmpty else { return }
        let height = (bounds.height - spacing * CGFloat(rows.count - 1)) / CGFloat(rows.count)
        for (rowIndex, row) in rows.enumerated() {
            let width = (bounds.width - spacing * CGFloat(row.count - 1)) / CGFloat(row.count)
            for (column, index) in row.enumerated() {
                subviews[index].place(
                    at: CGPoint(x: bounds.minX + CGFloat(column) * (width + spacing), y: bounds.minY + CGFloat(rowIndex) * (height + spacing)),
                    proposal: ProposedViewSize(width: width, height: height)
                )
            }
        }
    }
}
