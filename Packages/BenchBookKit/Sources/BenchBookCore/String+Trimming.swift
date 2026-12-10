import Foundation

extension String {
    /// Without leading or trailing spaces and line breaks.
    public nonisolated var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Trimmed, or nil when nothing is left.
    public nonisolated var trimmedOrNil: String? {
        let value = trimmed
        return value.isEmpty ? nil : value
    }
}
