import BenchBookCore
import Foundation
import SwiftData

/// What an aftermarket part is. Stored as `AftermarketItem.typeRaw`; what
/// it's made of is `AftermarketMaterial`.
public nonisolated enum AftermarketType: String, CaseIterable, Identifiable, Sendable {
    case decals, decals3D, masks, wheels, tracks, guns, ordnance, interior, seats, engine, exhaust,
         airframe, undercarriage, figures, detailSet, conversion, other

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .decals: String(localized: "Decals", bundle: #bundle)
        case .decals3D: String(localized: "3D decals", bundle: #bundle, comment: "Aftermarket type: raised 3D-printed decals, such as rivets or instrument panels.")
        case .masks: String(localized: "Masks", bundle: #bundle)
        case .wheels: String(localized: "Wheels", bundle: #bundle)
        case .tracks: String(localized: "Tracks", bundle: #bundle)
        case .guns: String(localized: "Guns and barrels", bundle: #bundle)
        case .ordnance: String(localized: "Ordnance", bundle: #bundle)
        case .interior: String(localized: "Cockpit and interior", bundle: #bundle)
        case .seats: String(localized: "Seats", bundle: #bundle)
        case .engine: String(localized: "Engine", bundle: #bundle)
        case .exhaust: String(localized: "Exhaust", bundle: #bundle)
        case .airframe: String(localized: "Airframe", bundle: #bundle, comment: "Aftermarket type: parts fitted to the airframe, such as pitot tubes, antennas and probes.")
        case .undercarriage: String(localized: "Undercarriage", bundle: #bundle)
        case .figures: String(localized: "Figures", bundle: #bundle)
        case .detailSet: String(localized: "Detail set", bundle: #bundle)
        case .conversion: String(localized: "Conversion", bundle: #bundle)
        case .other: String(localized: "Other", bundle: #bundle)
        }
    }

    /// Decals of either kind, which have no material.
    public var isDecals: Bool { self == .decals || self == .decals3D }

    /// Before schema 7 (#50), a type could name a material instead. Those
    /// become part Other with that material; everything else is unchanged.
    /// Used by the upgrade and when reading project files from older apps.
    public static func normalised(type: String, material: String?) -> (type: String, material: String?) {
        guard material == nil, let old = AftermarketMaterial(oldType: type) else { return (type, material) }
        return (Self.other.rawValue, old.rawValue)
    }
}

/// What an aftermarket part is made of. Stored as
/// `AftermarketItem.materialRaw`; nil for none, as for decals and masks.
public nonisolated enum AftermarketMaterial: String, CaseIterable, Identifiable, Sendable {
    case resin, photoEtch, printed3D, metal, brass, plastic, rubber, other

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .resin: String(localized: "Resin", bundle: #bundle)
        case .photoEtch: String(localized: "Photo-etch", bundle: #bundle)
        case .printed3D: String(localized: "3D printed", bundle: #bundle)
        case .metal: String(localized: "Metal", bundle: #bundle)
        case .brass: String(localized: "Brass", bundle: #bundle)
        case .plastic: String(localized: "Plastic", bundle: #bundle)
        case .rubber: String(localized: "Rubber or vinyl", bundle: #bundle)
        case .other: String(localized: "Other", bundle: #bundle)
        }
    }

    /// The material an old (schema 6) type named, if it named one.
    public init?(oldType: String) {
        switch oldType {
        case "resin": self = .resin
        case "photoEtch": self = .photoEtch
        case "printed3D": self = .printed3D
        case "metal": self = .metal
        default: return nil
        }
    }
}

/// Where an aftermarket part stood for its project before the catalogue
/// (schema 13, #119). Only read, to convert old parts and older project
/// files: `AftermarketUpgrade`.
public nonisolated enum AftermarketOldStatus: String, CaseIterable, Sendable {
    case considering, ordered, inStash, using, used, notUsing

    /// What it becomes: owned or not, and a kit status.
    public var converted: (isOwned: Bool, status: KitStatus) {
        switch self {
        case .considering, .ordered: (false, .bnib)
        case .inStash, .notUsing: (true, .bnib)
        case .using: (true, .wip)
        case .used: (true, .built)
        }
    }
}

/// Converts parts from before the catalogue (#119): each old status becomes
/// Owned and a kit status, and "Scale or kit" becomes a scale and Fits.
/// Runs each time a library opens, and on records read from older files.
public enum AftermarketUpgrade {
    /// Converts every part that still has an old status, and saves. The
    /// number converted.
    @discardableResult
    public static func run(in context: ModelContext) throws -> Int {
        let old = AftermarketOldStatus.allCases.map(\.rawValue)
        let items = try context.fetch(FetchDescriptor<AftermarketItem>(predicate: #Predicate { old.contains($0.statusRaw) }))
        for item in items { convert(item) }
        if context.hasChanges { try context.save() }
        return items.count
    }

    /// Converts one part if it has an old status. Its dates stay as they
    /// were: nobody edited it.
    public static func convert(_ item: AftermarketItem) {
        guard let old = AftermarketOldStatus(rawValue: item.statusRaw) else { return }
        let converted = convert(status: old, scaleOrKit: item.fits, notes: item.notes, projectName: item.project?.name)
        item.isOwned = converted.isOwned
        item.statusRaw = converted.status.rawValue
        if item.scale == nil { item.scale = converted.scale }
        item.fits = converted.fits
        item.notes = converted.notes
        if converted.leavesProject { item.project = nil }
    }

    public struct Converted: Equatable, Sendable {
        public var isOwned: Bool
        public var status: KitStatus
        public var scale: String?
        public var fits: String?
        public var notes: String?
        /// Not using: the part goes back to the catalogue.
        public var leavesProject: Bool
    }

    /// The new values for a part with an old status, from its "Scale or
    /// kit", notes and project.
    public static func convert(status old: AftermarketOldStatus, scaleOrKit: String?, notes: String?,
                               projectName: String?) -> Converted {
        let (scale, fits) = ScaleText.split(scaleOrKit ?? "")
        var lines = notes?.trimmedOrNil.map { [$0] } ?? []
        switch old {
        case .ordered:
            lines.append(String(localized: "Ordered", bundle: #bundle, comment: "Added to an aftermarket part's notes when it's upgraded from the old Ordered status."))
        case .notUsing:
            if let projectName {
                lines.append(String(localized: "Not used for \(projectName)", bundle: #bundle, comment: "Added to an aftermarket part's notes when it's upgraded from the old Not using status and leaves the project."))
            }
        default:
            break
        }
        return Converted(isOwned: old.converted.isOwned, status: old.converted.status, scale: scale, fits: fits,
                         notes: lines.isEmpty ? nil : lines.joined(separator: "\n"), leavesProject: old == .notUsing)
    }
}

extension AftermarketItem {
    /// Nil if the store holds a type this version doesn't know about.
    public var type: AftermarketType? { AftermarketType(rawValue: typeRaw) }
    /// Nil for none, or a material this version doesn't know about.
    public var material: AftermarketMaterial? { materialRaw.flatMap(AftermarketMaterial.init(rawValue:)) }

    /// Unknown values, e.g. from a newer version, read as BNIB. Reading never
    /// changes the stored value; only setting a status does.
    public var status: KitStatus {
        get { KitStatus(rawValue: statusRaw) ?? .bnib }
        set { statusRaw = newValue.rawValue }
    }

    /// The rating as stars, 1 to 5, or nil. Out-of-range stored values read
    /// as no rating.
    public var stars: Int? {
        get { rating.flatMap { Kit.ratingRange.contains($0) ? $0 : nil } }
        set { rating = newValue.flatMap { Kit.ratingRange.contains($0) ? $0 : nil } }
    }

    /// Unknown types, from a newer app, show as Other.
    public var typeName: String { (type ?? .other).displayName }
    /// Empty for none. An unknown material shows as Other.
    public var materialName: String {
        guard materialRaw != nil else { return "" }
        return (material ?? .other).displayName
    }

    /// e.g. "Galaxy Models · G48-012".
    public var secondaryLine: String {
        [manufacturer, productNumber ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// e.g. "Galaxy Models 50th Anniversary 2015".
    public var displayName: String {
        manufacturer.isEmpty ? productName : "\(manufacturer) \(productName)"
    }

    /// Moves an owned part forward to match its project, as a kit does.
    @discardableResult
    public func follow(_ projectStatus: ProjectStatus, now: Date = .now) -> Bool {
        guard isOwned, let target = KitStatus.following(statusRaw, projectStatus) else { return false }
        status = target
        updatedAt = now
        return true
    }

    // Sort keys for the tables. Optional values sort after filled ones.

    public var scaleSortKey: String { scale ?? "" }
    public var fitsSortKey: String { fits ?? "" }
    public var numberSortKey: String { productNumber ?? "" }
    /// BNIB, Opened, WIP, Built, then parts that aren't owned.
    public var statusSortKey: Int { isOwned ? (KitStatus.allCases.firstIndex(of: status) ?? 0) : KitStatus.allCases.count }
    /// Highest rating first, unrated last.
    public var ratingSortKey: Int { 6 - (stars ?? 0) }
    public var pricePaidSortKey: Decimal { pricePaid ?? .greatestFiniteMagnitude }
    public var salePriceSortKey: Decimal { salePrice ?? .greatestFiniteMagnitude }
    public var forSaleSortKey: Int { isForSale ? 0 : 1 }
    /// Parts in a project first, by project name.
    public var projectSortKey: String { project.map { "0" + $0.name } ?? "1" }

    /// Still to buy for a build: not owned, and in a project that isn't Completed.
    public var isNeeded: Bool {
        guard !isOwned, let project else { return false }
        return project.status != .completed
    }

    /// Fitted or being fitted: owned and WIP or Built. An entry sheet lists these.
    public var isInUse: Bool { isOwned && (status == .wip || status == .built) }
}

extension Project {
    /// By name, then the order they were added.
    public var sortedAftermarketItems: [AftermarketItem] {
        aftermarketItems.sorted { lhs, rhs in
            let result = lhs.productName.localizedStandardCompare(rhs.productName)
            return result == .orderedSame ? lhs.createdAt < rhs.createdAt : result == .orderedAscending
        }
    }
}

/// Editable copy of an aftermarket item's fields. The editor changes this,
/// so nothing touches the store until the user saves.
public struct AftermarketDraft: Equatable {
    public var productName = ""
    public var manufacturer = ""
    public var productNumber = ""
    public var type = AftermarketType.decals
    /// Nil for none, and always for decals.
    public var material: AftermarketMaterial?
    public var scale = ""
    public var fits = ""
    public var isOwned = true
    public var status = KitStatus.bnib
    public var stars: Int?
    public var productURL = ""
    public var pricePaid = ""
    public var isForSale = false
    public var salePrice = ""
    public var notes = ""

    public init() {}

    /// A new part for `project`, fitting its first kit: that kit's scale,
    /// and its brand and name as Fits.
    public init(project: Project) {
        if let kit = project.sortedKits.first {
            scale = kit.scale ?? ""
            fits = [kit.brand, kit.name].filter { !$0.isEmpty }.joined(separator: " ")
        }
    }

    public init(item: AftermarketItem) {
        productName = item.productName
        manufacturer = item.manufacturer
        productNumber = item.productNumber ?? ""
        type = item.type ?? .other
        material = item.materialRaw == nil ? nil : (item.material ?? .other)
        scale = item.scale ?? ""
        fits = item.fits ?? ""
        isOwned = item.isOwned
        status = item.status
        stars = item.stars
        productURL = item.productURL?.absoluteString ?? ""
        pricePaid = item.pricePaid.map(KitPrice.plain) ?? ""
        isForSale = item.isForSale
        salePrice = item.salePrice.map(KitPrice.plain) ?? ""
        notes = item.notes ?? ""
    }

    public var hasValidName: Bool { productName.trimmedOrNil != nil }

    /// The product page, adding "https://" if it was left off. Nil when
    /// the field is empty or isn't a web address.
    public var parsedURL: URL? { WebAddress.parse(productURL) }

    public var hasValidURL: Bool { productURL.trimmedOrNil == nil || parsedURL != nil }
    public var hasValidPricePaid: Bool { pricePaid.trimmedOrNil == nil || KitPrice.parse(pricePaid) != nil }
    public var hasValidSalePrice: Bool { salePrice.trimmedOrNil == nil || KitPrice.parse(salePrice) != nil }

    public var isValid: Bool { hasValidName && hasValidURL && hasValidPricePaid && hasValidSalePrice }
}

/// Which parts the Aftermarket catalogue shows.
public struct AftermarketFilter: Equatable {
    public enum Ownership: String, CaseIterable, Identifiable {
        case all, owned, notOwned, forSale, unallocated, needed
        public var id: String { rawValue }

        public var displayName: String {
            switch self {
            case .all: String(localized: "All Parts", bundle: #bundle)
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
    /// Nil shows every type.
    public var type: AftermarketType?
    /// A `PaintFilterOption.key`; nil shows every scale.
    public var scale: String?
    /// Only owned parts have a status, so choosing one shows owned parts only.
    public var status: KitStatus?
    public var ownership = Ownership.all

    public init(brand: String? = nil, type: AftermarketType? = nil, scale: String? = nil, status: KitStatus? = nil,
                ownership: Ownership = .all) {
        self.brand = brand
        self.type = type
        self.scale = scale
        self.status = status
        self.ownership = ownership
    }

    public var isActive: Bool { brand != nil || type != nil || scale != nil || status != nil || ownership != .all }

    public func includes(_ item: AftermarketItem) -> Bool {
        (brand == nil || PaintIdentity.words(item.manufacturer) == brand)
            && (type == nil || (item.type ?? .other) == type)
            && (scale == nil || PaintIdentity.words(item.scale ?? "") == scale)
            && (status == nil || (item.isOwned && item.status == status))
            && includesOwnership(of: item)
    }

    private func includesOwnership(of item: AftermarketItem) -> Bool {
        switch ownership {
        case .all: true
        case .owned: item.isOwned
        case .notOwned: !item.isOwned
        case .forSale: item.isForSale
        case .unallocated: item.project == nil
        case .needed: item.isNeeded
        }
    }
}

/// Web addresses the user types, such as a product page.
public nonisolated enum WebAddress {
    /// The address, adding "https://" if it was left off. Nil when the text
    /// is empty or isn't an http or https address with a domain.
    public static func parse(_ text: String) -> URL? {
        guard var text = text.trimmedOrNil else { return nil }
        if !text.contains("://") { text = "https://" + text }
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme), let host = url.host(), host.contains(".")
        else { return nil }
        return url
    }
}

extension AftermarketType {
    /// The name in CSV files, which is English whatever the Mac's language.
    public nonisolated var englishName: String {
        switch self {
        case .decals: "Decals"
        case .decals3D: "3D decals"
        case .masks: "Masks"
        case .wheels: "Wheels"
        case .tracks: "Tracks"
        case .guns: "Guns and barrels"
        case .ordnance: "Ordnance"
        case .interior: "Cockpit and interior"
        case .seats: "Seats"
        case .engine: "Engine"
        case .exhaust: "Exhaust"
        case .airframe: "Airframe"
        case .undercarriage: "Undercarriage"
        case .figures: "Figures"
        case .detailSet: "Detail set"
        case .conversion: "Conversion"
        case .other: "Other"
        }
    }

    /// From a CSV file: the English name or the stored value, in any case.
    public nonisolated init?(csvText text: String) {
        let key = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard let match = Self.allCases.first(where: { $0.englishName.lowercased() == key || $0.rawValue.lowercased() == key })
        else { return nil }
        self = match
    }

    /// A guess from a product's title, for Scalemates rows (#119): "Seat
    /// belts" is Seats, "Pitot tube" Airframe. Nil when nothing fits.
    public nonisolated static func guess(fromTitle title: String) -> AftermarketType? {
        let text = " " + title.lowercased() + " "
        let rules: [(AftermarketType, [String])] = [
            (.decals3D, ["3d decal"]),
            (.decals, ["decal", "marking", "stencil"]),
            (.masks, ["mask"]),
            (.seats, ["seat"]),
            (.undercarriage, ["undercarriage", "landing gear", "gear bay", "wheel well"]),
            (.wheels, ["wheel", "tyre", "tire"]),
            (.exhaust, ["exhaust", "nozzle"]),
            (.airframe, ["pitot", "antenna", "probe", "fin cap", "aerial"]),
            (.engine, ["engine"]),
            (.guns, ["gun", "barrel", "cannon"]),
            (.ordnance, ["bomb", "missile", "rocket", "ordnance", "pylon"]),
            (.tracks, ["track"]),
            (.figures, ["figure", "pilot", "crew"]),
            (.interior, ["cockpit", "interior", "instrument panel"]),
            (.conversion, ["conversion"]),
        ]
        return rules.first { _, words in words.contains { text.contains($0) } }?.0
    }
}

extension AftermarketMaterial {
    /// The name in CSV files, which is English whatever the Mac's language.
    public nonisolated var englishName: String {
        switch self {
        case .resin: "Resin"
        case .photoEtch: "Photo-etch"
        case .printed3D: "3D printed"
        case .metal: "Metal"
        case .brass: "Brass"
        case .plastic: "Plastic"
        case .rubber: "Rubber or vinyl"
        case .other: "Other"
        }
    }

    /// From a CSV file: the English name or the stored value, in any case.
    public nonisolated init?(csvText text: String) {
        let key = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard let match = Self.allCases.first(where: { $0.englishName.lowercased() == key || $0.rawValue.lowercased() == key })
        else { return nil }
        self = match
    }

    /// A guess from a product's title, for Scalemates rows (#119).
    public nonisolated static func guess(fromTitle title: String) -> AftermarketMaterial? {
        let text = " " + title.lowercased().replacingOccurrences(of: "-", with: " ") + " "
        let words = Set(title.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
        if text.contains("resin") { return .resin }
        if text.contains("photo etch") || text.contains("photoetch") || words.contains("PE") { return .photoEtch }
        if text.contains("3d print") || text.contains(" 3d ") { return .printed3D }
        if text.contains("brass") { return .brass }
        if text.contains("metal") { return .metal }
        return nil
    }
}

/// What a Scalemates stash export's Type column says about a row (#119).
public nonisolated enum ScalematesRowKind: Equatable {
    case kit
    /// An aftermarket part, with its type if the file's Type settles it.
    case part(AftermarketType?)
    /// Books, tools, paints and so on.
    case other

    /// Scalemates' type for model kits.
    public static let kitType = "Static model kits"

    /// "Static model kits" is a kit; "Markings (Decals)" decals; detail and
    /// conversion sets, masks and the like are parts, typed from their
    /// title. A blank type is a kit, as in older files.
    public init(type: String?) {
        guard let text = type?.trimmingCharacters(in: .whitespaces).lowercased(), !text.isEmpty else {
            self = .kit
            return
        }
        if text == Self.kitType.lowercased() {
            self = .kit
        } else if text.contains("decal") || text.contains("marking") {
            self = .part(.decals)
        } else if text.contains("mask") {
            self = .part(.masks)
        } else if ["detail", "conversion", "aftermarket", "update set", "accessor"].contains(where: text.contains) {
            self = .part(nil)
        } else {
            self = .other
        }
    }
}
