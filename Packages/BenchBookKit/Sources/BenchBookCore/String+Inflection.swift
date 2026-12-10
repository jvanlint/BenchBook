import Foundation

extension String {
    /// Localised text with its `^[…](inflect: true)` markup applied, e.g.
    /// "1 paint" or "2 paints". `String(localized:)` leaves the markup in.
    public nonisolated init(inflecting resource: LocalizedStringResource) {
        self = String(AttributedString(localized: resource).inflected().characters)
    }
}
