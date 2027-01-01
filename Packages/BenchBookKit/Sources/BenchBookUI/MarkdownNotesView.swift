import BenchBookCore
import SwiftUI

/// A note's Markdown drawn as blocks: headings, paragraphs, bulleted,
/// numbered and task lists, quotes, code blocks, tables and rules (#130).
/// Text is selectable a block at a time.
public struct MarkdownNotesView: View {
    private let blocks: [MarkdownBlock]

    public init(_ notes: String) {
        blocks = MarkdownNotes.blocks(notes)
    }

    public var body: some View {
        MarkdownBlocksView(blocks: blocks, spacing: 10)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Blocks one above the other; also drawn a block at a time for printing.
struct MarkdownBlocksView: View {
    let blocks: [MarkdownBlock]
    var spacing: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(blocks.indices, id: \.self) { index in
                MarkdownBlockView(block: blocks[index])
            }
        }
    }
}

private struct MarkdownBlockView: View {
    let block: MarkdownBlock

    var body: some View {
        switch block {
        case .paragraph(let text):
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        case .heading(let level, let text):
            Text(text)
                .font(Self.font(forHeading: level))
                .padding(.top, level <= 2 ? 4 : 2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        case .list(let items):
            VStack(alignment: .leading, spacing: 4) {
                ForEach(items.indices, id: \.self) { index in
                    MarkdownListItemView(item: items[index])
                }
            }
            .markdownListWidestNumber(items.compactMap(\.number).max())
        case .quote(let children):
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(.tertiary)
                    .frame(width: 3)
                MarkdownBlocksView(blocks: children, spacing: 6)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        case .code(_, let code):
            Text(code)
                .font(.callout.monospaced())
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 6))
        case .table(let table):
            MarkdownTableView(table: table)
        case .rule:
            Divider()
                .padding(.vertical, 2)
        }
    }

    private static func font(forHeading level: Int) -> Font {
        switch level {
        case 1: .title2.bold()
        case 2: .title3.bold()
        case 3: .headline
        default: .subheadline.bold()
        }
    }
}

extension View {
    /// Lines up a numbered list's numbers on the right, as wide as its
    /// widest number: 1. to 9. under 10. and on.
    func markdownListWidestNumber(_ number: Int?) -> some View {
        environment(\.markdownListWidestNumber, number)
    }
}

extension EnvironmentValues {
    @Entry var markdownListWidestNumber: Int?
}

/// A list item: its marker, then its blocks. Also drawn alone for printing.
struct MarkdownListItemView: View {
    let item: MarkdownListItem
    @Environment(\.markdownListWidestNumber) private var widestNumber

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            marker
                .frame(minWidth: 14, alignment: .trailing)
            MarkdownBlocksView(blocks: item.blocks, spacing: 4)
                .strikethrough(item.task == .done, color: .secondary)
                .foregroundStyle(item.task == .done ? .secondary : .primary)
        }
    }

    @ViewBuilder private var marker: some View {
        switch item.task {
        case .toDo:
            Image(systemName: "square")
                .foregroundStyle(.secondary)
                .accessibilityLabel(Text("To do", bundle: .module))
        case .done:
            Image(systemName: "checkmark.square.fill")
                .foregroundStyle(.tint)
                .accessibilityLabel(Text("Done", bundle: .module))
        case nil:
            if let number = item.number {
                ZStack(alignment: .trailing) {
                    // Takes up the widest number's room.
                    if let widestNumber, widestNumber > number {
                        Text(verbatim: "\(widestNumber).").hidden()
                    }
                    Text(verbatim: "\(number).")
                }
                .monospacedDigit()
                .foregroundStyle(.secondary)
            } else {
                Text(verbatim: "•")
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct MarkdownTableView: View {
    let table: MarkdownTable

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
            GridRow {
                ForEach(table.header.indices, id: \.self) { column in
                    cell(table.header[column], column: column)
                        .fontWeight(.semibold)
                }
            }
            ForEach(table.rows.indices, id: \.self) { row in
                Divider()
                    .gridCellUnsizedAxes(.horizontal)
                GridRow {
                    ForEach(table.rows[row].indices, id: \.self) { column in
                        cell(table.rows[row][column], column: column)
                    }
                }
            }
        }
        .padding(10)
        .overlay {
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(.quaternary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func cell(_ text: AttributedString, column: Int) -> some View {
        let alignment: HorizontalAlignment = switch table.alignments[column] {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
        return Text(text)
            .multilineTextAlignment(alignment == .trailing ? .trailing : alignment == .center ? .center : .leading)
            .gridColumnAlignment(alignment)
    }
}
