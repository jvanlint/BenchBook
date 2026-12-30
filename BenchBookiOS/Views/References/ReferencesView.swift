import BenchBookCore
import BenchBookModel
import BenchBookServices
import BenchBookUI
import SwiftUI

/// A project's references, two or more across, in the order the Mac's
/// References tab sorts them. Tap one to open it.
struct ReferencesView: View {
    let project: Project

    @Environment(\.libraryChanges) private var changes
    @State private var kind: ReferenceKind?
    @State private var searchText = ""
    @State private var isAddingNote = false

    private let columns = [GridItem(.adaptive(minimum: 160), spacing: 12)]

    var body: some View {
        _ = changes?.generation
        let all = ReferenceOrder.sorted(project.references, by: project.referenceSort, ascending: project.referencesAscending)
        let kinds = ReferenceKind.allCases.filter { kind in all.contains { $0.kind == kind } }
        let shown = all.filter { reference in
            (kind == nil || reference.kind == kind) && matches(reference)
        }
        return ScrollView {
            if kinds.count > 1 {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        chip("All", isOn: kind == nil) { kind = nil }
                        ForEach(kinds, id: \.self) { item in
                            chip(LocalizedStringKey(item.displayName), isOn: kind == item) { kind = item }
                        }
                    }
                    .padding(.horizontal)
                }
                .scrollIndicators(.hidden)
            }
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(shown) { reference in
                    NavigationLink {
                        ReferenceViewer(reference: reference)
                    } label: {
                        ReferenceTile(reference: reference)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
        .overlay {
            if all.isEmpty {
                ContentUnavailableView("No References", systemImage: "photo.on.rectangle",
                                       description: Text("Images, PDFs, links and notes saved to this project appear here."))
            } else if shown.isEmpty {
                ContentUnavailableView.search(text: searchText)
            }
        }
        .searchable(text: $searchText, prompt: "Search references")
        .navigationTitle("References")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: ImageRoute.self) { route in
            ImageRouteView(route: route)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New Note", systemImage: "square.and.pencil") { isAddingNote = true }
            }
        }
        .sheet(isPresented: $isAddingNote) {
            NoteEditorView(project: project, note: nil)
        }
    }

    private func matches(_ reference: Reference) -> Bool {
        let words = searchText.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        let text = ([reference.displayTitle, reference.note, reference.text, reference.linkSiteName,
                     reference.sourcePageURL?.host()] + reference.tags.map(\.name))
            .compactMap { $0 }.joined(separator: " ")
        return words.allSatisfy { text.localizedStandardContains($0) }
    }

    private func chip(_ title: LocalizedStringKey, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.fill.tertiary), in: .capsule)
                .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        }
        .buttonStyle(.plain)
    }
}

/// A reference in the grid: its picture or an icon for its kind, and title.
struct ReferenceTile: View {
    let reference: Reference

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.clear
                .aspectRatio(4 / 3, contentMode: .fit)
                .overlay {
                    if reference.asset != nil && (reference.kind == .image || reference.kind == .pdf) {
                        AssetThumbnailImage(asset: reference.asset)
                    } else if reference.kind == .note || reference.kind == .textSnippet || reference.kind == .markdown {
                        // Notes and Markdown files show formatted; snippets as captured.
                        Text(reference.kind == .textSnippet
                             ? AttributedString(reference.text ?? "")
                             : MarkdownNotes.attributed(reference.text ?? ""))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .padding(10)
                            .background(Color.yellow.opacity(0.12))
                    } else {
                        ZStack {
                            Color.secondary.opacity(0.12)
                            Image(systemName: reference.kind?.systemImage ?? "doc")
                                .font(.largeTitle)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .clipShape(.rect(cornerRadius: 10))
                .overlay(alignment: .topLeading) {
                    if let kind = reference.kind {
                        Label(kind.displayName, systemImage: kind.systemImage)
                            .labelStyle(.iconOnly)
                            .font(.caption2.weight(.semibold))
                            .padding(5)
                            .background(.ultraThinMaterial, in: .circle)
                            .padding(6)
                    }
                }
            Text(reference.displayTitle)
                .font(.subheadline.weight(.medium))
                .lineLimit(2)
            if let site = reference.linkSiteName ?? reference.sourcePageURL?.host() {
                Text(site)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .contentShape(.rect)
    }
}
