import BenchBookCore
import BenchBookModel
import Foundation
import SwiftData

/// Imports kits and aftermarket parts from a CSV file with a header row: a
/// Scalemates stash export, or BenchBook's own kit or aftermarket export
/// (which have a "BenchBook ID" column). Columns are found by name, in any
/// order and case; others are ignored.
///
/// Each row is one physical kit or part. The Type column decides which
/// (`ScalematesRowKind`): kits go to Kits, parts to Aftermarket (#119), and
/// anything else is skipped. Scalemates rows have no ID, so they're matched
/// to the library by count: three rows for a kit the library has once adds
/// two. BenchBook rows match their entry by ID.
public struct KitCSVImporter {
    public struct Summary: Equatable, Sendable {
        /// Kits.
        public var added = 0
        /// Existing kits the file changed.
        public var updated = 0
        /// Rows for kits the library already has as they are.
        public var unchanged = 0
        /// The same, for aftermarket parts.
        public var partsAdded = 0
        public var partsUpdated = 0
        public var partsUnchanged = 0
        /// Rows that aren't kits, by their Type, most first.
        public var skipped: [(type: String, count: Int)] = []
        /// "Line 7: a kit needs a brand and a name." etc.
        public var problems: [String] = []

        public init(added: Int = 0, updated: Int = 0, unchanged: Int = 0, skipped: [(type: String, count: Int)] = [], problems: [String] = []) {
            self.added = added
            self.updated = updated
            self.unchanged = unchanged
            self.skipped = skipped
            self.problems = problems
        }

        public var skippedCount: Int { skipped.reduce(0) { $0 + $1.count } }

        public static func == (lhs: Summary, rhs: Summary) -> Bool {
            lhs.added == rhs.added && lhs.updated == rhs.updated && lhs.unchanged == rhs.unchanged
                && lhs.partsAdded == rhs.partsAdded && lhs.partsUpdated == rhs.partsUpdated
                && lhs.partsUnchanged == rhs.partsUnchanged
                && lhs.skipped.map(\.type) == rhs.skipped.map(\.type) && lhs.skipped.map(\.count) == rhs.skipped.map(\.count)
                && lhs.problems == rhs.problems
        }
    }

    public enum ImportError: LocalizedError, Equatable {
        case empty
        case missingColumns([String])

