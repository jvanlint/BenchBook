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

    /// Splits an old "Scale or kit" (#119) into a scale and the rest:
    /// "1:48, Tamiya F-16C" or "1/48 Tamiya F-16C" give "1:48" and "Tamiya
    /// F-16C"; "48" gives "1:48" alone. Text that doesn't start with a scale
    /// is all rest. A bare number only counts before a comma or alone, so
    /// "2 sets" stays as it is.
    public static func split(_ text: String) -> (scale: String?, rest: String?) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return (nil, nil) }
        if let whole = ratio(trimmed) { return (whole, nil) }
        func rest(_ text: Substring) -> String? {
            let kept = text.trimmingCharacters(in: CharacterSet(charactersIn: ",;-–— ").union(.whitespaces))
            return kept.isEmpty ? nil : kept
        }
        if let comma = trimmed.firstIndex(of: ","),
           let scale = ratio(trimmed[..<comma].trimmingCharacters(in: .whitespaces)) {
            return (scale, rest(trimmed[trimmed.index(after: comma)...]))
        }
        if let space = trimmed.firstIndex(where: \.isWhitespace) {
            let first = trimmed[..<space]
            if first.contains(where: { $0 == ":" || $0 == "/" }), let scale = ratio(String(first)) {
                return (scale, rest(trimmed[space...]))
            }
        }
        return (nil, trimmed)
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
