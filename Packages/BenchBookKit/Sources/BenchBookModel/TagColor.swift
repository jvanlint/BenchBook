import BenchBookCore
import Foundation
import SwiftUI

/// The colours a tag can have. Stored by name, so they follow the system's
/// light and dark appearance.
public nonisolated enum TagColor: String, CaseIterable, Identifiable, Sendable {
    case red, orange, yellow, green, mint, teal, blue, indigo, purple, pink, brown, gray

    public var id: String { rawValue }

    public var color: Color {
        switch self {
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .mint: .mint
        case .teal: .teal
        case .blue: .blue
        case .indigo: .indigo
        case .purple: .purple
        case .pink: .pink
        case .brown: .brown
        case .gray: .gray
        }
    }

    public var displayName: String {
        switch self {
        case .red: String(localized: "Red", bundle: #bundle)
        case .orange: String(localized: "Orange", bundle: #bundle)
        case .yellow: String(localized: "Yellow", bundle: #bundle)
        case .green: String(localized: "Green", bundle: #bundle)
        case .mint: String(localized: "Mint", bundle: #bundle)
        case .teal: String(localized: "Teal", bundle: #bundle)
        case .blue: String(localized: "Blue", bundle: #bundle)
        case .indigo: String(localized: "Indigo", bundle: #bundle)
        case .purple: String(localized: "Purple", bundle: #bundle)
        case .pink: String(localized: "Pink", bundle: #bundle)
        case .brown: String(localized: "Brown", bundle: #bundle)
        case .gray: String(localized: "Gray", bundle: #bundle)
        }
    }
}

extension Tag {
    public var tagColor: TagColor? {
        colorName.flatMap(TagColor.init(rawValue:))
    }

    /// The tag's colour, or the app's accent colour when it has none.
    public var displayColor: Color {
        tagColor?.color ?? .accentColor
    }

    /// How many References and build photos carry this tag.
    public var usageCount: Int { referenceLinks.count + buildPhotoLinks.count }

    /// No Reference or build photo carries this tag.
    public var isUnused: Bool { referenceLinks.isEmpty && buildPhotoLinks.isEmpty }

    public var references: [Reference] { referenceLinks.compactMap(\.reference) }

    public var buildPhotos: [BuildPhoto] { buildPhotoLinks.compactMap(\.photo) }

    /// Projects with a Reference or build photo carrying this tag, sorted.
    public var projectNames: [String] {
        Set(references.compactMap { $0.project?.name } + buildPhotos.compactMap { $0.project?.name })
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// e.g. "12 references, 4 build photos", leaving out counts of zero.
    public var usageSummary: String {
        let parts = [
            referenceLinks.isEmpty ? nil : String(localized: "\(referenceLinks.count) references", bundle: #bundle),
            buildPhotoLinks.isEmpty ? nil : String(localized: "\(buildPhotoLinks.count) build photos", bundle: #bundle),
        ].compactMap { $0 }
        return parts.isEmpty ? String(localized: "Not used", bundle: #bundle) : parts.formatted(.list(type: .and, width: .narrow))
    }

    /// Most used first, then by name.
    public static func byUsage(_ lhs: Tag, _ rhs: Tag) -> Bool {
        lhs.usageCount != rhs.usageCount
            ? lhs.usageCount > rhs.usageCount
            : lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
    }
}
