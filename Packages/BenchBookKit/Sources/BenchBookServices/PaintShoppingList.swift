import BenchBookCore
import BenchBookModel
import Foundation

/// Paints to buy: not owned, and needed by a project that isn't Completed,
/// chosen for a colour or in the recipe of a chosen mix. Grouped by brand, and saved as a plain-text checklist. Colours with no
/// paint chosen yet are listed after them.
public nonisolated struct PaintShoppingList: Equatable, Sendable {
    public struct Use: Equatable, Sendable {
        public let project: String
        public let usedFor: String?

        public init(project: String, usedFor: String?) {
            self.project = project
            self.usedFor = usedFor
        }
    }

    public struct Item: Identifiable, Equatable, Sendable {
        /// The paint's id.
        public let id: UUID
        public let brand: String
        public let range: String
        public let code: String
        public let name: String
        public let standard: String
        public let swatchHex: String?
        public let uses: [Use]

        public init(id: UUID, brand: String, range: String, code: String, name: String, standard: String, swatchHex: String?, uses: [Use]) {
            self.id = id
            self.brand = brand
            self.range = range
            self.code = code
            self.name = name
            self.standard = standard
            self.swatchHex = swatchHex
            self.uses = uses
        }

        /// e.g. "XF-54 Dark Sea Grey".
        public var title: String { [code, name].filter { !$0.isEmpty }.joined(separator: " ") }

        /// e.g. "Acrylic XF · BS 640".
        public var detail: String { [range, standard].filter { !$0.isEmpty }.joined(separator: " · ") }

        /// e.g. "F-16C (upper surfaces), Spitfire".
        public var usesLine: String {
            uses.map { use in use.usedFor.map { "\(use.project) (\($0))" } ?? use.project }
                .joined(separator: ", ")
        }
    }

    /// A colour a project needs with no paint chosen yet.
    public struct Colour: Identifiable, Equatable, Sendable {
        /// The project paint row's id.
        public let id: UUID
        public let standard: String
        public let use: Use

        public init(id: UUID, standard: String, use: Use) {
            self.id = id
            self.standard = standard
            self.use = use
        }

        /// e.g. "F-16C (upper surfaces)".
        public var useLine: String { use.usedFor.map { "\(use.project) (\($0))" } ?? use.project }
    }

    public struct BrandGroup: Identifiable, Equatable, Sendable {
        /// The brand folded with `PaintIdentity.words`.
        public let id: String
        public let name: String
        public let items: [Item]

        public init(id: String, name: String, items: [Item]) {
            self.id = id
            self.name = name
            self.items = items
        }
    }

    /// Brands by name; each brand's paints by code.
    public let groups: [BrandGroup]
    /// By standard, then project.
    public let unchosen: [Colour]

    public init(items: [Item], unchosen: [Colour] = []) {
        self.unchosen = unchosen.sorted {
            let standard = $0.standard.localizedStandardCompare($1.standard)
            if standard != .orderedSame { return standard == .orderedAscending }
            return $0.use.project.localizedStandardCompare($1.use.project) == .orderedAscending
        }
        let names = Dictionary(
            PaintFilterOption.options(for: items.map(\.brand)).map { ($0.key, $0.name) },
            uniquingKeysWith: { first, _ in first }
        )
        groups = Dictionary(grouping: items) { PaintIdentity.words($0.brand) }
            .map { key, items in
                BrandGroup(
                    id: key, name: names[key] ?? key,
                    items: items.sorted { $0.code.localizedStandardCompare($1.code) == .orderedAscending }
                )
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Built from the projects' paint lists, so it only looks at paints
    /// that some project uses, however big the catalogue is.
    @MainActor
    public init(selections: [ProjectPaint]) {
        var seen = Set<UUID>()
        let paints = selections.compactMap(\.selectedPaint).flatMap(\.shoppingPaints)
            .filter { seen.insert($0.id).inserted }
        let unchosen = selections.compactMap { selection -> Colour? in
            guard selection.selectedPaint == nil, let standard = selection.standardText.trimmedOrNil,
                  let project = selection.project, project.status != .completed else { return nil }
            return Colour(id: selection.id, standard: standard,
                          use: Use(project: project.name, usedFor: selection.usedFor?.trimmedOrNil))
        }
        let items = paints.filter(\.isToBuy).map { paint in
            let uses = paint.unfinishedUses
                .compactMap { use in
                    use.selection.project.map {
                        Use(project: $0.name, usedFor: Self.usedFor(use.selection.usedFor, mix: use.mix))
                    }
                }
                .sorted { $0.project.localizedStandardCompare($1.project) == .orderedAscending }
            return Item(id: paint.id, brand: paint.brand, range: paint.range, code: paint.code, name: paint.name,
                        standard: paint.standardText, swatchHex: paint.swatchHex, uses: uses)
        }
        self.init(items: items, unchosen: unchosen)
    }

    /// "upper surfaces", or for a mix's paint "upper surfaces, for Faded
    /// Sky Grey" or "for Faded Sky Grey".
    @MainActor
    public static func usedFor(_ usedFor: String?, mix: Paint?) -> String? {
        let usedFor = usedFor?.trimmedOrNil
        guard let mix else { return usedFor }
        let name = mix.name.trimmedOrNil ?? mix.displayName
        guard let usedFor else {
            return String(localized: "for \(name)", bundle: #bundle, comment: "What a paint is for in a shopping list: mixing the named paint. Lower case, as it follows the paint.")
        }
        return String(localized: "\(usedFor), for \(name)", bundle: #bundle, comment: "What a paint is for in a shopping list: where it's used, as the user typed it, then the mix it goes into.")
    }

    public var items: [Item] { groups.flatMap(\.items) }
    public var isEmpty: Bool { groups.isEmpty && unchosen.isEmpty }
    public var projectCount: Int { Set(items.flatMap { $0.uses.map(\.project) }).count }

    /// e.g. "9 paints for 3 projects · 2 colours without paint".
    public var summary: String {
        var parts: [String] = []
        if !items.isEmpty {
            parts.append(String(localized: "\(items.count) paints for \(projectCount) projects", bundle: #bundle))
        }
        if !unchosen.isEmpty {
            parts.append(String(localized: "\(unchosen.count) colours without paint", bundle: #bundle))
        }
        return parts.joined(separator: " · ")
    }

    /// The heading for colours with no paint chosen.
    public static var unchosenHeading: String { String(localized: "No Paint Chosen", bundle: #bundle) }

    /// e.g. "Paint Shopping List 2026-11-09" (the Save dialog adds .txt).
    public static func filename(on date: Date = .now) -> String {
        String(localized: "Paint Shopping List \(date.formatted(.iso8601.year().month().day()))", bundle: #bundle)
    }

    /// A kit on the shopping list, as text.
    public struct KitLine: Equatable, Sendable {
        /// e.g. "Italeri Super Cobra · 1:72 · 1234".
        public var title: String
        public var project: String

        public init(title: String, project: String) {
            self.title = title
            self.project = project
        }
    }

    /// A checklist with needed kits first, then paints grouped by brand, e.g.
    ///
    ///     Kits
    ///     ☐ Italeri Super Cobra · 1:72 · 1234
    ///         Cobra
    ///
    ///     Tamiya
    ///     ☐ XF-54 Dark Sea Grey · Acrylic XF · BS 640
    ///         F-16C (upper surfaces), Spitfire
    public func text(on date: Date = .now, kits: [KitLine] = [], parts: [KitLine] = []) -> String {
        var summaries: [String] = []
        if !kits.isEmpty {
            summaries.append(String(localized: "\(kits.count) kits", bundle: #bundle))
        }
        if !parts.isEmpty {
            summaries.append(String(localized: "\(parts.count) aftermarket parts", bundle: #bundle))
        }
        if !isEmpty { summaries.append(summary) }
        var lines = [
            kits.isEmpty && parts.isEmpty
                ? String(localized: "Paint Shopping List", bundle: #bundle) : String(localized: "Shopping List", bundle: #bundle),
            "\(date.formatted(date: .long, time: .omitted)) · \(summaries.joined(separator: " · "))",
        ]
        if !kits.isEmpty {
            lines.append("")
            lines.append(String(localized: "Kits", bundle: #bundle))
            for kit in kits {
                lines.append("☐ \(kit.title)")
                lines.append("    \(kit.project)")
            }
        }
        if !parts.isEmpty {
            lines.append("")
            lines.append(String(localized: "Aftermarket", bundle: #bundle))
            for part in parts {
                lines.append("☐ \(part.title)")
                lines.append("    \(part.project)")
            }
        }
        for group in groups {
            lines.append("")
            lines.append(group.name)
            for item in group.items {
                lines.append("☐ " + [item.title, item.detail].filter { !$0.isEmpty }.joined(separator: " · "))
                if !item.uses.isEmpty {
                    lines.append("    \(item.usesLine)")
                }
            }
        }
        if !unchosen.isEmpty {
            lines.append("")
            lines.append(Self.unchosenHeading)
            for colour in unchosen {
                lines.append("☐ \(colour.standard)")
                lines.append("    \(colour.useLine)")
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
