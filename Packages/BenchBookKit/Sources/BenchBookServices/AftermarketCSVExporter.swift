import BenchBookModel
import Foundation

/// Writes aftermarket parts as a CSV file that `KitCSVImporter` reads back
/// unchanged (#119): one row per part, with Type "Aftermarket" and the part's
/// own type in Part Type. Pictures aren't included; backups have them.
public nonisolated enum AftermarketCSVExporter {
    public struct Row: Equatable, Sendable {
        public var id: UUID
        public var brand: String
        public var name: String
        public var scale: String?
        public var number: String?
        public var typeRaw: String
        public var materialRaw: String?
        public var fits: String?
        public var pricePaid: Decimal?
        public var link: URL?
        public var isOwned: Bool
        public var statusRaw: String
        public var rating: Int?
        public var isForSale: Bool
        public var salePrice: Decimal?
        public var notes: String?
        public var createdAt: Date
    }

    public static let header = [
        "BenchBook ID", "Brand", "Title", "Scale", "Number", "Type", "Part Type", "Material", "Fits", "Price", "Link",
        "Owned", "Status", "Rating", "For Sale", "Sale Price",
    ]

    @MainActor
    public static func rows(for items: [AftermarketItem]) -> [Row] {
        items.map { item in
            Row(id: item.id, brand: item.manufacturer, name: item.productName, scale: item.scale,
                number: item.productNumber, typeRaw: item.typeRaw, materialRaw: item.materialRaw, fits: item.fits,
                pricePaid: item.pricePaid, link: item.productURL, isOwned: item.isOwned, statusRaw: item.statusRaw,
                rating: item.stars, isForSale: item.isForSale, salePrice: item.salePrice, notes: item.notes,
                createdAt: item.createdAt)
        }
    }

    /// Sorted by brand, number and scale, then the order they were added.
    /// Words are English whatever the Mac's language; prices use a full
    /// stop. Lines end in CRLF, as spreadsheets expect.
    public static func csv(_ rows: [Row], options: KitCSVExporter.Options = KitCSVExporter.Options()) -> String {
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
                row.id.uuidString, row.brand, row.name, row.scale ?? "", row.number ?? "", KitCSVImporter.partType,
                AftermarketType(rawValue: row.typeRaw)?.englishName ?? row.typeRaw,
                row.materialRaw.map { AftermarketMaterial(rawValue: $0)?.englishName ?? $0 } ?? "",
                row.fits ?? "", row.pricePaid.map(KitPrice.plain) ?? "", row.link?.absoluteString ?? "",
                row.isOwned ? "Yes" : "", KitCSVExporter.status(row.statusRaw), row.rating.map(String.init) ?? "",
                row.isForSale ? "Yes" : "", row.salePrice.map(KitPrice.plain) ?? "",
            ]
            if options.includesNotes { fields.append(row.notes ?? "") }
            return fields
        }
        return lines.map { $0.map(KitCSVExporter.escape).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    /// e.g. "BenchBook Aftermarket 2026-11-19" (the Save dialog adds .csv).
    public static func filename(on date: Date = .now) -> String {
        String(localized: "BenchBook Aftermarket \(date.formatted(.iso8601.year().month().day()))", bundle: #bundle)
    }
}
