import BenchBookCore
import BenchBookModel
import Foundation

/// Paints to buy: not owned, and needed by a project that isn't Completed,
/// chosen for a colour or in the recipe of a chosen mix. Grouped by brand, and saved as a plain-text checklist. Colours with no
/// paint chosen yet are listed after them.
nonisolated struct PaintShoppingList: Equatable {
    struct Use: Equatable {
        let project: String
        let usedFor: String?
    }

    struct Item: Identifiable, Equatable {
        /// The paint's id.
        let id: UUID
        let brand: String
        let range: String
        let code: String
        let name: String
        let standard: String
        let swatchHex: String?
        let uses: [Use]

        /// e.g. "XF-54 Dark Sea Grey".
        var title: String { [code, name].filter { !$0.isEmpty }.joined(separator: " ") }

        /// e.g. "Acrylic XF · BS 640".
        var detail: String { [range, standard].filter { !$0.isEmpty }.joined(separator: " · ") }

        /// e.g. "F-16C (upper surfaces), Spitfire".
        var usesLine: String {
            uses.map { use in use.usedFor.map { "\(use.project) (\($0))" } ?? use.project }
                .joined(separator: ", ")
        }
    }

    /// A colour a project needs with no paint chosen yet.
    struct Colour: Identifiable, Equatable {
        /// The project paint row's id.
        let id: UUID
        let standard: String
        let use: Use

        /// e.g. "F-16C (upper surfaces)".
        var useLine: String { use.usedFor.map { "\(use.project) (\($0))" } ?? use.project }
    }

    struct BrandGroup: Identifiable, Equatable {
        /// The brand folded with `PaintIdentity.words`.
        let id: String
        let name: String
        let items: [Item]
    }

    /// Brands by name; each brand's paints by code.
    let groups: [BrandGroup]
    /// By standard, then project.
    let unchosen: [Colour]

    init(items: [Item], unchosen: [Colour] = []) {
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
    init(selections: [ProjectPaint]) {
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
    static func usedFor(_ usedFor: String?, mix: Paint?) -> String? {
        let usedFor = usedFor?.trimmedOrNil
        guard let mix else { return usedFor }
        let name = mix.name.trimmedOrNil ?? mix.displayName
        let forMix = String(localized: "for \(name)")
        return [usedFor, forMix].compactMap { $0 }.joined(separator: ", ")
    }

    var items: [Item] { groups.flatMap(\.items) }
    var isEmpty: Bool { groups.isEmpty && unchosen.isEmpty }
    var projectCount: Int { Set(items.flatMap { $0.uses.map(\.project) }).count }

    /// e.g. "9 paints for 3 projects · 2 colours without paint".
    var summary: String {
        var parts: [String] = []
        if !items.isEmpty {
            parts.append(String(AttributedString(
                localized: "^[\(items.count) paint](inflect: true) for ^[\(projectCount) project](inflect: true)"
            ).inflected().characters))
        }
        if !unchosen.isEmpty {
            parts.append(String(AttributedString(
                localized: "^[\(unchosen.count) colour](inflect: true) without paint"
            ).inflected().characters))
        }
        return parts.joined(separator: " · ")
    }

    /// The heading for colours with no paint chosen.
    static var unchosenHeading: String { String(localized: "No Paint Chosen") }

    /// e.g. "Paint Shopping List 2026-11-09" (the Save dialog adds .txt).
    static func filename(on date: Date = .now) -> String {
        String(localized: "Paint Shopping List \(date.formatted(.iso8601.year().month().day()))")
    }

    /// A kit on the shopping list, as text.
    struct KitLine: Equatable {
        /// e.g. "Italeri Super Cobra · 1:72 · 1234".
        var title: String
        var project: String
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
    func text(on date: Date = .now, kits: [KitLine] = []) -> String {
        var summaries: [String] = []
        if !kits.isEmpty {
            summaries.append(String(AttributedString(localized: "^[\(kits.count) kit](inflect: true)").inflected().characters))
        }
        if !isEmpty { summaries.append(summary) }
        var lines = [
            kits.isEmpty ? String(localized: "Paint Shopping List") : String(localized: "Shopping List"),
            "\(date.formatted(date: .long, time: .omitted)) · \(summaries.joined(separator: " · "))",
        ]
        if !kits.isEmpty {
            lines.append("")
            lines.append(String(localized: "Kits"))
            for kit in kits {
                lines.append("☐ \(kit.title)")
                lines.append("    \(kit.project)")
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
