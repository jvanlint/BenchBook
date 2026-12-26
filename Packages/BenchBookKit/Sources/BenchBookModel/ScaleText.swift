import Foundation

/// How a typed scale is stored (#117): "1:n". A bare number is the second
/// half of the ratio, so typing 72 means 1:72, and "1/72" or "1 : 72" are
/// tidied to the same. Anything else, such as "HO" or "1:72 & 1:48", is
/// kept as typed, trimmed.
public nonisolated enum ScaleText {
    /// "72", "1/72" and "1 : 72" become "1:72"; other text is trimmed.
    public static func normalized(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return ratio(trimmed) ?? trimmed
    }

    /// For text that may go on after the scale, such as an aftermarket
    /// item's "Scale or kit": a scale at the start, before a comma, is tidied
    /// and the rest kept. "48, Tamiya F-16C" becomes "1:48, Tamiya F-16C".
    public static func normalizedLeading(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let comma = trimmed.firstIndex(of: ",") else { return normalized(trimmed) }
        guard let scale = ratio(trimmed[..<comma].trimmingCharacters(in: .whitespaces)) else { return trimmed }
        return scale + trimmed[comma...]
    }

    /// "1:n" for a bare whole number n, or "1/n", "1:n" with any spaces; nil
    /// for anything else. Zero and leading zeros aren't scales.
    private static func ratio(_ text: String) -> String? {
        let denominator: Substring
        if text.allSatisfy(\.isASCIINumber) {
            denominator = Substring(text)
        } else {
            let parts = text.split(whereSeparator: { $0 == ":" || $0 == "/" }).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2, parts[0] == "1", text.filter({ $0 == ":" || $0 == "/" }).count == 1 else { return nil }
            denominator = Substring(parts[1])
        }
        guard !denominator.isEmpty, denominator.count <= 4, denominator.allSatisfy(\.isASCIINumber),
              denominator.first != "0"
        else { return nil }
        return "1:\(denominator)"
    }
}

private extension Character {
    nonisolated var isASCIINumber: Bool { isASCII && isNumber }
}
