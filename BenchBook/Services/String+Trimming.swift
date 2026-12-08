import Foundation

extension String {
    /// Without leading or trailing spaces and line breaks.
    nonisolated var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Trimmed, or nil when nothing is left.
    nonisolated var trimmedOrNil: String? {
        let value = trimmed
        return value.isEmpty ? nil : value
    }
}
