import BenchBookModel
import Foundation

/// Writes kits as a CSV file that `KitCSVImporter` reads back unchanged:
/// one row per kit entry. Pictures aren't included; backups have them.
public nonisolated enum KitCSVExporter {
    public struct Row: Equatable, Sendable {
        public var id: UUID
        public var brand: String
        public var name: String
        public var scale: String?
        public var number: String?
        public var pricePaid: Decimal?
        public var link: URL?
        public var isOwned: Bool
        public var statusRaw: String
        public var rating: Int?
        public var isForSale: Bool
        public var salePrice: Decimal?
        public var notes: String?
        public var createdAt: Date

        public init(id: UUID, brand: String, name: String, scale: String? = nil, number: String? = nil, pricePaid: Decimal? = nil, link: URL? = nil, isOwned: Bool, statusRaw: String, rating: Int? = nil, isForSale: Bool, salePrice: Decimal? = nil, notes: String? = nil, createdAt: Date) {
            self.id = id
            self.brand = brand
            self.name = name
            self.scale = scale
            self.number = number
            self.pricePaid = pricePaid
            self.link = link
            self.isOwned = isOwned
            self.statusRaw = statusRaw
            self.rating = rating
            self.isForSale = isForSale
            self.salePrice = salePrice
            self.notes = notes
            self.createdAt = createdAt
        }
    }

    public struct Options: Equatable, Sendable {
        /// Notes are personal, so they're left out unless asked for.
        public var includesNotes = false

        public init(includesNotes: Bool = false) {
            self.includesNotes = includesNotes
        }
    }

    public static let header = [
        "BenchBook ID", "Brand", "Title", "Scale", "Number", "Type", "Price", "Link",
        "Owned", "Status", "Rating", "For Sale", "Sale Price",
    ]

    @MainActor
    public static func rows(for kits: [Kit]) -> [Row] {
        kits.map { kit in
            Row(id: kit.id, brand: kit.brand, name: kit.name, scale: kit.scale, number: kit.number,
                pricePaid: kit.pricePaid, link: kit.link, isOwned: kit.isOwned, statusRaw: kit.statusRaw,
                rating: kit.stars, isForSale: kit.isForSale, salePrice: kit.salePrice, notes: kit.notes,
                createdAt: kit.createdAt)
        }
    }

    /// Sorted by brand, number and scale, then the order they were added.
    /// Prices use a full stop whatever the Mac's region. Lines end in CRLF,
    /// as spreadsheets expect.
    public static func csv(_ rows: [Row], options: Options = Options()) -> String {
        let header = header + (options.includesNotes ? ["Notes"] : [])
        let sorted = rows.sorted { a, b in
            for (x, y) in [(a.brand, b.brand), (a.number ?? "", b.number ?? ""), (a.scale ?? "", b.scale ?? "")] {
                let result = x.localizedStandardCompare(y)
                if result != .orderedSame { return result == .orderedAscending }
            }
            return a.createdAt < b.createdAt
        }
        let lines = [header] + sorted.map { row in
            var fields = [
                row.id.uuidString, row.brand, row.name, row.scale ?? "", row.number ?? "", KitCSVImporter.kitType,
                row.pricePaid.map(KitPrice.plain) ?? "", row.link?.absoluteString ?? "",
                row.isOwned ? "Yes" : "", status(row.statusRaw), row.rating.map(String.init) ?? "",
                row.isForSale ? "Yes" : "", row.salePrice.map(KitPrice.plain) ?? "",
            ]
            if options.includesNotes { fields.append(row.notes ?? "") }
            return fields
        }
        return lines.map { $0.map(escape).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    /// e.g. "BenchBook Kits 2026-11-19" (the Save dialog adds .csv).
    public static func filename(on date: Date = .now) -> String {
        String(localized: "BenchBook Kits \(date.formatted(.iso8601.year().month().day()))", bundle: #bundle)
    }

    /// BNIB, Opened, WIP or Built. An unknown stored status is written as
    /// it is, and reported if the file is imported.
    private static func status(_ raw: String) -> String {
        switch raw {
        case "bnib": "BNIB"
        case "opened": "Opened"
        case "wip": "WIP"
        case "built": "Built"
        default: raw
        }
    }

    /// Quotes fields with commas, quotes, line breaks or edge spaces.
    private static func escape(_ field: String) -> String {
        let needsQuotes = field.contains { $0 == "," || $0 == "\"" || $0.isNewline }
            || field.first?.isWhitespace == true || field.last?.isWhitespace == true
        guard needsQuotes else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
