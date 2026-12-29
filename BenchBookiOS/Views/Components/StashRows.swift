import BenchBookModel
import BenchBookServices
import BenchBookUI
import SwiftUI

/// A kit in a list: its box art, name, maker and where it stands.
struct KitRow: View {
    let kit: Kit
    var showsProject = true

    var body: some View {
        HStack(spacing: 12) {
            AssetThumbnailImage(asset: kit.picture) {
                ZStack {
                    Color.secondary.opacity(0.12)
                    Image(systemName: "shippingbox")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 48, height: 48)
            .clipShape(.rect(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 2) {
                Text(kit.name.isEmpty ? kit.brand : kit.name)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                Text([kit.brand, kit.scale ?? "", kit.number ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if showsProject, let project = kit.project {
                    Label(project.name, systemImage: "book")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            StatusBadge(isOwned: kit.isOwned, status: kit.status)
        }
    }
}

/// An aftermarket part in a list.
struct PartRow: View {
    let item: AftermarketItem
    var showsProject = true

    var body: some View {
        HStack(spacing: 12) {
            AssetThumbnailImage(asset: item.imageAsset) {
                ZStack {
                    Color.secondary.opacity(0.12)
                    Image(systemName: "bolt")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 48, height: 48)
            .clipShape(.rect(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.productName)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                Text([item.manufacturer, item.typeName, item.scale ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if showsProject, let project = item.project {
                    Label(project.name, systemImage: "book")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            StatusBadge(isOwned: item.isOwned, status: item.status)
        }
    }
}

/// A paint in a list: its swatch, code and name, range, and whether it's on
/// the bench.
struct PaintRow: View {
    let paint: Paint

    var body: some View {
        HStack(spacing: 12) {
            PaintSwatch(hex: paint.swatchHex, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text([paint.code, paint.name].filter { !$0.isEmpty }.joined(separator: " "))
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                Text(paint.isMix ? String(localized: "Mix · \(paint.brand)")
                                 : [paint.brand, paint.range].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if paint.isOwned {
                Text("Owned")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// A kit's or part's status, or Wanted when it isn't owned.
struct StatusBadge: View {
    let isOwned: Bool
    let status: KitStatus

    var body: some View {
        Text(isOwned ? status.displayName : String(localized: "Wanted"))
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(isOwned ? AnyShapeStyle(.fill.tertiary) : AnyShapeStyle(Color.orange.opacity(0.18)), in: .capsule)
            .foregroundStyle(isOwned ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.orange))
            .accessibilityLabel(isOwned ? status.longName : String(localized: "Wanted"))
    }
}
