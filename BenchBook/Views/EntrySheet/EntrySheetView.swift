import PDFKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// A project's competition entry sheet: the details on the left, the PDF
/// as it will print on the right.
struct EntrySheetView: View {
    let project: Project

    @Environment(\.modelContext) private var modelContext
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if let sheet = project.entrySheet {
                EntrySheetEditor(sheet: sheet, project: project)
            } else {
                ContentUnavailableView {
                    Label("No Entry Sheet", systemImage: "doc.text.image")
                } description: {
                    Text("Make a PDF to hand in with this model at a competition: a cover sheet, the work done with build photos, and the references for its colour scheme.")
                } actions: {
                    Button("Start Entry Sheet") { start() }
                }
            }
        }
        .alert("The entry sheet couldn't be changed.",
               isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func start() {
        do {
            try EntrySheetService(context: modelContext).sheet(for: project)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct EntrySheetEditor: View {
    @Bindable var sheet: EntrySheet
    let project: Project

    @Environment(\.modelContext) private var modelContext
    @Environment(\.assetLibrary) private var assetLibrary
    @State private var picking: EntrySheetPicker.Kind?
    @State private var document: PDFDocument?
    @State private var errorMessage: String?
    @State private var isExporting = false

    private var service: EntrySheetService { EntrySheetService(context: modelContext) }

    var body: some View {
        HSplitView {
            form
                .frame(minWidth: 340, idealWidth: 420, maxWidth: 560)
            preview
                .frame(minWidth: 320, maxWidth: .infinity, maxHeight: .infinity)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Export PDF…", systemImage: "square.and.arrow.up") { export() }
                    .disabled(isExporting)
                    .help("Save the entry sheet as a PDF to print")
            }
        }
        .sheet(item: $picking) { kind in
            EntrySheetPicker(kind: kind, sheet: sheet, project: project) { photos, references in
                perform {
                    if !photos.isEmpty { try service.add(photos, to: sheet) }
                    if !references.isEmpty { try service.add(references, to: sheet) }
                }
            }
        }
        // Saves typing once it pauses, and when leaving the sheet.
        .task(id: editKey) {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            perform { try service.save() }
        }
        .onDisappear { perform { try service.save() } }
        .task(id: content) { await render(content) }
        .alert("The entry sheet couldn't be changed.",
               isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: Form

    private var form: some View {
        Form {
            Section {
                TextField("Model name", text: text(\.modelName), prompt: Text(project.name))
                Picker("Class", selection: $sheet.entryClass) {
                    ForEach(EntryClass.allCases) { Text($0.displayName).tag($0) }
                }
                TextField("Category", text: text(\.category), prompt: Text("The show's category code"))
                TextField("Entry number", text: text(\.entryNumber))
                TextField("Entrant's name", text: text(\.entrantName), prompt: Text("Optional"))
                Toggle("Show the project photo", isOn: $sheet.showsProjectPhoto)
                    .disabled(project.projectPhoto == nil)
                TextField("About the model", text: text(\.history), prompt: Text("The subject, its history, or why you built it"),
                          axis: .vertical)
                    .lineLimit(3...12)
                Toggle("Say the kit's instructions are enclosed", isOn: $sheet.mentionsInstructions)
            } header: {
                Text("Cover")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(project.kits.isEmpty
                         ? "Add the kit in the Kits tab to print its manufacturer, name, scale and number."
                         : "The manufacturer, kit name, scale and kit number come from the Kits tab.")
                    Text("Leave the entrant's name blank for shows that judge entries without names.")
                    if project.projectPhoto == nil {
                        Text("Choose a project photo in Build Photos to show it on the cover.")
                    }
                }
                .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Built out of the box", isOn: $sheet.isBuiltOutOfBox)
                if !sheet.isBuiltOutOfBox {
                    TextField("Work done", text: workDone, prompt: Text("Changes and additions to the kit, one per line"),
                              axis: .vertical)
                        .lineLimit(3...16)
                    if sheet.workDone != nil {
                        Button("Fill In from Project") { sheet.workDone = nil }
                            .help("Replace the list with the project's aftermarket parts marked Using or Used")
                    }
                }
                items(sheet.photoItems)
                Button("Add Build Photos…", systemImage: "plus") { picking = .buildPhotos }
                    .disabled(project.buildPhotos.isEmpty)
            } header: {
                Text("Work Done")
            } footer: {
                Text(sheet.isBuiltOutOfBox
                     ? "The sheet says the model was built from the kit with no changes or additions."
                     : "Starts with the aftermarket parts marked Using or Used, and the kits when there's more than one. Add build photos that show the work, with a short caption each.")
                    .foregroundStyle(.secondary)
            }

            Section {
                TextField("Finish", text: text(\.finishNotes), prompt: Text("Why the model is finished as it is"),
                          axis: .vertical)
                    .lineLimit(2...10)
                items(sheet.referenceItems)
                Button("Add Reference Images…", systemImage: "plus") { picking = .references }
                    .disabled(!project.references.contains { EntrySheetRules.canShow($0) })
            } header: {
                Text("Colour Scheme and Markings")
            } footer: {
                Text("Choose images of the real subject that match this model's scheme. Notes drawn on them are printed with their numbers.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private func items(_ items: [EntrySheetItem]) -> some View {
        ForEach(items) { item in
            EntrySheetItemRow(item: item, caption: caption(item)) {
                perform { try service.remove(item) }
            }
            .contextMenu {
                if let index = items.firstIndex(of: item) {
                    Button("Move Up") { move(items, from: index, to: index - 1) }
                        .disabled(index == 0)
                    Button("Move Down") { move(items, from: index, to: index + 2) }
                        .disabled(index == items.count - 1)
                    Divider()
                }
                Button("Remove from Entry Sheet") { perform { try service.remove(item) } }
            }
        }
        .onMove { source, destination in
            perform { try service.move(items, fromOffsets: source, toOffset: destination) }
        }
    }

    private func move(_ items: [EntrySheetItem], from index: Int, to destination: Int) {
        perform { try service.move(items, fromOffsets: IndexSet(integer: index), toOffset: destination) }
    }

    // MARK: Preview

    @ViewBuilder
    private var preview: some View {
        if let document {
            EntrySheetPreview(document: document)
                .accessibilityLabel("Entry sheet preview")
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var content: EntrySheetContent { EntrySheetContent(sheet, library: assetLibrary) }

    private func render(_ content: EntrySheetContent) async {
        // Typing redraws once it pauses.
        if document != nil {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
        }
        let size = EntrySheetPDF.defaultPageSize
        // Drawing decodes photos with ImageIO.
        let data = try? await BlockingWork.run(priority: ImageLoader.decodePriority) { EntrySheetPDF.data(for: content, pageSize: size) }
        guard !Task.isCancelled, let data, let rendered = PDFDocument(data: data) else { return }
        document = rendered
    }

    private func export() {
        perform { try service.save() }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = String(localized: "\(ProjectExporter.suggestedFilename(for: project)) Entry Sheet")
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        let content = content
        let size = EntrySheetPDF.defaultPageSize
        isExporting = true
        Task {
            defer { isExporting = false }
            do {
                try await BlockingWork.run(priority: ImageLoader.decodePriority) {
                    guard let data = EntrySheetPDF.data(for: content, pageSize: size) else { throw CocoaError(.fileWriteUnknown) }
                    try data.write(to: destination, options: .atomic)
                }
            } catch {
                errorMessage = String(localized: "The PDF couldn't be saved. \(error.localizedDescription)")
            }
        }
    }

    // MARK: Helpers

    /// Changes whenever something typed should be saved.
    private var editKey: [String] {
        [sheet.modelName, sheet.category, sheet.entryNumber, sheet.entrantName, sheet.history, sheet.workDone,
         sheet.finishNotes, sheet.entryClassRaw, String(sheet.isBuiltOutOfBox), String(sheet.showsProjectPhoto),
         String(sheet.mentionsInstructions)].map { $0 ?? "\u{0}" }
            + sheet.items.map { $0.caption ?? "" }
    }

    /// An optional text field, stored as nil when it's empty.
    private func text(_ keyPath: ReferenceWritableKeyPath<EntrySheet, String?>) -> Binding<String> {
        Binding(get: { sheet[keyPath: keyPath] ?? "" },
                set: { sheet[keyPath: keyPath] = $0.isEmpty ? nil : $0 })
    }

    /// Shows the suggested list until it's edited; an emptied list stays empty.
    private var workDone: Binding<String> {
        Binding(get: { sheet.workDoneText }, set: { sheet.workDone = $0 })
    }

    private func caption(_ item: EntrySheetItem) -> Binding<String> {
        Binding(get: { item.caption ?? "" }, set: { item.caption = $0.isEmpty ? nil : $0 })
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
        } catch {
            modelContext.rollback()
            errorMessage = error.localizedDescription
        }
    }
}

/// One photo or image on the sheet, with its caption.
private struct EntrySheetItemRow: View {
    let item: EntrySheetItem
    let caption: Binding<String>
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            EntrySheetThumbnail(asset: item.buildPhoto?.asset ?? item.reference?.asset)
                .frame(width: 64, height: 48)
            TextField("Caption", text: caption, prompt: Text("Caption"), axis: .vertical)
                .lineLimit(1...4)
                .labelsHidden()
            Button("Remove", systemImage: "minus.circle", action: onRemove)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Remove from the entry sheet")
        }
    }
}

/// A small picture of a stored image.
struct EntrySheetThumbnail: View {
    let asset: ManagedAsset?

    @Environment(\.thumbnailStore) private var thumbnailStore
    @State private var thumbnail: NSImage?

    var body: some View {
        Color.clear
            .overlay {
                if let thumbnail {
                    Image(nsImage: thumbnail).resizable().scaledToFill()
                } else {
                    Image(systemName: "photo").foregroundStyle(.secondary)
                }
            }
            .background(.quaternary.opacity(0.6))
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .accessibilityHidden(true)
            .task(id: asset?.id) {
                guard let thumbnailStore, let asset else { return }
                thumbnail = await thumbnailStore.thumbnail(assetID: asset.id, originalRelativePath: asset.originalRelativePath)
            }
    }
}

/// The PDF, as it will print.
private struct EntrySheetPreview: NSViewRepresentable {
    let document: PDFDocument

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displaysPageBreaks = true
        view.backgroundColor = .underPageBackgroundColor
        view.document = document
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {
        guard view.document !== document else { return }
        // Keep the page being read in view as the sheet redraws.
        let pageIndex = view.currentPage.flatMap { view.document?.index(for: $0) } ?? 0
        view.document = document
        if let page = document.page(at: min(pageIndex, document.pageCount - 1)) { view.go(to: page) }
    }
}
