import BenchBookModel
import Foundation

/// The kits and aftermarket parts the shopping list shows: those not owned
/// that a project still needs, by project, then brand and name (#119).
public enum ShoppingNeeds {
    public static func kits(_ notOwned: [Kit]) -> [Kit] {
        notOwned.filter(\.isNeeded).sorted { lhs, rhs in
            inOrder([(lhs.project?.name ?? "", rhs.project?.name ?? ""), (lhs.brand, rhs.brand), (lhs.name, rhs.name)],
                    tie: lhs.createdAt < rhs.createdAt)
        }
    }

    public static func parts(_ notOwned: [AftermarketItem]) -> [AftermarketItem] {
        notOwned.filter(\.isNeeded).sorted { lhs, rhs in
            inOrder([(lhs.project?.name ?? "", rhs.project?.name ?? ""), (lhs.manufacturer, rhs.manufacturer),
                     (lhs.productName, rhs.productName)],
                    tie: lhs.createdAt < rhs.createdAt)
        }
    }

    private static func inOrder(_ pairs: [(String, String)], tie: Bool) -> Bool {
        for (a, b) in pairs {
            let result = a.localizedStandardCompare(b)
            if result != .orderedSame { return result == .orderedAscending }
        }
        return tie
    }
}

extension ShoppingNeeds {
    /// e.g. "2 kits · 3 aftermarket parts · 9 paints for 3 projects".
    public static func summary(kits: Int, parts: Int = 0, paints: PaintShoppingList) -> String {
        var summaries: [String] = []
        if kits > 0 { summaries.append(String(localized: "\(kits) kits", bundle: #bundle)) }
        if parts > 0 { summaries.append(String(localized: "\(parts) aftermarket parts", bundle: #bundle)) }
        if !paints.isEmpty { summaries.append(paints.summary) }
        return summaries.joined(separator: " · ")
    }

    /// The list as text, needed kits and parts first (`PaintShoppingList.text`).
    public static func text(kits: [Kit], parts: [AftermarketItem] = [], paints: PaintShoppingList,
                            on date: Date = .now) -> String {
        paints.text(on: date, kits: kits.map { kit in
            PaintShoppingList.KitLine(
                title: ["\(kit.brand) \(kit.name)", kit.scale ?? "", kit.number ?? ""]
                    .filter { !$0.isEmpty }.joined(separator: " · "),
                project: kit.project?.name ?? ""
            )
        }, parts: parts.map { part in
            PaintShoppingList.KitLine(
                title: [part.displayName, part.scale ?? "", part.productNumber ?? ""]
                    .filter { !$0.isEmpty }.joined(separator: " · "),
                project: part.project?.name ?? ""
            )
        })
    }
}