        public var errorDescription: String? {
            switch self {
            case .empty:
                String(localized: "The file has no rows to import.", bundle: #bundle)
            case .missingColumns(let names):
                String(localized: "The file's first row must name the columns. Missing: \(names.formatted(.list(type: .and))).", bundle: #bundle)
            }
        }
    }

    public enum Column: CaseIterable {
        case id, brand, name, scale, number, type, partType, material, fits, price, link, owned, status, rating,
             forSale, salePrice, notes

        public var headers: Set<String> {
            switch self {
            case .id: ["benchbook id"]
            case .brand: ["brand", "manufacturer"]
            case .name: ["title", "name"]
            case .scale: ["scale"]
            case .number: ["number", "kit number"]
            case .type: ["type"]
            case .partType: ["part type"]
            case .material: ["material"]
            case .fits: ["fits"]
            case .price: ["price", "price paid"]
            case .link: ["link", "url"]
            case .owned: ["owned"]
            case .status: ["status"]
            case .rating: ["rating"]
            case .forSale: ["for sale"]
            case .salePrice: ["sale price"]
            case .notes: ["notes"]
            }
        }
    }

    /// The Scalemates type of a kit. Other rows are decals, detail sets and so on.
    public nonisolated static let kitType = ScalematesRowKind.kitType
    /// The Type that BenchBook's aftermarket export writes on every row.
    public nonisolated static let partType = "Aftermarket"

    public let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    /// One kit or part row, read and checked.
    private struct Row {
        let line: Int
        var isPart = false
        /// A part's type: from the file, a Scalemates type or the title.
        var partType: AftermarketType?
        /// Only in BenchBook's aftermarket files: `.some(nil)` for none.
        var material: AftermarketMaterial??
        var fits: String??
        var id: UUID?
        var brand: String
        var name: String
        var scale: String?
        var number: String?
        var link: URL?
        var price: Decimal?
        // Only in BenchBook's own files.
        var isOwned: Bool?
        var status: KitStatus?
        var rating: Int??
        var isForSale: Bool?
        var salePrice: Decimal?
        var notes: String??
    }

    @discardableResult
    public func importCSV(_ text: String) throws -> Summary {
        let table = CSVParser.parse(text)
        guard let header = table.first else { throw ImportError.empty }

        var columns: [Column: Int] = [:]
        for (index, title) in header.fields.enumerated() {
            let key = title.trimmingCharacters(in: .whitespaces).lowercased()
            if let column = Column.allCases.first(where: { $0.headers.contains(key) }), columns[column] == nil {
                columns[column] = index
            }
        }
        let missing = [(Column.brand, "Brand"), (Column.name, "Title")].filter { columns[$0.0] == nil }.map(\.1)
        guard missing.isEmpty else { throw ImportError.missingColumns(missing) }
        guard table.count > 1 else { throw ImportError.empty }

        let isBenchBookFile = columns[.id] != nil
        var summary = Summary()
        var skipped: [String: (name: String, count: Int)] = [:]
        var rows: [Row] = []

        for record in table.dropFirst() {
            func value(_ column: Column) -> String? {
                guard let index = columns[column], record.fields.indices.contains(index) else { return nil }
                return record.fields[index].trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let line = record.line

            let kind = ScalematesRowKind(type: value(.type))
            if kind == .other, let type = value(.type)?.trimmedOrNil {
                skipped[type.lowercased(), default: (type, 0)].count += 1
                continue
            }
            guard let brand = value(.brand)?.trimmedOrNil, let name = value(.name)?.trimmedOrNil else {
                summary.problems.append(kind == .kit
                    ? String(localized: "Line \(line): a kit needs a brand and a name.", bundle: #bundle)
                    : String(localized: "Line \(line): a part needs a brand and a name.", bundle: #bundle))
                continue
            }
            var row = Row(line: line, brand: brand, name: name,
                          scale: value(.scale).map(ScaleText.normalized)?.trimmedOrNil, number: value(.number)?.trimmedOrNil)
            row.id = value(.id).flatMap(UUID.init(uuidString:))
            if case .part(let fileType) = kind {
                row.isPart = true
                if let text = value(.partType)?.trimmedOrNil {
                    if let type = AftermarketType(csvText: text) {
                        row.partType = type
                    } else {
                        summary.problems.append(String(localized: "Line \(line): “\(text)” isn't a part type, so it's Other.", bundle: #bundle))
                        row.partType = .other
                    }
                } else if !isBenchBookFile {
                    row.partType = fileType ?? AftermarketType.guess(fromTitle: name) ?? .detailSet
                }
                // In a BenchBook file an empty Part Type leaves the part's
                // type alone; a new part is a detail set.
                if let text = value(.material) {
                    if text.isEmpty {
                        row.material = .some(nil)
                    } else if let material = AftermarketMaterial(csvText: text) {
                        row.material = .some(material)
                    } else {
                        summary.problems.append(String(localized: "Line \(line): “\(text)” isn't a material, so it was left out.", bundle: #bundle))
                    }
                } else if !isBenchBookFile, row.partType?.isDecals == false {
                    row.material = AftermarketMaterial.guess(fromTitle: name).map { .some($0) }
                }
                if let fits = value(.fits) { row.fits = .some(fits.trimmedOrNil) }
            }

            if let text = value(.link)?.trimmedOrNil {
                if let url = WebAddress.parse(text) {
                    row.link = url
                } else {
                    summary.problems.append(String(localized: "Line \(line): “\(text)” isn't a web address, so the link was left out.", bundle: #bundle))
                }
            }
            row.price = price(value(.price), line: line, zeroIsBlank: !isBenchBookFile, problems: &summary.problems)
            row.salePrice = price(value(.salePrice), line: line, zeroIsBlank: false, problems: &summary.problems)

            if isBenchBookFile {
                if let owned = value(.owned) { row.isOwned = Self.isYes(owned) }
                if let forSale = value(.forSale) { row.isForSale = Self.isYes(forSale) }
                if let notes = value(.notes) { row.notes = .some(notes.trimmedOrNil) }
                if let text = value(.status)?.trimmedOrNil {
                    // The file's words are English whatever the Mac's language.
                    if let status = KitStatus(rawValue: text.lowercased()) {
                        row.status = status
                    } else {
                        summary.problems.append(String(localized: "Line \(line): “\(text)” isn't a status. Use BNIB, Opened, WIP or Built.", bundle: #bundle, comment: "An import problem. BNIB, Opened, WIP and Built are the values the CSV file's Status column takes; keep them in English."))
                    }
                }
                if let text = value(.rating) {
                    if text.isEmpty {
                        row.rating = .some(nil)
                    } else if let stars = Int(text), Kit.ratingRange.contains(stars) {
                        row.rating = .some(stars)
                    } else {
                        summary.problems.append(String(localized: "Line \(line): “\(text)” isn't a rating from 1 to 5.", bundle: #bundle))
                    }
                }
            }
            rows.append(row)
        }

        summary.skipped = skipped.values
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            .map { (type: $0.name, count: $0.count) }

        let kitRows = rows.filter { !$0.isPart }
        let partRows = rows.filter(\.isPart)
        let kits = try context.fetch(FetchDescriptor<Kit>(sortBy: [SortDescriptor(\.createdAt)]))
        let parts = try context.fetch(FetchDescriptor<AftermarketItem>(sortBy: [SortDescriptor(\.createdAt)]))
        var kitCounts = Counts()
        var partCounts = Counts()
        if isBenchBookFile {
            importBenchBookRows(kitRows, into: kits, counts: &kitCounts)
            importBenchBookRows(partRows, into: parts, counts: &partCounts)
        } else {
            importScalematesRows(kitRows, into: kits, counts: &kitCounts)
            importScalematesRows(partRows, into: parts, counts: &partCounts)
        }
        (summary.added, summary.updated, summary.unchanged) = (kitCounts.added, kitCounts.updated, kitCounts.unchanged)
        (summary.partsAdded, summary.partsUpdated, summary.partsUnchanged) =
            (partCounts.added, partCounts.updated, partCounts.unchanged)

        // One save for the whole file: it all imports, or nothing does.
        try context.saveOrRollback(touchingProjects: false)
        return summary
    }

    private struct Counts {
        var added = 0
        var updated = 0
        var unchanged = 0
    }

    // MARK: Scalemates

    /// Rows for the same kit or part are compared with the library's entries
    /// for it: owned entries count first, then entries that aren't owned
    /// become owned, then new entries are added for any rows left.
    private func importScalematesRows<Entry: StashEntry>(_ rows: [Row], into entries: [Entry], counts: inout Counts) {
        var groups: [[Row]] = []
        for row in rows {
            if let index = groups.firstIndex(where: { Self.isSame(row, $0[0]) }) {
                groups[index].append(row)
            } else {
                groups.append([row])
            }
        }

        var claimed = Set<PersistentIdentifier>()
        for group in groups {
            let first = group[0]
            let matches = entries.filter { entry in
                !claimed.contains(entry.persistentModelID) && Self.isSame(first, entry)
            }
            claimed.formUnion(matches.map(\.persistentModelID))
            let owned = matches.filter(\.isOwned)
            let notOwned = matches.filter { !$0.isOwned }

            var changed = Set<PersistentIdentifier>()
            // The details on every entry for the kit follow the file.
            for entry in matches where Self.applyDetails(first, to: entry) {
                changed.insert(entry.persistentModelID)
            }

            var kept = owned
            for entry in notOwned.prefix(max(group.count - owned.count, 0)) {
                entry.isOwned = true
                changed.insert(entry.persistentModelID)
                kept.append(entry)
            }
            while kept.count < group.count {
                let entry = Entry.makeForImport(id: UUID(), brand: first.brand, name: first.name, partType: first.partType)
                context.insert(entry)
                _ = Self.applyDetails(first, to: entry)
                Self.applyPartDetails(first, to: entry)
                kept.append(entry)
                counts.added += 1
            }

            // Prices only fill entries that have none, row by row.
            let existing = Set(matches.map(\.persistentModelID))
            for (row, entry) in zip(group, kept) where entry.pricePaid == nil {
                guard let price = row.price else { continue }
                entry.pricePaid = price
                if existing.contains(entry.persistentModelID) { changed.insert(entry.persistentModelID) }
            }

            for entry in matches where changed.contains(entry.persistentModelID) { entry.updatedAt = .now }
            counts.updated += changed.count
            // Rows whose entry was already there, just as the file has it.
            counts.unchanged += kept.prefix(group.count).filter {
                existing.contains($0.persistentModelID) && !changed.contains($0.persistentModelID)
            }.count
        }
    }

    /// Updates brand, name, scale, number and link from the file. Blank
    /// values in the file never clear the entry's. Returns whether it changed.
    private static func applyDetails<Entry: StashEntry>(_ row: Row, to entry: Entry) -> Bool {
        var changed = false
        func set<T: Equatable>(_ keyPath: ReferenceWritableKeyPath<Entry, T>, _ value: T) {
            if entry[keyPath: keyPath] != value {
                entry[keyPath: keyPath] = value
                changed = true
            }
        }
        set(\.stashBrand, row.brand)
        set(\.stashName, row.name)
        if let scale = row.scale { set(\.scale, scale) }
        if let number = row.number { set(\.stashNumber, number) }
        if let link = row.link { set(\.stashLink, link) }
        return changed
    }

    /// A new part's type and material from a Scalemates row.
    private static func applyPartDetails(_ row: Row, to entry: some StashEntry) {
        guard let item = entry as? AftermarketItem else { return }
        if let type = row.partType { item.typeRaw = type.rawValue }
        if let material = row.material { item.materialRaw = material?.rawValue }
    }

    // MARK: BenchBook

    /// Each row matches its entry by BenchBook ID and sets every field the
    /// file has. Rows without a known ID are added.
    private func importBenchBookRows<Entry: StashEntry>(_ rows: [Row], into entries: [Entry], counts: inout Counts) {
        var byID = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for row in rows {
            if let id = row.id, let entry = byID[id] {
                if Self.applyAll(row, to: entry) {
                    entry.updatedAt = .now
                    counts.updated += 1
                } else {
                    counts.unchanged += 1
                }
            } else {
                let entry = Entry.makeForImport(id: row.id ?? UUID(), brand: row.brand, name: row.name, partType: row.partType)
                context.insert(entry)
                _ = Self.applyAll(row, to: entry)
                byID[entry.id] = entry
                counts.added += 1
            }
        }
    }

    private static func applyAll<Entry: StashEntry>(_ row: Row, to entry: Entry) -> Bool {
        var changed = applyDetails(row, to: entry)
        func set<T: Equatable>(_ keyPath: ReferenceWritableKeyPath<Entry, T>, _ value: T) {
            if entry[keyPath: keyPath] != value {
                entry[keyPath: keyPath] = value
                changed = true
            }
        }
        if let isOwned = row.isOwned { set(\.isOwned, isOwned) }
        if let status = row.status { set(\.statusRaw, status.rawValue) }
        if let rating = row.rating { set(\.rating, rating) }
        if let price = row.price { set(\.pricePaid, Optional(price)) }
        if let isForSale = row.isForSale { set(\.isForSale, isForSale) }
        if let salePrice = row.salePrice { set(\.salePrice, Optional(salePrice)) }
        if let notes = row.notes { set(\.notes, notes) }
        if let item = entry as? AftermarketItem {
            if let type = row.partType, item.typeRaw != type.rawValue {
                item.typeRaw = type.rawValue
                changed = true
            }
            if let material = row.material, item.materialRaw != material?.rawValue {
                item.materialRaw = material?.rawValue
                changed = true
            }
            if let fits = row.fits, item.fits != fits {
                item.fits = fits
                changed = true
            }
        }
        return changed
    }

    // MARK: Helpers

    private static func isSame(_ row: Row, _ other: Row) -> Bool {
        isSame(row, (other.brand, other.name, other.number, other.scale, other.link))
    }

    private static func isSame(_ row: Row, _ entry: some StashEntry) -> Bool {
        isSame(row, (entry.stashBrand, entry.stashName, entry.stashNumber, entry.scale, entry.stashLink))
    }

    /// The same kit, as the editor decides it. Rows with neither a number nor
    /// a Scalemates address also match on brand, name and scale, so
    /// importing such a file twice doesn't add everything again.
    private static func isSame(_ row: Row, _ other: (brand: String, name: String, number: String?, scale: String?, link: URL?)) -> Bool {
        if KitIdentity.isSameKit(brand: row.brand, number: row.number, scale: row.scale, link: row.link,
                                 as: (other.brand, other.number, other.scale, other.link)) {
            return true
        }
        let neitherIdentified = row.number == nil && other.number == nil
            && KitIdentity.scalematesKey(row.link) == nil && KitIdentity.scalematesKey(other.link) == nil
        return neitherIdentified
            && KitIdentity.fold(row.brand) == KitIdentity.fold(other.brand)
            && KitIdentity.fold(row.name) == KitIdentity.fold(other.name)
            && KitIdentity.scaleKey(row.scale) == KitIdentity.scaleKey(other.scale)
    }

    /// Nil for blank, and for 0 in a Scalemates file, which means not entered.
    private func price(_ text: String?, line: Int, zeroIsBlank: Bool, problems: inout [String]) -> Decimal? {
        guard let text = text?.trimmedOrNil else { return nil }
        guard let price = KitPrice.parse(text) else {
            problems.append(String(localized: "Line \(line): “\(text)” isn't a price, so it was left out.", bundle: #bundle))
            return nil
        }
        return zeroIsBlank && price == 0 ? nil : price
    }

    public static func isYes(_ text: String) -> Bool {
        ["yes", "y", "true", "1", "x", "✓", "✔"].contains(text.trimmingCharacters(in: .whitespaces).lowercased())
    }
}

/// A kit or an aftermarket part, as a stash file sees it (#119): one
/// physical thing with a brand, name, scale, number and link, owned or not,
/// with a kit status, rating and prices.
public protocol StashEntry: PersistentModel {
    var id: UUID { get }
    var updatedAt: Date { get set }
    var stashBrand: String { get set }
    var stashName: String { get set }
    var scale: String? { get set }
    var stashNumber: String? { get set }
    var stashLink: URL? { get set }
    var isOwned: Bool { get set }
    var statusRaw: String { get set }
    var rating: Int? { get set }
    var pricePaid: Decimal? { get set }
    var isForSale: Bool { get set }
    var salePrice: Decimal? { get set }
    var notes: String? { get set }

    /// A new entry for an imported row, owned and BNIB.
    static func makeForImport(id: UUID, brand: String, name: String, partType: AftermarketType?) -> Self
}

extension Kit: StashEntry {
    public var stashBrand: String { get { brand } set { brand = newValue } }
    public var stashName: String { get { name } set { name = newValue } }
    public var stashNumber: String? { get { number } set { number = newValue } }
    public var stashLink: URL? { get { link } set { link = newValue } }

    public static func makeForImport(id: UUID, brand: String, name: String, partType: AftermarketType?) -> Self {
        Self(id: id, brand: brand, name: name)
    }
}

extension AftermarketItem: StashEntry {
    public var stashBrand: String { get { manufacturer } set { manufacturer = newValue } }
    public var stashName: String { get { productName } set { productName = newValue } }
    public var stashNumber: String? { get { productNumber } set { productNumber = newValue } }
    public var stashLink: URL? { get { productURL } set { productURL = newValue } }

    public static func makeForImport(id: UUID, brand: String, name: String, partType: AftermarketType?) -> Self {
        Self(id: id, productName: name, manufacturer: brand, typeRaw: (partType ?? .detailSet).rawValue)
    }
}
