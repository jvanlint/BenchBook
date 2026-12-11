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
        case .red: String(localized: "Red")
        case .orange: String(localized: "Orange")
        case .yellow: String(localized: "Yellow")
        case .green: String(localized: "Green")
        case .mint: String(localized: "Mint")
        case .teal: String(localized: "Teal")
        case .blue: String(localized: "Blue")
        case .indigo: String(localized: "Indigo")
        case .purple: String(localized: "Purple")
        case .pink: String(localized: "Pink")
        case .brown: String(localized: "Brown")
        case .gray: String(localized: "Gray")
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
            referenceLinks.isEmpty ? nil : String(AttributedString(
                localized: "^[\(referenceLinks.count) reference](inflect: true)").inflected().characters),
            buildPhotoLinks.isEmpty ? nil : String(AttributedString(
                localized: "^[\(buildPhotoLinks.count) build photo](inflect: true)").inflected().characters),
        ].compactMap { $0 }
        return parts.isEmpty ? String(localized: "Not used") : parts.joined(separator: ", ")
    }

    /// Most used first, then by name.
    public static func byUsage(_ lhs: Tag, _ rhs: Tag) -> Bool {
        lhs.usageCount != rhs.usageCount
            ? lhs.usageCount > rhs.usageCount
            : lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
    }
}
