import BenchBookModel
import Foundation

/// Writes paints as a CSV file that `PaintCSVImporter` reads back, so a
/// catalogue can be shared with another BenchBook.
public nonisolated enum PaintCSVExporter {
    public struct Row: Equatable, Sendable {
        public var brand: String
        public var range: String
        public var code: String
        public var name: String
        /// `PaintStandardSystem.englishName`, e.g. "FS 595", or empty.
        public var standardSystem: String
        public var standardCode: String
        public var match: String
        public var type: String
        public var swatchHex: String?
        public var isOwned: Bool
        public var notes: String?

        public init(brand: String, range: String, code: String, name: String, standardSystem: String, standardCode: String, match: String, type: String, swatchHex: String? = nil, isOwned: Bool, notes: String? = nil) {
            self.brand = brand
            self.range = range
            self.code = code
            self.name = name
            self.standardSystem = standardSystem
            self.standardCode = standardCode
            self.match = match
            self.type = type
            self.swatchHex = swatchHex
            self.isOwned = isOwned
            self.notes = notes
        }
    }

    public struct Options: Equatable, Sendable {
        /// Ownership and notes are personal, so they're left out unless asked for.
        public var includesOwnership = false
        public var includesNotes = false

        public init(includesOwnership: Bool = false, includesNotes: Bool = false) {
            self.includesOwnership = includesOwnership
            self.includesNotes = includesNotes
        }
    }

    @MainActor
    public static func rows(for paints: [Paint]) -> [Row] {
        // Mixes aren't in the CSV; backups keep them.
        paints.filter { !$0.isMix }.map { paint in
            Row(brand: paint.brand, range: paint.range, code: paint.code, name: paint.name,
                standardSystem: paint.standard?.system.englishName ?? "",
                standardCode: paint.standard?.code ?? "", match: paint.match?.englishName ?? "",
                type: paint.type?.englishName ?? "", swatchHex: paint.swatchHex, isOwned: paint.isOwned, notes: paint.notes)
        }
    }

    /// Sorted by brand, range and code, with a header row of the importer's
    /// column names. Lines end in CRLF, as spreadsheets expect.
    public static func csv(_ rows: [Row], options: Options = Options()) -> String {
        var header = ["Brand", "Range", "Code", "Name", "Standard", "Standard Code", "Match", "Type", "Colour"]
        if options.includesOwnership { header.append("Owned") }
        if options.includesNotes { header.append("Notes") }

        let sorted = rows.sorted { a, b in
            for (x, y) in [(a.brand, b.brand), (a.range, b.range), (a.code, b.code)] {
                let result = x.localizedStandardCompare(y)
                if result != .orderedSame { return result == .orderedAscending }
            }
            return false
        }
        let lines = [header] + sorted.map { row in
            var fields = [row.brand, row.range, row.code, row.name, row.standardSystem, row.standardCode,
                          row.match, row.type, row.swatchHex ?? ""]
            if options.includesOwnership { fields.append(row.isOwned ? "yes" : "") }
            if options.includesNotes { fields.append(row.notes ?? "") }
            return fields
        }
        return lines.map { $0.map(escape).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    /// e.g. "BenchBook Paints 2026-11-09" (the Save dialog adds .csv).
    public static func filename(on date: Date = .now) -> String {
        String(localized: "BenchBook Paints \(date.formatted(.iso8601.year().month().day()))", bundle: #bundle)
    }

    /// Quotes fields with commas, quotes, line breaks or edge spaces.
    private static func escape(_ field: String) -> String {
        let needsQuotes = field.contains { $0 == "," || $0 == "\"" || $0.isNewline }
            || field.first?.isWhitespace == true || field.last?.isWhitespace == true
        guard needsQuotes else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
