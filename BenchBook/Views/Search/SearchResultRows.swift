import BenchBookCore
import BenchBookModel
import BenchBookServices
import BenchBookUI
import SwiftData
import SwiftUI

/// A row for each kind of record search finds, and rows for the boxes,
/// markups and moments that matched inside one.
extension SearchResultsView {
    func projectRow(_ project: Project) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "hammer")
                .foregroundStyle(.secondary)
                .frame(width: 64)
            VStack(alignment: .leading, spacing: 2) {
                Text(SearchSnippet.highlighted(project.name, for: query))
                if !project.summary.isEmpty {
                    Text(project.summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }

    func kitRow(_ kit: Kit) -> some View {
        HStack(spacing: 10) {
            KitThumbnail(kit: kit, size: 28)
                .frame(width: 64)
            VStack(alignment: .leading, spacing: 2) {
                Text(SearchSnippet.highlighted("\(kit.brand) \(kit.name)", for: query))
                let details = [kit.scale ?? "", kit.number ?? "", MarkdownNotes.plainText(kit.notes ?? "")].filter { !$0.isEmpty }
                if !details.isEmpty {
                    Text(SearchSnippet.highlighted(details.joined(separator: " · "), for: query))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            Text(kit.isOwned ? kit.status.displayName : String(localized: "Not Owned"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    func paintRow(_ paint: Paint) -> some View {
        HStack(spacing: 10) {
            PaintSwatch(hex: paint.swatchHex, isClear: paint.isClear, size: 20)
                .frame(width: 64)
            VStack(alignment: .leading, spacing: 2) {
                Text(SearchSnippet.highlighted(paint.displayName, for: query))
                let details = [paint.secondaryLine, paint.projectNames.joined(separator: ", ")].filter { !$0.isEmpty }
                if !details.isEmpty {
                    Text(SearchSnippet.highlighted(details.joined(separator: " · "), for: query))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(paint.isOwned ? "Owned" : "Not Owned")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    func aftermarketRow(_ item: AftermarketItem) -> some View {
        HStack(spacing: 10) {
            AftermarketThumbnail(item: item, size: 32)
                .frame(width: 64)
            VStack(alignment: .leading, spacing: 2) {
                Text(SearchSnippet.highlighted(item.displayName, for: query))
                let details = [item.typeName, item.scale ?? "", item.fits ?? "", item.project?.name ?? ""]
                    .filter { !$0.isEmpty }
                Text(SearchSnippet.highlighted(details.joined(separator: " · "), for: query))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(item.isOwned ? item.status.displayName : String(localized: "Not Owned"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    /// A checklist item: its tick box, as a picture, and its text (#120).
    func checklistRow(_ item: ChecklistItem) -> some View {
        Label {
            Text(SearchSnippet.highlighted(item.text, for: query))
                .strikethrough(item.isDone)
                .foregroundStyle(item.isDone ? .secondary : .primary)
                .lineLimit(2)
        } icon: {
            Image(systemName: item.isDone ? "checkmark.square" : "square")
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .help("Show this project's checklist")
    }

    func referenceRow(_ reference: Reference, matches: [SearchMatch]) -> some View {
        let lines = matches.filter { match in
            switch match.kind {
            case .imageNote, .markup, .moment: false
            default: match.kind.isShownAsLine
            }
        }
        return HStack(alignment: .top, spacing: 10) {
            Color.clear
                .frame(width: 64, height: 48)
                .overlay { ReferencePreview(reference: reference, showsDuration: false, isCompact: true) }
                .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 4))
                .clipShape(RoundedRectangle(cornerRadius: 4))
            VStack(alignment: .leading, spacing: 2) {
                Text(SearchSnippet.highlighted(reference.displayTitle, for: query))
                    .lineLimit(1)
                let tags = reference.tags.map(\.name).joined(separator: ", ")
                Label {
                    Text(SearchSnippet.highlighted(
                        [reference.kind?.displayName ?? "", tags].filter { !$0.isEmpty }.joined(separator: " · "),
                        for: query
                    ))
                } icon: {
                    Image(systemName: reference.kind?.systemImage ?? "questionmark.square")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                ForEach(Array(lines.prefix(2).enumerated()), id: \.offset) { _, match in
                    (Text("\(match.kind.label): ").foregroundStyle(.secondary)
                        + Text(SearchSnippet.excerpt(of: match.text, for: query)))
                        .font(.callout)
                        .lineLimit(2)
                }
            }
        }
        .padding(.vertical, 2)
    }

    func photoRow(_ photo: BuildPhoto, matches: [SearchMatch]) -> some View {
        let lines = matches.filter { match in
            if case .imageNote = match.kind { return false }
            return match.kind.isShownAsLine
        }
        return HStack(alignment: .top, spacing: 10) {
            BuildPhotoThumbnail(photo: photo)
                .frame(width: 64, height: 48)
                .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 4))
                .clipShape(RoundedRectangle(cornerRadius: 4))
            VStack(alignment: .leading, spacing: 2) {
                Text(SearchSnippet.highlighted(photo.displayTitle, for: query))
                    .lineLimit(1)
                let tags = photo.tags.map(\.name).joined(separator: ", ")
                Label {
                    Text(SearchSnippet.highlighted(
                        [String(localized: "Build Photo"), photo.stage.displayName, tags].filter { !$0.isEmpty }
                            .joined(separator: " · "),
                        for: query
                    ))
                } icon: {
                    Image(systemName: "camera")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                ForEach(Array(lines.prefix(2).enumerated()), id: \.offset) { _, match in
                    (Text("\(match.kind.label): ").foregroundStyle(.secondary)
                        + Text(SearchSnippet.excerpt(of: match.text, for: query)))
                        .font(.callout)
                        .lineLimit(2)
                }
            }
        }
        .padding(.vertical, 2)
    }

    /// e.g. "3 references, 2 build photos".
    static func groupSummary(_ group: ProjectSearchGroup) -> String {
        group.sections.map { $0.kind.searchCount($0.hits.count) }.formatted(.list(type: .and, width: .narrow))
    }

    /// A matching box or moment, indented under its reference.
    @ViewBuilder
    func childRow(_ match: SearchMatch, in reference: Reference) -> some View {
        switch match.kind {
        case .imageNote(let id, _):
            matchRow(match, systemImage: "rectangle.dashed")
                .tag(SearchResultID.imageNote(reference: reference.id, note: id))
                .help("Open the image at this box")
        case .markup(let id, _, let kind):
            matchRow(match, systemImage: kind.systemImage)
                .tag(SearchResultID.markup(reference: reference.id, markup: id))
                .help(Self.openHelp(for: kind))
        case .moment(let seconds):
            matchRow(match, systemImage: "play.circle")
                .tag(SearchResultID.moment(reference: reference.id, seconds: seconds))
                .help("Open the video at \(VideoLink.format(seconds: seconds))")
        default:
            EmptyView()
        }
    }

    /// A whole sentence for each kind, so each language can word it its own way.
    static func openHelp(for kind: MarkupKind) -> LocalizedStringKey {
        switch kind {
        case .note: "Open the PDF at this note"
        case .highlight: "Open the PDF at this highlight"
        case .arrow: "Open the PDF at this arrow"
        case .cross: "Open the PDF at this cross-out"
        }
    }

    func matchRow(_ match: SearchMatch, systemImage: String) -> some View {
        Label {
            (Text("\(match.kind.label): ").foregroundStyle(.secondary)
                + Text(SearchSnippet.excerpt(of: match.text, for: query)))
                .lineLimit(2)
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
        }
        .font(.callout)
        .padding(.leading, 74)
    }
}
