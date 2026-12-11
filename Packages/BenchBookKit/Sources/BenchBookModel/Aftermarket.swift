import BenchBookCore
import Foundation

/// What an aftermarket part is. Stored as `AftermarketItem.typeRaw`; what
/// it's made of is `AftermarketMaterial`.
public nonisolated enum AftermarketType: String, CaseIterable, Identifiable, Sendable {
    case decals, masks, wheels, tracks, guns, ordnance, interior, seats, engine, exhaust,
         undercarriage, figures, detailSet, conversion, other

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .decals: String(localized: "Decals", bundle: #bundle)
        case .masks: String(localized: "Masks", bundle: #bundle)
        case .wheels: String(localized: "Wheels", bundle: #bundle)
        case .tracks: String(localized: "Tracks", bundle: #bundle)
        case .guns: String(localized: "Guns and barrels", bundle: #bundle)
        case .ordnance: String(localized: "Ordnance", bundle: #bundle)
        case .interior: String(localized: "Cockpit and interior", bundle: #bundle)
        case .seats: String(localized: "Seats", bundle: #bundle)
        case .engine: String(localized: "Engine", bundle: #bundle)
        case .exhaust: String(localized: "Exhaust", bundle: #bundle)
        case .undercarriage: String(localized: "Undercarriage", bundle: #bundle)
        case .figures: String(localized: "Figures", bundle: #bundle)
        case .detailSet: String(localized: "Detail set", bundle: #bundle)
        case .conversion: String(localized: "Conversion", bundle: #bundle)
        case .other: String(localized: "Other", bundle: #bundle)
        }
    }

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

/// Where an aftermarket item stands for this build. Stored as
/// `AftermarketItem.statusRaw`, in the order a part usually moves through.
public nonisolated enum AftermarketStatus: String, CaseIterable, Identifiable, Sendable {
    case considering, ordered, inStash, using, used, notUsing

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .considering: String(localized: "Considering", bundle: #bundle)
        case .ordered: String(localized: "Ordered", bundle: #bundle)
        case .inStash: String(localized: "In stash", bundle: #bundle)
        case .using: String(localized: "Using", bundle: #bundle)
        case .used: String(localized: "Used", bundle: #bundle)
        case .notUsing: String(localized: "Not using", bundle: #bundle)
        }
    }

    public var systemImage: String {
        switch self {
        case .considering: "lightbulb"
        case .ordered: "shippingbox"
        case .inStash: "archivebox"
        case .using: "hammer"
        case .used: "checkmark.circle"
        case .notUsing: "xmark.circle"
        }
    }

    /// For sorting: earlier in a build's life first.
    public var rank: Int { Self.allCases.firstIndex(of: self) ?? 0 }
}

extension AftermarketItem {
    /// Nil if the store holds a type this version doesn't know about.
    public var type: AftermarketType? { AftermarketType(rawValue: typeRaw) }
    /// Nil for none, or a material this version doesn't know about.
    public var material: AftermarketMaterial? { materialRaw.flatMap(AftermarketMaterial.init(rawValue:)) }
    public var status: AftermarketStatus? { AftermarketStatus(rawValue: statusRaw) }

    /// Unknown types, from a newer app, show as Other.
    public var typeName: String { (type ?? .other).displayName }
    /// Empty for none. An unknown material shows as Other.
    public var materialName: String {
        guard materialRaw != nil else { return "" }
        return (material ?? .other).displayName
    }
    public var statusName: String { status?.displayName ?? statusRaw }
    /// Unknown statuses sort last.
    public var statusRank: Int { status?.rank ?? AftermarketStatus.allCases.count }

    /// e.g. "Galaxy Models · G48-012".
    public var secondaryLine: String {
        [manufacturer, productNumber ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// e.g. "Galaxy Models 50th Anniversary 2015".
    public var displayName: String {
        manufacturer.isEmpty ? productName : "\(manufacturer) \(productName)"
    }
}

extension Project {
    /// By status (considering first), then name.
    public var sortedAftermarketItems: [AftermarketItem] {
        aftermarketItems.sorted { lhs, rhs in
            lhs.statusRank != rhs.statusRank
                ? lhs.statusRank < rhs.statusRank
                : lhs.productName.localizedStandardCompare(rhs.productName) == .orderedAscending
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
    /// Nil for none.
    public var material: AftermarketMaterial?
    public var status = AftermarketStatus.considering
    public var scaleCompatibility = ""
    public var productURL = ""
    public var notes = ""

    public init() {}

    /// A new item for `project`, starting with the scale of its first kit.
    public init(project: Project) {
        scaleCompatibility = project.sortedKits.lazy.compactMap(\.scale).first ?? ""
    }

    public init(item: AftermarketItem) {
        productName = item.productName
        manufacturer = item.manufacturer
        productNumber = item.productNumber ?? ""
        type = item.type ?? .other
        material = item.materialRaw == nil ? nil : (item.material ?? .other)
        status = item.status ?? .considering
        scaleCompatibility = item.scaleCompatibility ?? ""
        productURL = item.productURL?.absoluteString ?? ""
        notes = item.notes ?? ""
    }

    public var hasValidName: Bool { productName.trimmedOrNil != nil }

    /// The product page, adding "https://" if it was left off. Nil when
    /// the field is empty or isn't a web address.
    public var parsedURL: URL? { WebAddress.parse(productURL) }

    public var hasValidURL: Bool { productURL.trimmedOrNil == nil || parsedURL != nil }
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
