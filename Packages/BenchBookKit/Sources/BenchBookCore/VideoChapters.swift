import Foundation

/// Finds the chapters a video's description lists, one per line:
///
///     0:00 Intro
///     3:12 - Cockpit
///     • 1:02:03 Painting
///
/// Follows YouTube's own rule, so ordinary times in the text aren't taken
/// for chapters: the list starts at 0:00, has at least three chapters, and
/// each starts after the one before. The list ends at the first line that
/// breaks the order.
public nonisolated enum VideoChapters {
    public struct Chapter: Equatable, Sendable {
        public var seconds: Double
        public var title: String

        public init(seconds: Double, title: String) {
            self.seconds = seconds
            self.title = title
        }
    }

    public static let minimumCount = 3
    public static let maxTitleLength = 200

    public static func parse(_ description: String) -> [Chapter] {
        let lines = description.split(whereSeparator: \.isNewline).compactMap(chapter)
        guard let start = lines.firstIndex(where: { $0.seconds == 0 }) else { return [] }
        var chapters = [lines[start]]
        for line in lines[(start + 1)...] {
            guard line.seconds > chapters[chapters.count - 1].seconds else { break }
            chapters.append(line)
        }
        return chapters.count >= minimumCount ? chapters : []
    }

    /// A line that starts with a time, after an optional bullet or bracket,
    /// followed by a title.
    static func chapter(_ line: Substring) -> Chapter? {
        var rest = line.drop { $0.isWhitespace }
        if let first = rest.first, "-–—•*·▶►▸>".contains(first) {
            rest = rest.dropFirst().drop { $0.isWhitespace }
        }
        if let first = rest.first, "([".contains(first) { rest = rest.dropFirst() }

        var time = rest.prefix { $0.isASCII && ($0.isNumber || $0 == ":") }
        // "1:15:00: Title": the colon after the time separates the title.
        if time.last == ":" { time = time.dropLast() }
        guard let seconds = seconds(in: time) else { return nil }
        rest = rest.dropFirst(time.count)
        if let first = rest.first, ")]".contains(first) { rest = rest.dropFirst() }
        // A time with no space after it is part of something else, like 1:48.5.
        guard rest.first?.isWhitespace == true || (rest.first.map { "-–—:|".contains($0) } ?? false) else { return nil }

        rest = rest.drop { $0.isWhitespace }
        if let first = rest.first, "-–—:|".contains(first) { rest = rest.dropFirst() }
        let title = rest.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return nil }
        return Chapter(seconds: seconds, title: String(title.prefix(maxTitleLength)))
    }

    /// "3:12" or "1:02:03": minutes and seconds, with hours optional. The
    /// last two parts have two digits.
    private static func seconds(in time: Substring) -> Double? {
        let parts = time.split(separator: ":", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count),
              parts.dropFirst().allSatisfy({ $0.count == 2 }),
              (1...2).contains(parts[0].count)
        else { return nil }
        let values = parts.compactMap { Int($0) }
        guard values.count == parts.count, values.dropFirst().allSatisfy({ $0 < 60 }) else { return nil }
        return Double(values.reduce(0) { $0 * 60 + $1 })
    }
}
