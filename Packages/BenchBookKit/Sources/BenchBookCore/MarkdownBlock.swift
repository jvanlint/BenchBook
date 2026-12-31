import Foundation

/// One block of a note's Markdown (#130).
public nonisolated enum MarkdownBlock: Equatable, Sendable {
    case paragraph(AttributedString)
    /// Level 1 to 6.
    case heading(level: Int, AttributedString)
    case list([MarkdownListItem])
    case quote([MarkdownBlock])
    /// The language after the opening fence, if any.
    case code(language: String?, String)
    case table(MarkdownTable)
    case rule
}

public nonisolated struct MarkdownListItem: Equatable, Sendable {
    /// Whether the item is a task: "- [ ]" is to do, "- [x]" done.
    public nonisolated enum Task: Equatable, Sendable {
        case toDo, done
    }

    /// The item's number in a numbered list; nil in a bulleted list.
    public var number: Int?
    public var task: Task?
    /// The item's text, then any nested lists.
    public var blocks: [MarkdownBlock]

    public init(number: Int? = nil, task: Task? = nil, blocks: [MarkdownBlock]) {
        self.number = number
        self.task = task
        self.blocks = blocks
    }

    /// "•", "3." or a box, as plain text.
    public var marker: String {
        switch task {
        case .toDo: "☐"
        case .done: "☑"
        case nil: number.map { "\($0)." } ?? "•"
        }
    }
}

public nonisolated struct MarkdownTable: Equatable, Sendable {
    public nonisolated enum Alignment: Equatable, Sendable {
        case leading, center, trailing
    }

    public var alignments: [Alignment]
    public var header: [AttributedString]
    /// Every row has a cell for each column.
    public var rows: [[AttributedString]]

    public init(alignments: [Alignment], header: [AttributedString], rows: [[AttributedString]]) {
        self.alignments = alignments
        self.header = header
        self.rows = rows
    }
}

/// Turns Apple's parsed Markdown, whose runs say which blocks they're in,
/// into a tree of blocks.
nonisolated enum MarkdownBlockBuilder {
    private final class Node {
        let kind: PresentationIntent.Kind?
        let identity: Int
        var children: [Node] = []
        var text = AttributedString()

        init(kind: PresentationIntent.Kind?, identity: Int) {
            self.kind = kind
            self.identity = identity
        }
    }

    static func blocks(from parsed: AttributedString) -> [MarkdownBlock] {
        let root = Node(kind: nil, identity: Int.min)
        for run in parsed.runs {
            var piece = AttributedString(parsed[run.range])
            piece.presentationIntent = nil
            if let intent = run.inlinePresentationIntent, intent.contains(.softBreak) || intent.contains(.lineBreak) {
                // Lines typed one under another stay that way.
                piece = AttributedString("\n")
            }
            if let image = run.imageURL {
                // Notes can't show pictures: the picture's text links to it.
                piece.imageURL = nil
                if piece.link == nil { piece.link = image }
            }

            var node = root
            let components = run.presentationIntent?.components.reversed() ?? []
            if components.isEmpty {
                // Text outside any block, which shouldn't happen: a paragraph.
                if let last = root.children.last, last.kind == nil {
                    node = last
                } else {
                    let paragraph = Node(kind: nil, identity: Int.min + 1)
                    root.children.append(paragraph)
                    node = paragraph
                }
            }
            for component in components {
                if let last = node.children.last, last.identity == component.identity {
                    node = last
                } else {
                    let child = Node(kind: component.kind, identity: component.identity)
                    node.children.append(child)
                    node = child
                }
            }
            node.text.append(piece)
        }
        return blocks(root.children)
    }

    private static func blocks(_ nodes: [Node]) -> [MarkdownBlock] {
        nodes.compactMap(block)
    }

    private static func block(_ node: Node) -> MarkdownBlock? {
        switch node.kind {
        case .header(let level)?:
            return .heading(level: min(max(level, 1), 6), node.text)
        case .orderedList?, .unorderedList?:
            let ordered = if case .orderedList? = node.kind { true } else { false }
            return .list(node.children.map { item($0, ordered: ordered) })
        case .blockQuote?:
            return .quote(blocks(node.children))
        case .codeBlock(let language)?:
            var code = String(node.text.characters)
            if code.hasSuffix("\n") { code.removeLast() }
            return .code(language: language?.trimmingCharacters(in: .whitespaces).nilIfEmpty, code)
        case .thematicBreak?:
            return .rule
        case .table(let columns)?:
            return .table(table(node, columns: columns))
        case .paragraph?, nil:
            return .paragraph(node.text)
        default:
            // A row, cell or item out of place, or something newer: its text.
            let text = node.text + node.children.reduce(AttributedString()) { $0 + $1.text }
            return text.characters.isEmpty ? nil : .paragraph(text)
        }
    }

    private static func item(_ node: Node, ordered: Bool) -> MarkdownListItem {
        var number: Int?
        if ordered, case .listItem(let ordinal)? = node.kind { number = ordinal }
        var item = MarkdownListItem(number: number, blocks: blocks(node.children))
        // "[ ] " or "[x] " opening the item's first paragraph makes it a task.
        if case .paragraph(var text)? = item.blocks.first {
            let start = String(text.characters.prefix(4))
            let task: MarkdownListItem.Task? = switch start {
            case "[ ] ": .toDo
            case "[x] ", "[X] ": .done
            default: nil
            }
            if let task {
                text.removeSubrange(text.startIndex..<text.characters.index(text.startIndex, offsetBy: 4))
                item.task = task
                item.blocks[0] = .paragraph(text)
            }
        }
        return item
    }

    private static func table(_ node: Node, columns: [PresentationIntent.TableColumn]) -> MarkdownTable {
        let alignments: [MarkdownTable.Alignment] = columns.map {
            switch $0.alignment {
            case .center: .center
            case .right: .trailing
            default: .leading
            }
        }
        func cells(_ row: Node) -> [AttributedString] {
            var cells = Array(repeating: AttributedString(), count: alignments.count)
            for cell in row.children {
                if case .tableCell(let column)? = cell.kind, cells.indices.contains(column) {
                    cells[column] = cell.text
                }
            }
            return cells
        }
        var header = Array(repeating: AttributedString(), count: alignments.count)
        var rows: [[AttributedString]] = []
        for row in node.children {
            switch row.kind {
            case .tableHeaderRow?: header = cells(row)
            case .tableRow?: rows.append(cells(row))
            default: break
            }
        }
        return MarkdownTable(alignments: alignments, header: header, rows: rows)
    }
}

private extension String {
    nonisolated var nilIfEmpty: String? { isEmpty ? nil : self }
}
