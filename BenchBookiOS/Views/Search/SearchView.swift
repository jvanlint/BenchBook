import BenchBookCore
import BenchBookModel
import BenchBookServices
import BenchBookUI
import SwiftData
import SwiftUI

/// Searches the whole library, as the Mac's search field does: projects,
/// kits, paints, parts, and each project's references, photos and
/// checklist.
struct SearchView: View {
    @Environment(\.searchIndex) private var searchIndex
    @State private var searchText = ""
    @State private var results = SearchResults()
    @State private var isSearching = false

    var body: some View {
        NavigationStack {
            List {
                ForEach(results.sections) { section in
                    Section(section.kind.searchSectionTitle) {
                        ForEach(section.hits) { hit in
                            SearchHitRow(hit: hit)
                        }
                    }
                }
                ForEach(results.projectGroups) { group in
                    Section(group.project.name) {
                        ForEach(group.sections) { section in
                            ForEach(section.hits) { hit in
                                SearchHitRow(hit: hit)
                            }
                        }
                    }
                }
            }
            .overlay {
                if searchText.trimmedOrNil == nil {
                    ContentUnavailableView("Search Your Library", systemImage: "magnifyingglass",
                                           description: Text("Find projects, kits, paints, parts, references, notes and photos."))
                } else if results.isEmpty && !isSearching {
                    ContentUnavailableView.search(text: searchText)
                }
            }
            .navigationTitle("Search")
            .navigationDestination(for: ImageRoute.self) { route in
                ImageRouteView(route: route)
            }
            .searchable(text: $searchText, prompt: "Projects, kits, paints and more")
            .task(id: "\(searchText)|\(searchIndex?.generation ?? 0)") {
                await search()
            }
        }
    }

    private func search() async {
        let query = SearchQuery(text: searchText)
        guard !query.isEmpty, let searchIndex else {
            results = SearchResults()
            return
        }
        isSearching = true
        defer { isSearching = false }
        // Wait for typing to pause.
        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled else { return }
        if let found = try? await searchIndex.results(for: query), !Task.isCancelled {
            results = found
        }
    }
}

/// One search result, opening what it found.
private struct SearchHitRow: View {
    let hit: SearchHit

    var body: some View {
        switch hit.record {
        case let project as Project:
            NavigationLink { ProjectDetailView(project: project) } label: { ProjectCard(project: project) }
        case let kit as Kit:
            NavigationLink { KitDetailView(kit: kit) } label: { KitRow(kit: kit) }
        case let item as AftermarketItem:
            NavigationLink { PartDetailView(item: item) } label: { PartRow(item: item) }
        case let paint as Paint:
            NavigationLink { PaintDetailView(paint: paint) } label: { PaintRow(paint: paint) }
        case let reference as Reference:
            NavigationLink { ReferenceViewer(reference: reference) } label: {
                row(reference.displayTitle, systemImage: reference.kind?.systemImage ?? "doc")
            }
        case let photo as BuildPhoto:
            NavigationLink(value: ImageRoute.buildPhoto(photo.id)) {
                HStack(spacing: 12) {
                    AssetThumbnailImage(asset: photo.asset)
                        .frame(width: 44, height: 44)
                        .clipShape(.rect(cornerRadius: 6))
                    matchLines(title: photo.displayTitle)
                }
            }
        case let item as ChecklistItem:
            if let project = item.project {
                NavigationLink { ChecklistView(project: project) } label: {
                    row(item.text, systemImage: item.isDone ? "checkmark.circle.fill" : "circle")
                }
            }
        default:
            EmptyView()
        }
    }

    private func row(_ title: String, systemImage: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .frame(width: 28)
            matchLines(title: title)
        }
    }

    private func matchLines(title: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .lineLimit(1)
            ForEach(Array(hit.matches.filter(\.kind.isShownAsLine).prefix(2).enumerated()), id: \.offset) { _, match in
                Text("\(match.kind.label): \(match.text)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }
}
