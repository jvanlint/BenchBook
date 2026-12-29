import BenchBookCore
import BenchBookModel
import BenchBookServices
import BenchBookUI
import PDFKit
import SwiftUI

/// A reference opened from the grid, shown the way its kind needs.
struct ReferenceViewer: View {
    let reference: Reference

    var body: some View {
        switch reference.kind {
        case .image:
            ImageRouteView(route: .reference(reference.id))
        case .pdf:
            PDFReferenceView(reference: reference)
        case .webpage, .videoLink:
            LinkReferenceView(reference: reference)
        case .note, .textSnippet, .markdown, nil:
            TextReferenceView(reference: reference)
        }
    }
}

/// A PDF, to read and zoom, with its markups drawn on the pages as the Mac
/// shows them, and listed.
struct PDFReferenceView: View {
    let reference: Reference

    @Environment(\.assetLibrary) private var library
    @Environment(\.libraryChanges) private var changes
    @State private var document: PDFDocument?
    @State private var errorMessage: String?
    @State private var isShowingMarkups = false
    @State private var showsMarkups = true

    var body: some View {
        _ = changes?.generation
        let markups = reference.sortedMarkups
        return Group {
            if let document {
                PDFKitView(document: document, markups: showsMarkups ? MarkupItem.items(for: markups) : [])
                    .ignoresSafeArea(edges: .bottom)
            } else if let errorMessage {
                ContentUnavailableView("Can't Show This PDF", systemImage: "doc.richtext", description: Text(errorMessage))
            } else {
                ProgressView()
            }
        }
        .navigationTitle(reference.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !markups.isEmpty {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button(showsMarkups ? "Hide Markups" : "Show Markups",
                           systemImage: showsMarkups ? "eye" : "eye.slash") {
                        showsMarkups.toggle()
                    }
                    Button("Markups", systemImage: "pencil.tip.crop.circle") { isShowingMarkups = true }
                }
            }
        }
        .sheet(isPresented: $isShowingMarkups) {
            NavigationStack {
                List(Array(markups.enumerated()), id: \.element.id) { number, markup in
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(markup.kind.displayName)
                                .font(.subheadline.weight(.medium))
                            Text("Page \(markup.pageIndex + 1)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if !markup.text.isEmpty {
                                Text(markup.text)
                            }
                        }
                    } icon: {
                        Text("\(number + 1)")
                            .font(.caption.bold().monospacedDigit())
                            .foregroundStyle(markup.color == .yellow || markup.color == .green ? .black : .white)
                            .frame(width: 22, height: 22)
                            .background(Color(markup.color.platformColor), in: .circle)
                    }
                }
                .navigationTitle("Markups")
                .navigationBarTitleDisplayMode(.inline)
            }
            .presentationDetents([.medium, .large])
        }
        .task(id: reference.id) {
            do {
                document = try await PDFDocument.load(reference, from: library)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

/// The PDF, with its markups as annotations that exist only in memory and are
/// never saved into the file.
private struct PDFKitView: UIViewRepresentable {
    let document: PDFDocument
    var markups: [MarkupItem] = []

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.document = document
        context.coordinator.show(markups, in: view)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        if view.document !== document {
            view.document = document
            context.coordinator.shown = nil
        }
        context.coordinator.show(markups, in: view)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var shown: [MarkupItem]?

        func show(_ markups: [MarkupItem], in view: PDFView) {
            guard markups != shown, let document = view.document else { return }
            shown = markups
            for index in 0..<document.pageCount {
                guard let page = document.page(at: index) else { continue }
                for annotation in page.annotations where annotation is MarkupAnnotation {
                    page.removeAnnotation(annotation)
                }
            }
            for item in markups {
                guard let page = document.page(at: item.pageIndex) else { continue }
                page.addAnnotation(MarkupAnnotation(item, selected: false, pageBounds: page.bounds(for: view.displayBox)))
            }
        }
    }
}

/// A web page or video link: its details, and a button to open it.
struct LinkReferenceView: View {
    let reference: Reference

    var body: some View {
        List {
            if reference.asset != nil {
                Section {
                    AssetThumbnailImage(asset: reference.asset, contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: 240)
                        .listRowInsets(EdgeInsets())
                }
            }
            Section {
                Text(reference.displayTitle)
                    .font(.headline)
                if let site = reference.linkSiteName ?? reference.videoChannel {
                    Text(site)
                        .foregroundStyle(.secondary)
                }
                if let description = reference.linkDescription ?? reference.videoDescription,
                   let text = description.trimmedOrNil {
                    Text(text)
                        .font(.subheadline)
                        .lineLimit(8)
                }
                if let url = reference.sourcePageURL {
                    Link(destination: url) {
                        Label(reference.kind == .videoLink ? "Watch Video" : "Open Page", systemImage: "safari")
                    }
                }
            }
            if !reference.sortedVideoMoments.isEmpty, let url = reference.sourcePageURL {
                Section("Moments") {
                    ForEach(reference.sortedVideoMoments) { moment in
                        Link(destination: VideoLink.playbackURL(for: url, at: moment.offsetSeconds)) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(VideoLink.format(seconds: moment.offsetSeconds))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                                Text(moment.title ?? moment.note ?? "")
                                    .foregroundStyle(.primary)
                            }
                        }
                    }
                }
            }
            if let note = reference.note?.trimmedOrNil {
                Section("Note") { Text(note) }
            }
        }
        .navigationTitle(reference.kind?.displayName ?? "")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// A note, a text snippet or a Markdown file, to read; notes can be edited.
struct TextReferenceView: View {
    let reference: Reference

    @State private var isEditing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if reference.kind == .markdown || reference.kind == .note,
                   let markdown = try? AttributedString(markdown: reference.text ?? "",
                                                        options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
                    Text(markdown)
                } else {
                    Text(reference.text ?? "")
                }
                if let source = reference.sourcePageURL {
                    Link(source.host() ?? source.absoluteString, destination: source)
                        .font(.footnote)
                }
            }
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .navigationTitle(reference.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if reference.kind == .note, let project = reference.project {
                Button("Edit") { isEditing = true }
                    .sheet(isPresented: $isEditing) {
                        NoteEditorView(project: project, note: reference)
                    }
            }
        }
    }
}
