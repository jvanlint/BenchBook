import BenchBookCore
import Foundation

/// How far along one kit is. Stored as `Kit.statusRaw`.
public nonisolated enum KitStatus: String, CaseIterable, Identifiable, Sendable {
    /// Brand new in box: still sealed or untouched.
    case bnib
    case opened
    /// Work in progress, on the bench.
    case wip
    case built

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .bnib: String(localized: "BNIB", bundle: #bundle)
        case .opened: String(localized: "Opened", bundle: #bundle)
        case .wip: String(localized: "WIP", bundle: #bundle)
        case .built: String(localized: "Built", bundle: #bundle)
        }
    }

    /// What BNIB stands for, for help tags and VoiceOver.
    public var longName: String {
        switch self {
        case .bnib: String(localized: "Brand New in Box", bundle: #bundle)
        case .opened: String(localized: "Opened", bundle: #bundle)
        case .wip: String(localized: "Work in Progress", bundle: #bundle)
        case .built: String(localized: "Built", bundle: #bundle)
        }
    }
}

extension Kit {
    /// Unknown values, e.g. from a newer version, read as BNIB. Reading never
    /// changes the stored value; only setting a status does.
    public var status: KitStatus {
        get { KitStatus(rawValue: statusRaw) ?? .bnib }
        set { statusRaw = newValue.rawValue }
    }

    /// The rating as stars, 1 to 5, or nil. Out-of-range stored values,
    /// e.g. from a newer version, read as no rating.
    public var stars: Int? {
        get { rating.flatMap { Self.ratingRange.contains($0) ? $0 : nil } }
        set { rating = newValue.flatMap { Self.ratingRange.contains($0) ? $0 : nil } }
    }

    public static let ratingRange = 1...5

    /// Moves an owned kit forward to match its project: In Progress makes a
    /// BNIB or Opened kit WIP, and Completed makes it Built. It never moves a
    /// kit back, and leaves an unknown stored status alone. True if it changed.
    @discardableResult
    public func follow(_ projectStatus: ProjectStatus, now: Date = .now) -> Bool {
        guard isOwned, let target = KitStatus.following(statusRaw, projectStatus) else { return false }
        status = target
        updatedAt = now
        return true
    }
}

extension KitStatus {
    /// The status an owned kit or part moves to when its project's status
    /// changes, or nil to stay: In Progress makes BNIB or Opened WIP, and
    /// Completed makes anything Built. Never back, and an unknown stored
    /// status stays.
    public nonisolated static func following(_ statusRaw: String, _ projectStatus: ProjectStatus) -> KitStatus? {
        switch projectStatus {
        case .inProgress:
            statusRaw == KitStatus.bnib.rawValue || statusRaw == KitStatus.opened.rawValue ? .wip : nil
        case .completed:
            statusRaw != KitStatus.built.rawValue ? .built : nil
        case .researching, .paused:
            nil
        }
    }
}

extension Kit {
    /// e.g. "Italeri 1:72 Super Cobra (1234)".
    public var displayName: String {
        [brand, scale, name].compactMap { $0?.trimmedOrNil }.joined(separator: " ")
            + (number?.trimmedOrNil.map { " (\($0))" } ?? "")
    }

    // Sort keys for the table. Optional values sort after filled ones.

    public var scaleSortKey: String { scale ?? "" }
    public var numberSortKey: String { number ?? "" }
    /// BNIB, Opened, WIP, Built, then kits that aren't owned.
    public var statusSortKey: Int { isOwned ? (KitStatus.allCases.firstIndex(of: status) ?? 0) : KitStatus.allCases.count }
    /// Highest rating first, unrated last.
    public var ratingSortKey: Int { 6 - (stars ?? 0) }
    public var pricePaidSortKey: Decimal { pricePaid ?? .greatestFiniteMagnitude }
    public var salePriceSortKey: Decimal { salePrice ?? .greatestFiniteMagnitude }
    public var forSaleSortKey: Int { isForSale ? 0 : 1 }
    /// Kits in a project first, by project name.
    public var projectSortKey: String { project.map { "0" + $0.name } ?? "1" }

    /// Still to buy for a build: not owned, and in a project that isn't Completed.
    public var isNeeded: Bool {
        guard !isOwned, let project else { return false }
        return project.status != .completed
    }
}

/// When two kit entries are copies of the same kit.
public nonisolated enum KitIdentity {
    /// Two entries are the same kit when they have the same Scalemates
    /// address, or the same brand, number and scale. Without a number,
    /// brand and scale alone are too loose, so only the address counts.
    public static func isSameKit(
        brand: String, number: String?, scale: String?, link: URL?,
        as other: (brand: String, number: String?, scale: String?, link: URL?)
    ) -> Bool {
        if let key = scalematesKey(link), key == scalematesKey(other.link) { return true }
        guard let number = fold(number), !number.isEmpty else { return false }
        return fold(brand) == fold(other.brand) && number == fold(other.number) && scaleKey(scale) == scaleKey(other.scale)
    }

    /// A Scalemates page address without "www.", query or trailing slash,
    /// in lower case. Nil for other sites.
    public static func scalematesKey(_ url: URL?) -> String? {
        guard let url, var host = url.host()?.lowercased() else { return nil }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        guard host == "scalemates.com" || host.hasSuffix(".scalemates.com") else { return nil }
        var path = url.path().lowercased()
        while path.hasSuffix("/") { path.removeLast() }
        return host + path
    }

    /// Lower case, without spaces.
    /// A scale as compared: "72", "1/72" and "1:72" are the same scale (#117).
    public static func scaleKey(_ scale: String?) -> String {
        fold(scale.map(ScaleText.normalized)) ?? ""
    }

    public static func fold(_ text: String?) -> String? {
        text.map { $0.lowercased().filter { !$0.isWhitespace } }
    }
}

extension Kit {
    public func isSameKit(as other: Kit) -> Bool {
        KitIdentity.isSameKit(brand: brand, number: number, scale: scale, link: link,
                              as: (other.brand, other.number, other.scale, other.link))
    }
}

/// Amounts of money typed by the user or read from a file.
public nonisolated enum KitPrice {
    /// Reads "25", "25.00", "25,00", "$18.50", "1,250.00" or "1.250,00".
    /// Nil for empty, negative or unreadable text.
    ///
    /// - With both "." and ",", the last one is the decimal point.
    /// - One separator used more than once groups thousands: "1,250,000".
    /// - One separator used once is the decimal point, unless it has one to
    ///   three digits before it and exactly three after: "1,250" is 1250.
    public static func parse(_ text: String) -> Decimal? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("-") else { return nil }
        // Leaves out currency symbols and codes, and spaces grouping thousands.
        let kept = trimmed.filter { $0.isASCII && ($0.isNumber || $0 == "." || $0 == ",") }
        guard kept.contains(where: \.isNumber) else { return nil }

        let separatorKinds = Set(kept.filter { $0 == "." || $0 == "," })
        let decimalPoint: Character?
        if separatorKinds.count == 2 {
            decimalPoint = kept.last { $0 == "." || $0 == "," }
        } else if let only = separatorKinds.first {
            let parts = kept.split(separator: only, omittingEmptySubsequences: false)
            let groupsThousands = parts.count > 2
                || (parts.count == 2 && (1...3).contains(parts[0].count) && parts[0] != "0" && parts[1].count == 3)
            decimalPoint = groupsThousands ? nil : only
        } else {
            decimalPoint = nil
        }

        let plain = String(kept.compactMap { character -> Character? in
            if character.isNumber { return character }
            return character == decimalPoint ? "." : nil
        })
        return Decimal(string: plain, locale: Locale(identifier: "en_US_POSIX"))
    }

    /// A plain number with a full stop and two decimals, e.g. "25.00", for
    /// files and backups.
    public static func plain(_ amount: Decimal) -> String {
        amount.formatted(.number.precision(.fractionLength(2)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
    }

    /// In the Mac's currency and format, e.g. "$18.50".
    public static func display(_ amount: Decimal, locale: Locale = .current) -> String {
        amount.formatted(.currency(code: locale.currency?.identifier ?? "USD").locale(locale))
    }
}

/// The kit editor's fields, as typed. Nothing is saved until Save.
public struct KitDraft: Equatable {
    public var brand = ""
    public var name = ""
    public var scale = ""
    public var number = ""
    public var isOwned = true
    public var status = KitStatus.bnib
    public var stars: Int?
    public var link = ""
    public var pricePaid = ""
    public var isForSale = false
    public var salePrice = ""
    public var notes = ""

    public init() {}

    public init(kit: Kit) {
        brand = kit.brand
        name = kit.name
        scale = kit.scale ?? ""
        number = kit.number ?? ""
        isOwned = kit.isOwned
        status = kit.status
        stars = kit.stars
        link = kit.link?.absoluteString ?? ""
        pricePaid = kit.pricePaid.map(KitPrice.plain) ?? ""
        isForSale = kit.isForSale
        salePrice = kit.salePrice.map(KitPrice.plain) ?? ""
        notes = kit.notes ?? ""
    }

    public var hasValidBrand: Bool { brand.trimmedOrNil != nil }
    public var hasValidName: Bool { name.trimmedOrNil != nil }
    public var parsedLink: URL? { WebAddress.parse(link) }
    public var hasValidLink: Bool { link.trimmedOrNil == nil || parsedLink != nil }
    public var hasValidPricePaid: Bool { pricePaid.trimmedOrNil == nil || KitPrice.parse(pricePaid) != nil }
    public var hasValidSalePrice: Bool { salePrice.trimmedOrNil == nil || KitPrice.parse(salePrice) != nil }

    public var isValid: Bool {
        hasValidBrand && hasValidName && hasValidLink && hasValidPricePaid && hasValidSalePrice
    }
}

/// Which kits the Kits screen shows.
public struct KitFilter: Equatable {
    public enum Ownership: String, CaseIterable, Identifiable {
        case all, owned, notOwned, forSale, unallocated, needed
        public var id: String { rawValue }

        public var displayName: String {
            switch self {
            case .all: String(localized: "All Kits", bundle: #bundle)
            case .owned: String(localized: "Owned", bundle: #bundle)
            case .notOwned: String(localized: "Not Owned", bundle: #bundle)
            case .forSale: String(localized: "For Sale", bundle: #bundle)
            case .unallocated: String(localized: "Not in a Project", bundle: #bundle)
            case .needed: String(localized: "Needed", bundle: #bundle)
            }
        }
    }

    /// A `PaintFilterOption.key`; nil shows every brand.
    public var brand: String?
    /// A `PaintFilterOption.key`; nil shows every scale.
    public var scale: String?
    /// Only owned kits have a status, so choosing one shows owned kits only.
    public var status: KitStatus?

    public var ownership = Ownership.all

    public init(brand: String? = nil, scale: String? = nil, status: KitStatus? = nil, ownership: Ownership = .all) {
        self.brand = brand
        self.scale = scale
        self.status = status
        self.ownership = ownership
    }

    public var isActive: Bool { brand != nil || scale != nil || status != nil || ownership != .all }

    public func includes(_ kit: Kit) -> Bool {
        (brand == nil || PaintIdentity.words(kit.brand) == brand)
            && (scale == nil || PaintIdentity.words(kit.scale ?? "") == scale)
            && (status == nil || (kit.isOwned && kit.status == status))
            && includesOwnership(of: kit)
    }

    private func includesOwnership(of kit: Kit) -> Bool {
        switch ownership {
        case .all: true
        case .owned: kit.isOwned
        case .notOwned: !kit.isOwned
        case .forSale: kit.isForSale
        case .unallocated: kit.project == nil
        case .needed: kit.isNeeded
        }
    }
}
