import BenchBookCore
import BenchBookModel
import Foundation

// What each import tells the user, kept apart from the screens that show it.

/// At most ten problems, then how many more.
private func problemLines(_ problems: [String]) -> [String] {
    var lines = Array(problems.prefix(10))
    if problems.count > 10 {
        lines.append(String(localized: "…and \(problems.count - 10) more problems."))
    }
    return lines
}

extension KitCSVImporter.Summary {
    /// e.g. "Added 3 Kits and Updated 1".
    public var title: String {
        let addedKits = String(AttributedString(localized: "^[\(added) Kit](inflect: true)").inflected().characters)
        switch (added, updated) {
        case (0, 0): return String(localized: "No Kits Added")
        case (_, 0): return String(localized: "Added \(addedKits)")
        case (0, let updated): return String(AttributedString(localized: "Updated ^[\(updated) Kit](inflect: true)").inflected().characters)
        default: return String(localized: "Added \(addedKits) and Updated \(updated)")
        }
    }

    /// The rest: kits already there, rows skipped, problems.
    public var message: String {
        var lines: [String] = []
        if unchanged > 0 {
            lines.append(String(localized: "Already in your catalogue: \(unchanged)."))
        }
        if skippedCount > 0 {
            let types = skipped.map { "\($0.type) \($0.count)" }.formatted(.list(type: .and, width: .narrow))
            lines.append(String(AttributedString(localized: "Skipped ^[\(skippedCount) row](inflect: true) for things other than kits: \(types).").inflected().characters))
        }
        lines += problemLines(problems)
        return lines.joined(separator: "\n")
    }
}

extension PaintCSVImporter.Summary {
    public var message: String {
        var lines = [
            String(inflecting: "^[\(added) new paint](inflect: true) added."),
            String(inflecting: "^[\(updated) paint](inflect: true) in your catalogue updated."),
        ]
        if unchanged > 0 {
            lines.append(String(inflecting: "^[\(unchanged) paint](inflect: true) already up to date."))
        }
        if repeated > 0 {
            lines.append(String(inflecting: "^[\(repeated) row](inflect: true) repeated a paint earlier in the file and skipped."))
        }
        lines += problemLines(problems)
        return lines.joined(separator: "\n")
    }
}

extension ScalematesPaintImporter.Summary {
    /// e.g. "12 Paints Marked Owned, 3 Added".
    public var title: String {
        let owned = String(AttributedString(localized: "^[\(markedOwned + added) Paint](inflect: true) Marked Owned").inflected().characters)
        return added > 0 ? String(localized: "\(owned), \(added) Added") : owned
    }

    public var message: String {
        var lines = [
            String(inflecting: "^[\(markedOwned) paint](inflect: true) marked owned."),
            String(inflecting: "^[\(added) new paint](inflect: true) added, marked owned."),
        ]
        if alreadyOwned > 0 {
            lines.append(String(inflecting: "^[\(alreadyOwned) paint](inflect: true) already owned."))
        }
        if sameRows > 0 {
            lines.append(String(inflecting: "^[\(sameRows) row](inflect: true) repeated a paint earlier in the file."))
        }
        if !unknownCompanies.isEmpty {
            let names = unknownCompanies.formatted(.list(type: .and))
            lines.append(String(localized: "BenchBook doesn't know how to split \(names) into brand and range, so the whole name is the brand."))
        }
        lines += problemLines(problems)
        return lines.joined(separator: "\n")
    }
}

extension Collection<Kit> {
    /// The warning before deleting these kits, naming the projects using them.
    public var deletionMessage: String {
        let removes = count == 1
            ? String(localized: "This removes the kit and its picture from BenchBook. This can't be undone.")
            : String(localized: "This removes the kits and their pictures from BenchBook. This can't be undone.")
        var names: [String] = []
        for name in compactMap(\.project?.name) where !names.contains(name) { names.append(name) }
        guard !names.isEmpty else { return removes }
        let used = names.count == 1
            ? String(localized: "It's used by the project “\(names[0])”.")
            : String(localized: "They're used by the projects \(names.map { "“\($0)”" }.formatted(.list(type: .and))).")
        return used + " " + removes
    }
}
