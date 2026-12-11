import BenchBookCore
import BenchBookModel
import Foundation

// What each import tells the user, kept apart from the screens that show it.

/// At most ten problems, then how many more.
private func problemLines(_ problems: [String]) -> [String] {
    var lines = Array(problems.prefix(10))
    if problems.count > 10 {
        lines.append(String(localized: "…and \(problems.count - 10) more problems.", bundle: #bundle))
    }
    return lines
}

extension KitCSVImporter.Summary {
    /// e.g. "Added 3 Kits and Updated 1".
    public var title: String {
        switch (added, updated) {
        case (0, 0): return String(localized: "No Kits Added", bundle: #bundle)
        case (_, 0): return String(localized: "Added \(added) Kits", bundle: #bundle)
        case (0, let updated): return String(localized: "Updated \(updated) Kits", bundle: #bundle)
        default: return String(localized: "Added \(added) Kits and Updated \(updated)", bundle: #bundle)
        }
    }

    /// The rest: kits already there, rows skipped, problems.
    public var message: String {
        var lines: [String] = []
        if unchanged > 0 {
            lines.append(String(localized: "Already in your catalogue: \(unchanged).", bundle: #bundle))
        }
        if skippedCount > 0 {
            let types = skipped.map { "\($0.type) \($0.count)" }.formatted(.list(type: .and, width: .narrow))
            lines.append(String(localized: "Skipped \(skippedCount) rows for things other than kits: \(types).", bundle: #bundle))
        }
        lines += problemLines(problems)
        return lines.joined(separator: "\n")
    }
}

extension PaintCSVImporter.Summary {
    public var message: String {
        var lines = [
            String(localized: "\(added) new paints added.", bundle: #bundle),
            String(localized: "\(updated) paints in your catalogue updated.", bundle: #bundle),
        ]
        if unchanged > 0 {
            lines.append(String(localized: "\(unchanged) paints already up to date.", bundle: #bundle))
        }
        if repeated > 0 {
            lines.append(String(localized: "\(repeated) rows repeated a paint earlier in the file and skipped.", bundle: #bundle))
        }
        lines += problemLines(problems)
        return lines.joined(separator: "\n")
    }
}

extension ScalematesPaintImporter.Summary {
    /// e.g. "12 Paints Marked Owned, 3 Added".
    public var title: String {
        added > 0
            ? String(localized: "\(markedOwned + added) Paints Marked Owned, \(added) Added", bundle: #bundle)
            : String(localized: "\(markedOwned) Paints Marked Owned", bundle: #bundle)
    }

    public var message: String {
        var lines = [
            String(localized: "\(markedOwned) paints marked owned.", bundle: #bundle),
            String(localized: "\(added) new paints added, marked owned.", bundle: #bundle),
        ]
        if alreadyOwned > 0 {
            lines.append(String(localized: "\(alreadyOwned) paints already owned.", bundle: #bundle))
        }
        if sameRows > 0 {
            lines.append(String(localized: "\(sameRows) rows repeated a paint earlier in the file.", bundle: #bundle))
        }
        if !unknownCompanies.isEmpty {
            let names = unknownCompanies.formatted(.list(type: .and))
            lines.append(String(localized: "BenchBook doesn't know how to split \(names) into brand and range, so the whole name is the brand.", bundle: #bundle))
        }
        lines += problemLines(problems)
        return lines.joined(separator: "\n")
    }
}

extension Collection<Kit> {
    /// The warning before deleting these kits, naming the projects using them.
    public var deletionMessage: String {
        let removes = count == 1
            ? String(localized: "This removes the kit and its picture from BenchBook. This can't be undone.", bundle: #bundle)
            : String(localized: "This removes the kits and their pictures from BenchBook. This can't be undone.", bundle: #bundle)
        var names: [String] = []
        for name in compactMap(\.project?.name) where !names.contains(name) { names.append(name) }
        guard !names.isEmpty else { return removes }
        let used = names.count == 1
            ? String(localized: "It's used by the project “\(names[0])”.", bundle: #bundle)
            : String(localized: "They're used by the projects \(names.map { "“\($0)”" }.formatted(.list(type: .and))).", bundle: #bundle)
        return used + " " + removes
    }
}
