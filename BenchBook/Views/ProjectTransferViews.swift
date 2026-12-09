import AppKit
import SwiftData
import SwiftUI

/// Project › Export Project… and File › Import Project…, for ContentView.
/// `ProjectTransferModel` does the work; this chooses files and shows the outcome.
struct ProjectTransferModifier: ViewModifier {
    /// The project to export; the sheet shows while it's set.
    @Binding var exportRequest: Project?
    @Binding var isImporting: Bool
    /// Called before a project is replaced, so its windows can close.
    var willReplace: (Project) -> Void
    var didImport: (UUID) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.assetLibrary) private var assetLibrary
    @State private var model: ProjectTransferModel?

    func body(content: Content) -> some View {
        let model = model ?? ProjectTransferModel(context: modelContext, library: assetLibrary)
        content
            .modifier(ProjectTransferPresentation(
                model: model, exportRequest: $exportRequest, isImporting: $isImporting
            ))
            .onAppear {
                if self.model == nil { self.model = model }
                model.willReplace = willReplace
                model.didImport = didImport
            }
    }
}

private struct ProjectTransferPresentation: ViewModifier {
    let model: ProjectTransferModel
    @Binding var exportRequest: Project?
    @Binding var isImporting: Bool

    func body(content: Content) -> some View {
        @Bindable var model = model
        content
            .sheet(item: $exportRequest) { project in
                ProjectExportSheet(project: project) { includePersonal in
                    guard let destination = chooseDestination(for: project) else { return }
                    Task { await model.export(project, includePersonalDetails: includePersonal, to: destination) }
                }
            }
            // On its own view: ContentView has a file importer of its own,
            // and two on one view get in each other's way.
            .background {
                Color.clear
                    .fileImporter(isPresented: $isImporting, allowedContentTypes: [.benchBookProject]) { result in
                        if case .success(let url) = result { Task { await model.open(url) } }
                    }
            }
            .confirmationDialog(
                "“\(model.existingName ?? "")” Is Already in Your Library",
                isPresented: Binding(get: { model.existingName != nil }, set: { if !$0 { model.cancelImport() } })
            ) {
                Button("Replace") { model.finishImport(.replace) }
                Button("Keep Both") { model.finishImport(.keepBoth) }
                Button("Cancel", role: .cancel) { model.cancelImport() }
            } message: {
                Text("Replace it with the version in the file, or keep both? Replacing loses any changes made to it since the file was exported.")
            }
            .alert(
                model.notice?.title ?? "",
                isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } }),
                presenting: model.notice
            ) { notice in
                if let file = notice.file {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
                }
                Button("OK", role: .cancel) {}
            } message: { notice in
                Text(notice.message)
            }
            .overlay {
                if model.isWorking {
                    ProgressView()
                        .controlSize(.large)
                        .padding(24)
                        .background(.regularMaterial, in: .rect(cornerRadius: 12))
                }
            }
    }

    private func chooseDestination(for project: Project) -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.benchBookProject]
        panel.nameFieldStringValue = ProjectExporter.suggestedFilename(for: project)
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }
}

/// Chooses whether a project export carries personal details.
private struct ProjectExportSheet: View {
    let project: Project
    let onExport: (Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var includesPersonalDetails = false

    var body: some View {
        Form {
            Section {
                Toggle("Include kit prices, paint ownership and your name", isOn: $includesPersonalDetails)
            } footer: {
                Text("The project is saved with its references, notes, tags, build photos, paint list, aftermarket parts, kits, entry sheet and files, in one file BenchBook on a Mac or a Windows PC can import. Leave these out when sharing it with someone else. Your name is the entrant's name on the entry sheet.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .navigationTitle("Export “\(project.name)”")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Export…") {
                    let choice = includesPersonalDetails
                    dismiss()
                    // After the sheet closes, so the Save panel isn't behind it.
                    Task { @MainActor in onExport(choice) }
                }
            }
        }
    }
}
